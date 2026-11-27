import base64
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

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

    def test_retry_and_history_do_not_charge_twice(self):
        self.assertEqual(server.authenticate('Bearer ' + self.token), 'test-user')
        first = self.analyze('request_1')
        self.assertEqual(first, self.analyze('request_1'))
        self.assertEqual(server.account('test-user')['credits'], 1)
        self.assertEqual(len(server.account('test-user')['history']), 1)
        self.assertEqual(server.account('test-user')['history'][0]['report'], first['report'])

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
