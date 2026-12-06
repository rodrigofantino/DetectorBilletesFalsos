import base64
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

import server


class ServerTest(unittest.TestCase):
    def setUp(self):
        self.directory = TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.enterContext(patch.object(server, 'DB', Path(self.directory.name) / 'test.sqlite3'))
        server.initialize()
        self.token = server.provision('test-user')
        self.notes = {'ars_20000': {'denomination': '20000'}}
        self.request = {
            'noteId': 'ars_20000', 'language': 'es',
            'images': [base64.b64encode(b'\xff\xd8\xff' + bytes([i]) + b'\xff\xd9').decode() for i in range(3)],
        }

    def inspect(self, note, language, images):
        self.assertEqual(note['denomination'], '20000')
        self.assertEqual(language, 'es')
        self.assertEqual(len(images), 3)
        return {'summary': 'Image comparison', 'confidence': 'low', 'features': []}

    def analyze(self, request_id):
        return server.analyze('test-user', request_id, self.request, self.notes, self.inspect)

    def firebase_claims(self, uid='identity-1', provider='google.com'):
        return {
            'uid': uid, 'firebase': {'sign_in_provider': provider}, 'email': 'same@example.test',
            'auth_time': int(datetime.now(timezone.utc).timestamp()),
        }

    def test_android_guest_reinstalls_and_keeps_the_remaining_trial(self):
        with patch.dict('os.environ', {'GUEST_SESSION_SECRET': 'test-key-' * 8}):
            def install(_):
                return server.guest_session({'platform': 'android'}, android_proof=Mock(return_value='0123456789abcdef'))

            with ThreadPoolExecutor(4) as pool:
                sessions = list(pool.map(install, range(4)))
            self.assertTrue(all(session == sessions[0] for session in sessions))
            user = server.authenticate('Bearer ' + sessions[0]['bearer'])
            self.assertEqual(server.account(user)['credits'], 2)
            server.analyze(user, 'guest-first-report', self.request, self.notes, self.inspect)
            self.assertEqual(server.account(install(0)['userId'])['credits'], 1)
            server.analyze(user, 'guest-second-report', self.request, self.notes, self.inspect)
            self.assertEqual(server.account(install(0)['userId'])['credits'], 0)
            with self.assertRaises(server.ApiError):
                server.guest_session({'platform': 'android'}, android_proof=Mock(
                    side_effect=server.guest_devices.GuestProofError('invalid_device_proof')))

    def test_ios_guest_reinstall_does_not_mint_another_trial(self):
        bits = {'bit0': False, 'bit1': True}

        def check(_data, action, value=None):
            if action == 'query_two_bits':
                return dict(bits)
            bits.update(value)

        with patch.dict('os.environ', {'GUEST_SESSION_SECRET': 'test-key-' * 8, 'APPLE_DEVICECHECK_TRIAL_BIT': 'bit0'}):
            first = server.guest_session({'platform': 'ios', 'installationId': 'a' * 43}, apple_check=check)
            repeated = server.guest_session({'platform': 'ios', 'installationId': 'b' * 43}, apple_check=check)
            self.assertEqual(bits, {'bit0': True, 'bit1': True})
            self.assertEqual(server.account(first['userId'])['credits'], 2)
            self.assertEqual(server.account(repeated['userId'])['credits'], 0)

    def test_guest_failure_diagnostics_exclude_sensitive_exception_details(self):
        request = {'platform': 'ios', 'installationId': 'a' * 43,
                   'deviceToken': 'private-device-token'}
        with patch.dict('os.environ', {'GUEST_SESSION_SECRET': 'test-key-' * 8}), \
                self.assertLogs(level='ERROR') as logs:
            with self.assertRaises(server.ApiError) as raised:
                server.guest_session(request, apple_check=Mock(
                    side_effect=json.JSONDecodeError('private-device-token', 'private-body', 0)))
        self.assertEqual((raised.exception.status, raised.exception.code), (503, 'guest_unavailable'))
        self.assertEqual(len(logs.output), 1)
        self.assertIn('stage=devicecheck_query category=invalid_json', logs.output[0])
        self.assertNotIn('private-device-token', logs.output[0])
        self.assertNotIn('private-body', logs.output[0])

    def test_ios_devicecheck_uses_distinct_tokens_for_query_and_update(self):
        key = Path(self.directory.name) / 'devicecheck-key.p8'
        key.write_text('test key')
        environment = {
            'APPLE_GUEST_ENABLED': 'true', 'APPLE_DEVICECHECK_KEY_FILE': str(key),
            'APPLE_DEVICECHECK_KEY_ID': 'key-id', 'APPLE_DEVICECHECK_TEAM_ID': 'team-id',
        }
        proof = {'deviceToken': 'query-token-' * 3, 'updateDeviceToken': 'update-token-' * 3}
        response = Mock()
        response.__enter__ = Mock(return_value=response)
        response.__exit__ = Mock(return_value=False)
        response.read.side_effect = [b'Bit State Not Found', b'']
        with patch.dict('os.environ', environment), \
                patch.dict('sys.modules', {'jwt': SimpleNamespace(encode=lambda *a, **k: 'jwt')}), \
                patch('urllib.request.urlopen', return_value=response) as send:
            self.assertEqual(server.guest_devices.apple_device_check(proof, 'query_two_bits'),
                             {'bit0': False, 'bit1': False})
            server.guest_devices.apple_device_check(proof, 'update_two_bits', {'bit0': True})
            self.assertEqual([json.loads(call.args[0].data)['device_token'] for call in send.call_args_list],
                             [proof['deviceToken'], proof['updateDeviceToken']])
            with self.assertRaises(server.guest_devices.GuestProofError):
                server.guest_devices.apple_device_check(
                    {'deviceToken': proof['deviceToken'], 'updateDeviceToken': proof['deviceToken']},
                    'update_two_bits', {'bit0': True})

    def test_ios_devicecheck_accepts_alternate_missing_bit_state_response(self):
        key = Path(self.directory.name) / 'devicecheck-key.p8'
        key.write_text('test key')
        environment = {
            'APPLE_GUEST_ENABLED': 'true', 'APPLE_DEVICECHECK_KEY_FILE': str(key),
            'APPLE_DEVICECHECK_KEY_ID': 'key-id', 'APPLE_DEVICECHECK_TEAM_ID': 'team-id',
        }
        response = Mock()
        response.__enter__ = Mock(return_value=response)
        response.__exit__ = Mock(return_value=False)
        response.read.return_value = b'Failed to find bit state\n'
        with patch.dict('os.environ', environment), \
                patch.dict('sys.modules', {'jwt': SimpleNamespace(encode=lambda *a, **k: 'jwt')}), \
                patch('urllib.request.urlopen', return_value=response):
            self.assertEqual(server.guest_devices.apple_device_check(
                {'deviceToken': 'query-token-' * 3}, 'query_two_bits'),
                {'bit0': False, 'bit1': False})

    def test_ios_ambiguous_devicecheck_update_does_not_repeat_trial(self):
        bits = {'bit0': False, 'bit1': False}

        def check(_data, action, value=None):
            if action == 'query_two_bits':
                return dict(bits)
            bits.update(value)
            raise TimeoutError('Apple updated the bit but the response was lost')

        request = {'platform': 'ios', 'installationId': 'a' * 43}
        with patch.dict('os.environ', {'GUEST_SESSION_SECRET': 'test-key-' * 8, 'APPLE_DEVICECHECK_TRIAL_BIT': 'bit0'}):
            with self.assertRaises(server.ApiError):
                server.guest_session(request, apple_check=check)
            session = server.guest_session(request, apple_check=check)
            self.assertEqual(server.account(session['userId'])['credits'], 0)

    def test_verified_play_guest_restore_moves_access_without_copying_trial(self):
        with patch.dict('os.environ', {'GUEST_SESSION_SECRET': 'test-key-' * 8}):
            def device(value):
                return server.guest_session({'platform': 'android'}, android_proof=lambda _: value)['userId']

            first, second = device('first'), device('second')
        token = 'guest-play-token'
        expiry = datetime.now(timezone.utc) + timedelta(days=30)
        purchase = {
            'externalAccountIdentifiers': {'obfuscatedExternalAccountId': server.play_account_id(first)},
            'subscriptionState': 'SUBSCRIPTION_STATE_ACTIVE',
            'lineItems': [{'productId': 'fakebilldetector_ai', 'offerDetails': {'basePlanId': 'month'},
                           'autoRenewingPlan': {}, 'expiryTime': expiry.isoformat(),
                           'latestSuccessfulOrderId': 'GPA.test'}],
        }
        order = {'purchaseToken': token, 'state': 'PROCESSED', 'lineItems': [
            {'productId': 'fakebilldetector_ai', 'total': {'currencyCode': 'USD', 'units': '4', 'nanos': 990000000}},
        ]}
        server.record_play_subscription(first, token, request=Mock(side_effect=[purchase, order]))
        self.assertTrue(server.account(first)['subscriptionActive'])
        with self.assertRaises(server.ApiError):
            server.record_play_subscription(second, token, request=Mock(side_effect=[purchase, order]))
        server.record_play_subscription(second, token, request=Mock(side_effect=[purchase, order]), allow_transfer=True)
        self.assertFalse(server.account(first)['subscriptionActive'])
        self.assertTrue(server.account(second)['subscriptionActive'])
        self.assertEqual(server.account(second)['credits'], 2)

    def test_play_paid_plans_grant_access_only_until_expiry(self):
        for plan in ('month', 'year'):
            with self.subTest(plan=plan):
                user = server.authenticate('Bearer signed.firebase.token', Mock(return_value=self.firebase_claims(plan)))
                token = f'verified-token-{plan}'
                expiry = datetime.now(timezone.utc) + timedelta(days=30 if plan == 'month' else 365)
                purchase = {
                    'externalAccountIdentifiers': {'obfuscatedExternalAccountId': server.digest(user)},
                    'subscriptionState': 'SUBSCRIPTION_STATE_ACTIVE',
                    'acknowledgementState': 'ACKNOWLEDGEMENT_STATE_PENDING',
                    'lineItems': [{'productId': 'fakebilldetector_ai', 'offerDetails': {'basePlanId': plan},
                                   'autoRenewingPlan': {}, 'expiryTime': expiry.isoformat(),
                                   'latestSuccessfulOrderId': 'GPA.test'}],
                }
                order = {'purchaseToken': token, 'state': 'PROCESSED', 'lineItems': [
                    {'productId': 'fakebilldetector_ai', 'total': {'currencyCode': 'USD', 'units': '4', 'nanos': 990000000}},
                ]}
                request = Mock(side_effect=[purchase, order, None])
                server.record_play_subscription(user, token, request=request)
                snapshot = server.account(user)
                self.assertTrue(snapshot['subscriptionActive'])
                self.assertTrue(snapshot['premium'])
                self.assertEqual(snapshot['subscriptionPlan'], plan)
                self.assertLessEqual(datetime.fromisoformat(snapshot['subscriptionValidUntil']), expiry)
                self.assertEqual(snapshot['credits'], 2)
                request.assert_called_with(f'purchases/subscriptions/fakebilldetector_ai/tokens/{token}:acknowledge',
                                           acknowledge=True)
                with server.transaction() as db:
                    db.execute('UPDATE users SET credits=0 WHERE id=?', (user,))
                server.analyze(user, f'{plan}-zero-credits', self.request, self.notes, self.inspect)
                self.assertEqual(server.account(user)['credits'], 0)
                with self.assertRaises(server.ApiError) as failure:
                    server.analyze(user, f'{plan}-failed-report', self.request, self.notes,
                                   Mock(side_effect=ValueError('upstream failure')))
                self.assertEqual(failure.exception.code, 'analysis_failed')
                self.assertEqual(server.account(user)['credits'], 0)
                purchase.update(subscriptionState='SUBSCRIPTION_STATE_CANCELED',
                                acknowledgementState='ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED')
                server.record_play_subscription(
                    user, token, request=Mock(side_effect=[purchase, {**order, 'state': 'PENDING_REFUND'}]))
                self.assertTrue(server.account(user)['subscriptionActive'])
                for state in ('REFUNDED', 'PARTIALLY_REFUNDED'):
                    server.record_play_subscription(
                        user, token, request=Mock(side_effect=[purchase, {**order, 'state': state}]))
                    snapshot = server.account(user)
                    self.assertFalse(snapshot['premium'])
                    self.assertFalse(snapshot['subscriptionActive'])
                purchase['subscriptionState'] = 'SUBSCRIPTION_STATE_EXPIRED'
                server.record_play_subscription(user, token, request=Mock(side_effect=[purchase]))
                snapshot = server.account(user)
                self.assertFalse(snapshot['premium'])
                self.assertFalse(snapshot['subscriptionActive'])
                self.assertIsNone(snapshot['subscriptionValidUntil'])

    def test_play_purchase_must_match_account_and_positive_paid_order(self):
        user = server.authenticate('Bearer signed.firebase.token', Mock(return_value=self.firebase_claims()))
        token = 'verified-token-free'
        expiry = datetime.now(timezone.utc) + timedelta(days=30)
        purchase = {
            'externalAccountIdentifiers': {'obfuscatedExternalAccountId': 'other-account'},
            'subscriptionState': 'SUBSCRIPTION_STATE_ACTIVE',
            'acknowledgementState': 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
            'lineItems': [{'productId': 'fakebilldetector_ai', 'offerDetails': {'basePlanId': 'month'},
                           'autoRenewingPlan': {}, 'expiryTime': expiry.isoformat(),
                           'latestSuccessfulOrderId': 'GPA.test'}],
        }
        with self.assertRaises(server.ApiError) as denied:
            server.record_play_subscription(user, token, request=Mock(return_value=purchase))
        self.assertEqual(denied.exception.code, 'purchase_account_mismatch')
        purchase['externalAccountIdentifiers']['obfuscatedExternalAccountId'] = server.digest(user)
        with patch.dict('os.environ', {'PLAY_ALLOW_TEST_PURCHASES': 'false'}):
            with self.assertRaises(server.ApiError) as denied:
                server.record_play_subscription(user, token, request=Mock(return_value={**purchase, 'testPurchase': {}}))
            self.assertEqual(denied.exception.code, 'invalid_purchase')
        order = {'purchaseToken': token, 'state': 'PROCESSED', 'lineItems': [
            {'productId': 'fakebilldetector_ai', 'total': {'currencyCode': 'USD', 'units': '0'}},
        ]}
        server.record_play_subscription(user, token, request=Mock(side_effect=[purchase, order]))
        snapshot = server.account(user)
        self.assertFalse(snapshot['subscriptionActive'])
        order['lineItems'][0]['total']['units'] = '4'
        server.record_play_subscription(user, token, request=Mock(side_effect=[purchase, order]))
        self.assertTrue(server.account(user)['subscriptionActive'])
        order['lineItems'][0]['total']['units'] = '0'
        server.record_play_subscription(user, token, request=Mock(side_effect=[purchase, order]))
        self.assertFalse(server.account(user)['subscriptionActive'])

    def test_play_zero_value_renewal_keeps_only_previous_paid_period(self):
        user = server.authenticate('Bearer signed.firebase.token', Mock(return_value=self.firebase_claims()))
        token = 'verified-token-resubscribe'
        expiry = datetime.now(timezone.utc) + timedelta(days=10)
        item = {'productId': 'fakebilldetector_ai', 'offerDetails': {'basePlanId': 'month'},
                'autoRenewingPlan': {}, 'expiryTime': expiry.isoformat(), 'latestSuccessfulOrderId': 'GPA.paid'}
        purchase = {
            'externalAccountIdentifiers': {'obfuscatedExternalAccountId': server.digest(user)},
            'subscriptionState': 'SUBSCRIPTION_STATE_ACTIVE',
            'acknowledgementState': 'ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED',
            'lineItems': [item],
        }
        paid = {'purchaseToken': token, 'state': 'PROCESSED', 'lineItems': [
            {'productId': 'fakebilldetector_ai', 'total': {'currencyCode': 'USD', 'units': '5'}},
        ]}
        confirmation = {**paid, 'lineItems': [
            {'productId': 'fakebilldetector_ai', 'total': {'currencyCode': 'USD', 'units': '0'}},
        ]}
        server.record_play_subscription(user, token, request=Mock(side_effect=[purchase, paid]))
        item.update(latestSuccessfulOrderId='GPA.confirmation',
                    expiryTime=(expiry + timedelta(days=30)).isoformat())
        request = Mock(side_effect=[purchase, confirmation, paid])
        server.record_play_subscription(user, token, request=request)
        request.assert_called_with('orders/GPA.paid')
        self.assertTrue(server.account(user)['subscriptionActive'])
        row = server.atomic(lambda db: db.get('play_subscriptions', user, server.digest(token)))
        self.assertEqual(server.parse_play_time(row['expiry']), expiry)
        self.assertEqual(row['paid_order_id'], 'GPA.paid')

        refunded = {**paid, 'state': 'REFUNDED'}
        server.record_play_subscription(user, token, request=Mock(side_effect=[purchase, confirmation, refunded]))
        self.assertFalse(server.account(user)['subscriptionActive'])

    def test_verified_firebase_uid_gets_two_credits_once_across_devices(self):
        verify = Mock(return_value=self.firebase_claims())
        tokens = [f'Bearer header.payload.signature{index}' for index in range(8)]
        with ThreadPoolExecutor(8) as pool:
            users = list(pool.map(lambda token: server.authenticate(token, verify), tokens))
        self.assertEqual(set(users), {'firebase:identity-1'})
        self.assertTrue(all(call.kwargs == {'check_revoked': True} for call in verify.call_args_list))
        user = users[0]
        self.assertEqual(server.account(user)['credits'], 2)
        first_report = server.analyze(user, 'firebase_report', self.request, self.notes, self.inspect)
        self.assertEqual(first_report['credits'], 1)
        resumed_user = server.authenticate('Bearer another.device.signature', verify)
        resumed_account = server.account(resumed_user)
        self.assertEqual(resumed_account['credits'], 1)
        self.assertEqual(len(resumed_account['history']), 1)
        self.assertEqual(resumed_account['history'][0]['id'], first_report['id'])
        self.assertEqual(resumed_account['history'][0]['report'], first_report['report'])
        linked_account = Mock(return_value=self.firebase_claims(provider='apple.com'))
        self.assertEqual(server.authenticate(tokens[0], linked_account), user)
        self.assertEqual(server.account(user)['credits'], 1)
        second_report = server.analyze(resumed_user, 'second_firebase_report', self.request, self.notes, self.inspect)
        self.assertEqual(second_report['credits'], 0)
        self.assertEqual(len(server.account(user)['history']), 2)
        another_account = Mock(return_value=self.firebase_claims(uid='identity-2', provider='apple.com'))
        another_user = server.authenticate(tokens[0], another_account)
        self.assertNotEqual(another_user, user)
        self.assertEqual(server.account(another_user)['credits'], 2)
        self.assertNotEqual(server.account(another_user)['playAccountId'], server.account(user)['playAccountId'])

    def test_firebase_requires_allowed_verified_provider(self):
        for provider in ('anonymous', 'password', 'custom'):
            verify = Mock(return_value=self.firebase_claims(provider=provider))
            with self.subTest(provider=provider), self.assertRaises(server.ApiError) as result:
                server.authenticate('Bearer header.payload.signature', verify)
            self.assertEqual(result.exception.code, 'unauthorized')
        verify = Mock(side_effect=server.ApiError(401, 'unauthorized'))
        with self.assertRaises(server.ApiError):
            server.authenticate('Bearer header.payload.signature', verify)
        self.assertEqual(server.authenticate('Bearer ' + self.token, verify), 'test-user')
        self.assertIsNone(server.atomic(lambda db: db.get('users', 'firebase:identity-1')))

    def test_firebase_deletion_requires_recent_login_and_retries_partial_failure(self):
        token = 'Bearer header.payload.signature'
        claims = self.firebase_claims()
        verify = Mock(return_value=claims)
        user = server.authenticate(token, verify)
        user_row = {'user_id': user}
        server.analyze(user, 'firebase_report', self.request, self.notes, self.inspect)

        def seed(db):
            db.put('purchases', {**user_row, 'token': 'test-purchase', 'consumed': 1})
            db.put('premium_users', user_row)
            db.put('identification_usage', {**user_row, 'day': '2026-01-01', 'attempts': 1})
            db.put('identifications', {**user_row, 'id': 'pending', 'created_at': '2026-01-01', 'result': None})
            db.put('premium_reservations', {**user_row, 'report_id': 'pending'})

        server.atomic(seed)
        delete_identity = Mock(side_effect=[server.ApiError(503, 'account_deletion_unavailable'), None])
        old = {**claims, 'auth_time': claims['auth_time'] - server.RECENT_AUTH_SECONDS - 1}
        with self.assertRaises(server.ApiError) as stale:
            server.delete_account(token, Mock(return_value=old), delete_identity)
        self.assertEqual(stale.exception.code, 'recent_login_required')
        with self.assertRaises(server.ApiError) as legacy:
            server.delete_account('Bearer ' + self.token, verify, delete_identity)
        self.assertEqual(legacy.exception.code, 'unauthorized')
        delete_identity.assert_not_called()

        with self.assertRaises(server.ApiError) as failed:
            server.delete_account(token, verify, delete_identity)
        self.assertEqual(failed.exception.code, 'account_deletion_unavailable')
        with self.assertRaises(server.ApiError) as deleted:
            server.authenticate(token, verify)
        self.assertEqual(deleted.exception.code, 'account_deleted')
        with server.transaction() as db:
            for table in ('reports', 'purchases', 'premium_users',
                          'identification_usage', 'identifications', 'premium_reservations'):
                self.assertIsNone(db.execute(f'SELECT * FROM {table} WHERE user_id=?', (user,)).fetchone())
            self.assertIsNone(db.execute('SELECT * FROM users WHERE id=?', (user,)).fetchone())
        self.assertEqual(server.account('test-user')['credits'], 2)
        revalidate = Mock(side_effect=lambda _, check_revoked: self.fail('Revalidation after deletion')
                          if check_revoked else claims)
        self.assertEqual(server.delete_account(token, revalidate, delete_identity), {'deleted': True})
        self.assertEqual(server.delete_account(token, revalidate, delete_identity), {'deleted': True})
        self.assertEqual(delete_identity.call_count, 2)

    def test_in_flight_report_cannot_recreate_deleted_account_data(self):
        token = 'Bearer header.payload.signature'
        verify = Mock(return_value=self.firebase_claims())
        user = server.authenticate(token, verify)

        def inspect(*args):
            server.delete_account(token, verify, Mock())
            return self.inspect(*args)

        with self.assertRaises(server.ApiError) as deleted:
            server.analyze(user, 'in_flight_report', self.request, self.notes, inspect)
        self.assertEqual(deleted.exception.code, 'account_deleted')
        self.assertIsNone(server.atomic(lambda db: db.get('reports', user, 'in_flight_report')))

    def test_retry_and_history_do_not_charge_twice(self):
        self.assertEqual(server.authenticate('Bearer ' + self.token), 'test-user')
        first = self.analyze('request_1')
        self.assertEqual(first, self.analyze('request_1'))
        self.assertEqual(server.account('test-user')['credits'], 1)
        self.assertEqual(len(server.account('test-user')['history']), 1)
        self.assertEqual(server.account('test-user')['history'][0]['report'], first['report'])

    def test_paired_initial_report_and_optional_photos_reuse_one_credit(self):
        front, back, backlight = self.request['images']
        detail = base64.b64encode(b'\xff\xd8\xffdetail\xff\xd9').decode()
        notes = {'ars_20000': {
            'currency': 'ars', 'security_features': ['A windowed security thread', 'Microprinting', 'Watermark'],
        }}
        match = {'status': 'matched', 'candidates': [{'noteId': 'ars_20000', 'reason': 'Design'}],
                 'observation': 'Matched', 'serialNumber': 'ABC12345'}
        identify_model = Mock(return_value=match)
        identification = server.identify('test-user', {'image': front, 'backImage': back, 'language': 'es'},
                                         notes, identify_model)
        identify_model.assert_called_once_with(front, 'es', notes)
        self.assertEqual(identification['captureRoles'], ['front', 'back'])
        self.assertEqual(identification['detailFeature'], 'microprint')
        initial = {**self.request, 'images': [front, back], 'imageRoles': ['front', 'back'], 'reportStage': 'initial'}
        report_model = Mock(side_effect=lambda *args: {'summary': ', '.join(args[3])})
        with self.assertRaises(server.ApiError) as wrong_back:
            server.analyze('test-user', 'paired_report', {**initial, 'images': [front, backlight]}, notes, report_model)
        self.assertEqual(wrong_back.exception.code, 'identification_required')
        first = server.analyze('test-user', 'paired_report', initial, notes, report_model)
        self.assertEqual(first['credits'], 1)
        self.assertTrue(first['report']['detailAvailable'])
        self.assertTrue(first['report']['backlightAvailable'])
        self.assertEqual(first['report']['serialNumber'], 'ABC12345')
        upgrade = {**initial, 'images': [front, back, backlight], 'imageRoles': ['front', 'back', 'backlight'],
                   'reportStage': 'refinement'}
        with self.assertRaises(server.ApiError) as failure:
            server.analyze('test-user', first['id'], upgrade, notes, Mock(side_effect=ValueError))
        self.assertEqual(failure.exception.code, 'analysis_failed')
        self.assertEqual(server.account('test-user')['history'][0]['report'], first['report'])
        second = server.analyze('test-user', first['id'], upgrade, notes, report_model)
        self.assertEqual(second['id'], first['id'])
        self.assertEqual(second['credits'], 1)
        self.assertTrue(second['report']['detailAvailable'])
        self.assertFalse(second['report']['backlightAvailable'])
        final_payload = {**upgrade, 'images': [front, back, detail, backlight], 'imageRoles': list(server.ROLES)}
        final = server.analyze('test-user', first['id'], final_payload, notes, report_model)
        self.assertEqual(final['credits'], 1)
        self.assertFalse(final['report']['detailAvailable'])
        self.assertFalse(final['report']['backlightAvailable'])
        self.assertEqual(server.analyze('test-user', first['id'], final_payload, notes, report_model), final)
        self.assertEqual(server.analyze('test-user', first['id'], upgrade, notes, report_model), final)
        self.assertEqual(server.analyze('test-user', first['id'], initial, notes, report_model), final)
        self.assertEqual(report_model.call_count, 3)
        self.assertEqual(server.account('test-user')['history'][0]['report'], final['report'])
        self.assertNotIn(server.REFINEMENT_STATE, final['report'])

    def test_readable_microprint_does_not_request_another_photo(self):
        self.assertFalse(server.microprint_needs_detail({'features': [{'microprint': True, 'status': 'consistent'}]}))
        self.assertTrue(server.microprint_needs_detail({'features': [{'microprint': True, 'status': 'partial'}]}))

    def test_balance_is_atomic(self):
        def attempt(index):
            try:
                self.analyze(f'request_{index}')
                return True
            except server.ApiError as error:
                self.assertEqual(error.code, 'no_credits')
                return False

        with ThreadPoolExecutor(6) as pool:
            self.assertEqual(sum(pool.map(attempt, range(6))), 2)
        self.assertEqual(server.account('test-user')['credits'], 0)

    def test_model_failure_refunds(self):
        def fail(*args):
            raise ValueError('fake upstream failure')

        with self.assertRaises(server.ApiError) as context:
            server.analyze('test-user', 'request_1', self.request, self.notes, fail)
        self.assertEqual(context.exception.code, 'analysis_failed')
        self.assertEqual(server.account('test-user')['credits'], 2)
        self.analyze('request_1')

    def test_premium_analyzes_with_zero_credits_without_debit_or_refund(self):
        with server.transaction() as db:
            db.execute("UPDATE users SET credits=0 WHERE id='test-user'")
            db.execute("INSERT INTO premium_users VALUES ('test-user')")
        self.assertTrue(server.account('test-user')['premium'])
        self.analyze('premium_success')
        self.assertEqual(server.account('test-user')['credits'], 0)

        def fail(*args):
            raise ValueError('fake upstream failure')

        with self.assertRaises(server.ApiError):
            server.analyze('test-user', 'premium_failure', self.request, self.notes, fail)
        with server.transaction() as db:
            db.execute("INSERT INTO reports VALUES ('test-user', 'orphaned', 'ars_20000', 'fingerprint', 'date', NULL)")
            db.execute("INSERT INTO premium_reservations VALUES ('test-user', 'orphaned')")
        server.recover_orphaned_reservations()
        self.assertEqual(server.account('test-user')['credits'], 0)
        self.assertEqual(len(server.account('test-user')['history']), 1)

    def test_identification_filters_invented_ids_and_does_not_spend_analysis(self):
        def inspect(image, language, notes):
            return {'status': 'matched', 'observation': 'Series uncertain', 'candidates': [
                {'noteId': 'invented', 'reason': 'Unknown'},
                {'noteId': 'ars_20000', 'reason': 'Visible issuer'},
            ]}

        request = {'image': self.request['images'][0], 'language': 'es'}
        result = server.identify('test-user', request, self.notes, inspect)
        self.assertEqual(result['status'], 'ambiguous')
        self.assertEqual(result['candidates'][0]['noteId'], 'ars_20000')
        self.assertEqual(len(result['candidates']), 1)
        self.assertEqual(server.account('test-user')['credits'], 2)
        with patch.object(server, 'IDENTIFICATIONS_PER_DAY', 1):
            self.assertEqual(server.identify('test-user', request, self.notes, None), result)
            with self.assertRaises(server.ApiError) as limited:
                server.identify('test-user', {**request, 'image': self.request['images'][1]}, self.notes, inspect)
            self.assertEqual(limited.exception.code, 'identification_limit')

    def test_backlight_accepted_and_evidence_requires_present_photo(self):
        fourth = base64.b64encode(b'\xff\xd8\xff4\xff\xd9').decode()
        images = [*self.request['images'], fourth]
        features = [
            {'name': 'Watermark', 'status': 'consistent', 'observation': 'Visible', 'photo': 'backlight'},
            {'name': 'Raised print', 'status': 'unverified', 'observation': 'Needs touch', 'photo': 'none'},
        ]
        payload = {'summary': 'Read', 'confidence': 'high', 'features': features}
        with patch.object(server, 'structured_response', return_value=payload) as upstream:
            result = server.analyze('test-user', 'request_4', {**self.request, 'images': images}, self.notes)
            self.assertEqual(result['report']['features'][0]['photo'], 'backlight')
            self.assertEqual(result['report']['confidence'], 'high')
            self.assertEqual(result['report']['confidenceScope'], 'visual_observations')
            self.assertEqual(upstream.call_args.args[0][-2]['text'], 'backlight')
            result = server.analyze('test-user', 'request_3', self.request, self.notes)
            self.assertEqual(result['report']['features'][0]['status'], 'unverified')
            self.assertEqual(result['report']['features'][0]['photo'], 'none')
            self.assertEqual(result['report']['confidence'], 'low')

    def test_wear_limits_only_the_affected_feature(self):
        features = [
            {'name': 'Thread', 'status': 'inconsistent', 'observation': 'The location is torn.',
             'photo': 'front', 'microprint': False, 'wearLimitsCheck': True},
            {'name': 'Watermark', 'status': 'partial', 'observation': 'A faint clue remains under a fold.',
             'photo': 'backlight', 'microprint': False, 'wearLimitsCheck': True},
            {'name': 'Print', 'status': 'consistent', 'observation': 'The mark is clear.',
             'photo': 'front', 'microprint': False, 'wearLimitsCheck': False},
            {'name': 'Portrait watermark', 'status': 'consistent',
             'observation': 'The portrait matches; a fold obscures the remaining details.',
             'photo': 'backlight', 'microprint': False, 'wearLimitsCheck': True},
        ]
        payload = {'summary': 'The thread conflicts with the reference.', 'confidence': 'medium', 'features': features}
        with patch.object(server, 'structured_response', return_value=payload):
            result = server.model_report(self.notes['ars_20000'], 'es', self.request['images'],
                                         ['front', 'back', 'backlight'])
        self.assertEqual([item['status'] for item in result['features']],
                         ['unverified', 'partial', 'consistent', 'consistent'])
        self.assertEqual([item['wearLimitsCheck'] for item in result['features']], [True, True, False, True])
        self.assertEqual(result['features'][0]['observation'], '')
        self.assertEqual(result['summary'], '')

    def test_missing_photo_cannot_support_a_wear_warning(self):
        feature = {'name': 'Thread', 'status': 'inconsistent', 'observation': 'Torn thread.',
                   'photo': 'backlight', 'microprint': False, 'wearLimitsCheck': True}
        payload = {'summary': 'The thread is torn.', 'confidence': 'high', 'features': [feature]}
        with patch.object(server, 'structured_response', return_value=payload):
            result = server.model_report(self.notes['ars_20000'], 'es', self.request['images'][:2],
                                         ['front', 'back'])
        self.assertEqual(result['features'][0]['status'], 'unverified')
        self.assertEqual(result['features'][0]['photo'], 'none')
        self.assertFalse(result['features'][0]['wearLimitsCheck'])
        self.assertEqual(result['features'][0]['observation'], '')
        self.assertEqual(result['summary'], '')
        self.assertEqual(result['confidence'], 'low')

    def test_capture_plan_only_requests_documented_photo_targets(self):
        note = {
            'security_features_texts': {'en': [
                'Raised printing and tactile bars.',
                'Watermark visible under ultraviolet light.',
                'Hidden numeral visible when held horizontally in bright light.',
                'Color-shifting ink.',
            ]},
            'watermark_text': 'The note does not use a modern watermark.',
        }
        self.assertEqual(server.capture_plan(note), {
            'captureRoles': ['front', 'back'], 'detailFeature': None,
        })
        note['security_features_texts']['en'].append('A windowed security thread with a dynamic effect.')
        self.assertEqual(server.capture_plan(note), {
            'captureRoles': ['front', 'back', 'detail'], 'detailFeature': 'thread',
        })
        note['security_features_texts']['en'].append('Paper watermark visible when held to the light.')
        self.assertEqual(server.capture_plan(note), {
            'captureRoles': ['front', 'back', 'detail', 'backlight'], 'detailFeature': 'thread',
        })
        backlit_only = {'security_features': ['Visible security thread when held to the light.']}
        self.assertEqual(server.capture_plan(backlit_only), {
            'captureRoles': ['front', 'back', 'backlight'], 'detailFeature': None,
        })

    def test_adaptive_analysis_reuses_exact_matched_front_and_serial(self):
        note = self.notes['ars_20000']
        note['security_features'] = ['Paper watermark visible when held to the light.']
        identify_request = {'image': self.request['images'][0], 'language': 'es'}
        report_request = {**self.request, 'imageRoles': ['front', 'back', 'backlight']}
        match = {
            'status': 'matched', 'observation': 'Readable portrait',
            'candidates': [{'noteId': 'ars_20000', 'reason': 'Visible issuer'}],
            'serialNumber': '  AD   12345678 ',
        }
        with self.assertRaises(server.ApiError) as missing:
            server.analyze('test-user', 'no_match', report_request, self.notes)
        self.assertEqual(missing.exception.code, 'identification_required')
        identification = server.identify('test-user', identify_request, self.notes, lambda *_: match)
        self.assertEqual(identification['captureRoles'], report_request['imageRoles'])
        self.assertEqual(identification['candidates'][0]['captureRoles'], report_request['imageRoles'])
        self.assertEqual(identification['serialNumber'], 'AD 12345678')
        with self.assertRaises(server.ApiError) as mismatched:
            server.analyze('test-user', 'bad_roles', {**report_request, 'imageRoles': ['front', 'back', 'detail']}, self.notes)
        self.assertEqual(mismatched.exception.code, 'invalid_capture_plan')
        with self.assertRaises(server.ApiError) as another_front:
            server.analyze('test-user', 'bad_front', {**report_request, 'images': self.request['images'][::-1]}, self.notes)
        self.assertEqual(another_front.exception.code, 'identification_required')
        self.assertEqual(server.account('test-user')['credits'], 2)
        payload = {'summary': 'Read', 'confidence': 'high',
                   'features': [{'name': 'Watermark', 'status': 'consistent',
                                 'observation': 'Visible', 'photo': 'backlight'}]}
        with patch.object(server, 'structured_response', return_value=payload) as upstream:
            result = server.analyze('test-user', 'valid_plan', report_request, self.notes)
        self.assertEqual(upstream.call_args.args[0][-2]['text'], 'backlight')
        self.assertEqual(result['report']['serialNumber'], 'AD 12345678')
        self.assertEqual(server.account('test-user')['history'][0]['report'], result['report'])

    def test_legacy_cached_identification_gets_plan_with_no_serial(self):
        match = {'status': 'matched', 'observation': 'Visible issuer',
                 'candidates': [{'noteId': 'ars_20000', 'reason': 'Visible issuer'}]}
        request = {'image': self.request['images'][0], 'language': 'es'}
        first_image_hash = server.image_hash(request['image'])
        fingerprint = server.identification_fingerprint('es', first_image_hash)
        with server.transaction() as db:
            db.execute("INSERT INTO identifications VALUES ('test-user', ?, 'date', ?)",
                       (fingerprint, json.dumps(match)))
        result = server.identify('test-user', request, self.notes, None)
        self.assertEqual(result['captureRoles'], ['front', 'back'])
        self.assertIsNone(result['serialNumber'])
        self.assertIsNone(server.normalized_serial('AB ***1234'))
        self.assertIsNone(server.normalized_serial('Unknown'))
        self.assertIsNone(server.normalize_identification({
            **match, 'status': 'ambiguous', 'serialNumber': 'AB 12345678',
        }, self.notes)['serialNumber'])

    def test_restart_refunds_only_incomplete_reservations(self):
        self.analyze('completed')
        with server.transaction() as db:
            db.execute("UPDATE users SET credits=0 WHERE id='test-user'")
            db.execute("INSERT INTO reports VALUES ('test-user', 'orphaned', 'ars_20000', 'fingerprint', 'date', NULL)")
        server.recover_orphaned_reservations()
        self.assertEqual(server.account('test-user')['credits'], 1)
        self.assertEqual(len(server.account('test-user')['history']), 1)

    def test_redeem_validates_owner_and_retries_consume_without_duplicate_grant(self):
        self.enterContext(patch.dict('os.environ', {'GOOGLE_APPLICATION_CREDENTIALS': 'unused', 'PLAY_CREDIT_SKU': 'banknote_pack', 'PLAY_CREDITS_PER_PACK': '5'}))
        server.provision('other-user')
        data = {'purchaseToken': 'test-purchase-token'}
        consumed = False
        attempts = 0

        def verify(sku, token, consume=False):
            nonlocal consumed, attempts
            self.assertEqual((sku, token), ('banknote_pack', data['purchaseToken']))
            if consume:
                attempts += 1
                if attempts == 1:
                    raise OSError('fake network failure')
                consumed = True
                return None
            return {'obfuscatedExternalAccountId': server.digest('test-user'), 'purchaseState': 0,
                    'consumptionState': int(consumed)}

        with self.assertRaises(server.ApiError) as mismatch:
            server.redeem('other-user', data, verify)
        self.assertEqual(mismatch.exception.code, 'purchase_account_mismatch')
        with self.assertRaises(server.ApiError) as unavailable:
            server.redeem('test-user', data, verify)
        self.assertEqual(unavailable.exception.code, 'payment_verification_failed')
        self.assertEqual(server.account('test-user')['credits'], 7)
        self.assertEqual(server.redeem('test-user', data, verify)['credits'], 7)
        self.assertEqual(server.redeem('test-user', data, verify)['credits'], 7)
        self.assertEqual(attempts, 2)


if __name__ == '__main__':
    unittest.main()
