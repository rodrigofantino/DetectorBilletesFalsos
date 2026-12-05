import os
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock, patch

import apple_subscriptions
import server


class AppleSubscriptionConfigurationTests(unittest.TestCase):
    def test_enabled_requires_readable_private_key_file(self):
        with tempfile.TemporaryDirectory() as directory:
            key = Path(directory) / 'key.p8'
            environment = {
                'APPLE_SUBSCRIPTIONS_ENABLED': 'true',
                'APPLE_ISSUER_ID': 'issuer',
                'APPLE_KEY_ID': 'key',
                'APPLE_PRIVATE_KEY_PATH': str(key),
                'APPLE_APP_ID': '123456789',
            }
            with patch.dict(os.environ, environment, clear=True):
                self.assertFalse(apple_subscriptions.enabled())
                key.write_text('test-only key')
                self.assertTrue(apple_subscriptions.enabled())
                with patch('apple_subscriptions.os.access', return_value=False):
                    self.assertFalse(apple_subscriptions.enabled())

    def test_requires_production_app_id_or_explicit_sandbox(self):
        with tempfile.TemporaryDirectory() as directory:
            key = Path(directory) / 'key.p8'
            key.write_text('test-only key')
            environment = {
                'APPLE_SUBSCRIPTIONS_ENABLED': 'true',
                'APPLE_ISSUER_ID': 'issuer',
                'APPLE_KEY_ID': 'key',
                'APPLE_PRIVATE_KEY_PATH': str(key),
            }
            with patch.dict(os.environ, environment, clear=True):
                self.assertFalse(apple_subscriptions.enabled())
                with patch.dict(os.environ, {'APPLE_SUBSCRIPTIONS_ALLOW_SANDBOX': 'true'}):
                    self.assertTrue(apple_subscriptions.enabled())


class AppleSubscriptionStatusTests(unittest.TestCase):
    def test_renewal_grace_period_and_revocation(self):
        now = datetime.now(timezone.utc)
        millis = lambda date: int(date.timestamp() * 1000)
        transaction = SimpleNamespace(
            bundleId=apple_subscriptions.APPLE_BUNDLE_ID, rawEnvironment='Sandbox',
            productId='fakebanknotedetector_ai_month', originalTransactionId='123',
            transactionId='456', expiresDate=millis(now - timedelta(hours=1)),
            revocationDate=None, isUpgraded=False,
        )
        renewal = SimpleNamespace(rawEnvironment='Sandbox',
                                  gracePeriodExpiresDate=millis(now + timedelta(days=2)))
        item = SimpleNamespace(originalTransactionId='123', signedTransactionInfo='signed',
                               rawStatus=4, signedRenewalInfo='renewal')
        response = SimpleNamespace(bundleId=apple_subscriptions.APPLE_BUNDLE_ID,
                                   rawEnvironment='Sandbox',
                                   data=[SimpleNamespace(lastTransactions=[item])])
        verifier = Mock()
        verifier.verify_and_decode_transaction.return_value = transaction
        verifier.verify_and_decode_renewal_info.return_value = renewal
        status = apple_subscriptions._status_from_response(response, '123', 'Sandbox', verifier)
        self.assertEqual(status['active'], 1)
        self.assertGreater(datetime.fromisoformat(status['expiry']), now)
        transaction.revocationDate = millis(now)
        status = apple_subscriptions._status_from_response(response, '123', 'Sandbox', verifier)
        self.assertEqual(status['active'], 0)


class AppleSubscriptionOwnershipTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        db_patch = patch.object(server, 'DB', Path(self.directory.name) / 'db.sqlite3')
        db_patch.start()
        self.addCleanup(db_patch.stop)
        sandbox_patch = patch.dict(os.environ, {'APPLE_SUBSCRIPTIONS_ALLOW_SANDBOX': 'true'})
        sandbox_patch.start()
        self.addCleanup(sandbox_patch.stop)
        server.initialize()
        self.old_user = 'guest:ios:old'
        self.new_user = 'guest:ios:new'
        for user in (self.old_user, self.new_user):
            server._provision_guest(user, user + '-bearer', 2)
        self.status = {
            'original_transaction_id': '123', 'transaction_id': '456',
            'plan': 'month', 'expiry': (datetime.now(timezone.utc) + timedelta(days=30)).isoformat(),
            'checked_at': datetime.now(timezone.utc).isoformat(), 'active': 1,
            'environment': 'Sandbox', 'app_account_token_matches': True,
        }

    def test_purchase_requires_matching_account_and_restore_moves_access(self):
        with patch.object(apple_subscriptions, 'enabled', return_value=True), \
                patch.object(apple_subscriptions, 'verify_purchase', return_value=self.status) as verify:
            purchased = server.redeem_apple_subscription(self.old_user, {'signedTransaction': 'jws'})
            self.assertTrue(purchased['subscriptionActive'])
            self.assertEqual(purchased['subscriptionSource'], 'apple')
            verify.assert_called_with('jws', apple_subscriptions.app_account_token(self.old_user),
                                      allow_restore_transfer=False)
            verify.return_value = {**self.status, 'app_account_token_matches': False}
            with self.assertRaises(server.ApiError) as error:
                server.redeem_apple_subscription(self.new_user, {'signedTransaction': 'jws'})
            self.assertEqual(error.exception.code, 'purchase_account_mismatch')
            restored = server.redeem_apple_subscription(
                self.new_user, {'signedTransaction': 'jws', 'restore': True})
            self.assertTrue(restored['subscriptionActive'])
            self.assertFalse(server.account(self.old_user)['subscriptionActive'])
            verify.assert_called_with('jws', apple_subscriptions.app_account_token(self.new_user),
                                      allow_restore_transfer=True)

    def test_inactive_purchase_cannot_transfer(self):
        server._save_apple_subscription(self.old_user, self.status)
        with self.assertRaises(server.ApiError) as error:
            server._save_apple_subscription(
                self.new_user, {**self.status, 'active': 0, 'app_account_token_matches': False},
                allow_transfer=True)
        self.assertEqual(error.exception.code, 'purchase_account_mismatch')

    def test_disabling_sandbox_blocks_access_and_refresh_without_deleting_it(self):
        stale = {**self.status,
                 'checked_at': (datetime.now(timezone.utc) - timedelta(minutes=6)).isoformat()}
        server._save_apple_subscription(self.old_user, stale)
        with patch.object(apple_subscriptions, 'enabled', return_value=True), \
                patch.object(apple_subscriptions, 'refresh_status', return_value=self.status) as refresh:
            with patch.dict(os.environ, {'APPLE_SUBSCRIPTIONS_ALLOW_SANDBOX': 'false'}):
                self.assertFalse(server.account(self.old_user)['subscriptionActive'])
                refresh.assert_not_called()
                rows = server.atomic(lambda db: db.apple_subscriptions(self.old_user))
                self.assertEqual(len(rows), 1)
                self.assertEqual(rows[0]['environment'], 'Sandbox')
            self.assertTrue(server.account(self.old_user)['subscriptionActive'])
            refresh.assert_called_once_with('123', 'Sandbox')

    def test_disabling_sandbox_does_not_block_production_access_or_refresh(self):
        production = {**self.status, 'environment': 'Production',
                      'checked_at': (datetime.now(timezone.utc) - timedelta(minutes=6)).isoformat()}
        server._save_apple_subscription(self.old_user, production)
        with patch.dict(os.environ, {'APPLE_SUBSCRIPTIONS_ALLOW_SANDBOX': 'false'}), \
                patch.object(apple_subscriptions, 'enabled', return_value=True), \
                patch.object(apple_subscriptions, 'refresh_status',
                             return_value={**production, 'checked_at': datetime.now(timezone.utc).isoformat()}) as refresh:
            self.assertTrue(server.account(self.old_user)['subscriptionActive'])
            refresh.assert_called_once_with('123', 'Production')


if __name__ == '__main__':
    unittest.main()
