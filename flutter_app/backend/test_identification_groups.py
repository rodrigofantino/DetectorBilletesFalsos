import unittest
import base64
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, patch

import server


class IdentificationGroupsTest(unittest.TestCase):
    def setUp(self):
        self.notes = {
            'jpy_1000': {'currency': 'jpy'},
            'ars_20000': {'currency': 'ars'},
            'yen_recent': {'currency': 'jpy'},
            'brl_100': {'currency': 'brl'},
            'eur_20': {'currency': 'eur'},
            'usd_100': {'currency': 'usd'},
            'uyu_500': {'currency': 'uyu'},
        }

    def test_local_currency_then_neighbors_common_currencies_and_recent_ids(self):
        groups = server.identification_groups(self.notes, 'ar', ['yen_recent', 'ars_20000', 'unknown'])
        self.assertEqual([list(group) for group in groups], [
            ['ars_20000'],
            ['yen_recent', 'brl_100', 'eur_20', 'usd_100', 'uyu_500'],
            ['jpy_1000'],
        ])
        self.assertEqual({key: value for group in groups for key, value in group.items()}, self.notes)

    def test_region_with_no_separate_currency_can_use_local_euro(self):
        local, nearby, _ = server.identification_groups(self.notes, 'DE')
        self.assertEqual(list(local), ['eur_20'])
        self.assertEqual(list(nearby), ['usd_100'])

    def test_malformed_region_and_history_leave_common_currency_priority(self):
        groups = server.identification_groups(self.notes, 'es-AR', {'yen_recent': True})
        self.assertEqual(list(groups[0]), ['eur_20', 'usd_100'])
        self.assertIn('ars_20000', groups[1])

    def test_exact_local_match_stops_before_other_groups(self):
        groups = server.identification_groups(self.notes, 'AR')
        inspect = Mock(return_value={
            'status': 'matched', 'candidates': [{'noteId': 'ars_20000', 'reason': 'Front design'}],
            'observation': 'Visible issuer and design', 'serialNumber': None,
        })
        result = server.identify_in_groups('photo', 'es', groups, inspect)
        self.assertEqual(result['status'], 'matched')
        inspect.assert_called_once_with('photo', 'es', groups[0])

    def test_back_is_sent_only_after_front_miss_and_can_resolve_prior_candidate(self):
        groups = server.identification_groups(self.notes, 'AR')
        candidate = {'noteId': 'ars_20000', 'reason': 'Visible design'}
        ambiguous = {'status': 'ambiguous', 'candidates': [candidate], 'observation': 'Needs back'}
        matched = {**ambiguous, 'status': 'matched'}
        for available_groups in (groups, groups[:1]):
            inspect = Mock(side_effect=[ambiguous, matched])
            result = server.identify_in_groups('front', 'es', available_groups, inspect, 'back')
            self.assertEqual(result['status'], 'matched')
            self.assertEqual(inspect.call_args_list[0].kwargs, {})
            self.assertEqual(inspect.call_args_list[1].kwargs, {'back_image': 'back'})
            self.assertIn('ars_20000', inspect.call_args_list[1].args[2])

    def test_clear_non_banknote_stops_before_other_groups_and_web(self):
        outcome = {'status': 'not_banknote', 'candidates': [], 'observation': 'A mug', 'serialNumber': None}
        inspect = Mock(return_value=outcome)
        lookup = Mock()
        request = {
            'image': base64.b64encode(b'\xff\xd8\xffx\xff\xd9').decode(),
            'language': 'es', 'countryHint': 'AR', 'outsideCatalogReview': True,
        }
        with TemporaryDirectory() as directory, patch.object(server, 'DB', Path(directory) / 'db.sqlite3'):
            server.initialize()
            server.provision('test-user')
            result = server.identify('test-user', request, self.notes, inspect, lookup)
            self.assertEqual(result, {**outcome, 'observation': ''})
            self.assertEqual(server.identify('test-user', request, self.notes, inspect, lookup), result)
            with server.transaction() as db:
                saved = db.execute('SELECT result FROM identifications').fetchone()['result']
            self.assertNotIn(outcome['observation'], saved)
            self.assertEqual(server.account('test-user')['credits'], 2)
            self.assertEqual(server.catalog_suggestions(), [])
            inspect.assert_called_once()
            lookup.assert_not_called()

    def test_non_banknote_cannot_override_evidence_or_later_group_matches(self):
        groups = server.identification_groups(self.notes, 'AR')
        non_banknote = {'status': 'not_banknote', 'candidates': [], 'observation': 'A mug', 'serialNumber': None}
        uncertain = {'status': 'ambiguous', 'candidates': [], 'observation': 'Blurry photo'}
        match = {'status': 'matched', 'candidates': [{'noteId': 'jpy_1000', 'reason': 'Visible design'}],
                 'observation': 'Matched'}
        for first_result in ({**non_banknote, 'serialNumber': 'ABC12345'}, {
                **non_banknote, 'candidates': [{'noteId': 'ars_20000', 'reason': 'Possible design'}]}, uncertain):
            with self.subTest(first_result=first_result):
                inspect = Mock(side_effect=[first_result, non_banknote, match])
                result = server.identify_in_groups('photo', 'es', groups, inspect)
                self.assertEqual(result['status'], 'matched')
                self.assertEqual(inspect.call_count, 3)

    def test_web_review_is_saved_once_after_all_groups_miss(self):
        outcome = {'status': 'unidentified', 'candidates': [], 'observation': '', 'serialNumber': None}
        inspect = Mock(return_value=outcome)
        lookup = Mock(return_value={
            'metadata': {'country': 'Argentina', 'currency': 'ars', 'denomination': '500', 'series': 'Example'},
            'observation': 'Front design review',
            'sources': [{'url': 'https://www.bcra.gob.ar/example', 'title': 'Issuer reference'}],
        })
        request = {
            'image': base64.b64encode(b'\xff\xd8\xffx\xff\xd9').decode(),
            'language': 'es', 'countryHint': 'AR', 'outsideCatalogReview': True,
        }
        with TemporaryDirectory() as directory, patch.object(server, 'DB', Path(directory) / 'db.sqlite3'):
            server.initialize()
            server.provision('test-user')
            first = server.identify('test-user', request, self.notes, inspect, lookup)
            retry = server.identify('test-user', request, self.notes, inspect, lookup)
            self.assertEqual(first, retry)
            self.assertEqual(first['status'], 'outside_catalog')
            self.assertEqual(inspect.call_count, 3)
            lookup.assert_called_once()
            with server.transaction() as db:
                suggestions = db.execute('SELECT * FROM catalog_suggestions').fetchall()
            self.assertEqual(len(suggestions), 1)
            self.assertEqual(suggestions[0]['sightings'], 1)
            self.assertNotIn(request['image'], str(dict(suggestions[0])))

    def test_paired_web_fallback_can_start_the_same_initial_report(self):
        images = [base64.b64encode(b'\xff\xd8\xff' + bytes([i]) + b'\xff\xd9').decode() for i in range(2)]
        lookup = Mock(return_value={
            'metadata': {'country': 'Argentina', 'currency': 'ars', 'denomination': '500', 'series': 'Fauna Argentina'},
            'sources': [{'url': 'https://www.bcra.gob.ar/billete-de-500/', 'title': 'Billete de $500'}],
            'securityFeatures': ['Watermark showing a jaguar in transmitted light'],
        })
        inspect = Mock(return_value={'status': 'unidentified', 'candidates': [], 'observation': ''})
        request = {'image': images[0], 'backImage': images[1], 'language': 'es', 'countryHint': 'AR',
                   'outsideCatalogReview': True}
        with TemporaryDirectory() as directory, patch.object(server, 'DB', Path(directory) / 'db.sqlite3'):
            server.initialize()
            server.provision('test-user')
            identity = server.identify('test-user', request, self.notes, inspect, lookup)
            self.assertEqual(identity['status'], 'outside_catalog')
            self.assertEqual(inspect.call_count, 3)
            self.assertEqual(lookup.call_args.kwargs['back_image'], images[1])
            outside = identity['outsideCatalog']
            self.assertEqual(outside['captureRoles'], ['front', 'back'])
            report = server.analyze('test-user', 'paired_outside', {
                'noteId': outside['noteId'], 'language': 'es', 'images': images, 'reportStage': 'initial',
                'imageRoles': ['front', 'back'],
            }, self.notes, Mock(return_value={'summary': 'Initial comparison'}))
            self.assertTrue(report['report']['backlightAvailable'])
            self.assertNotIn('serialNumber', report['report'])
            self.assertEqual(report['credits'], 1)

    def test_outside_search_error_keeps_the_same_photos_retriable(self):
        image = base64.b64encode(b'\xff\xd8\xffx\xff\xd9').decode()
        request = {'image': image, 'language': 'es', 'outsideCatalogReview': True}
        inspect = Mock(return_value={'status': 'unidentified', 'candidates': [], 'observation': ''})
        review = {
            'metadata': {'country': 'Argentina', 'currency': 'ars', 'denomination': '500', 'series': 'Example'},
            'observation': 'Official match',
            'sources': [{'url': 'https://www.bcra.gob.ar/example', 'title': 'Issuer'}],
            'securityFeatures': ['Watermark visible against the light'],
        }
        lookup = Mock(side_effect=[server.outside_catalog.SearchUnavailable(), review])
        with TemporaryDirectory() as directory, patch.object(server, 'DB', Path(directory) / 'db.sqlite3'):
            server.initialize()
            server.provision('test-user')
            first = server.identify('test-user', request, self.notes, inspect, lookup)
            self.assertTrue(first['outsideSearchUnavailable'])
            self.assertNotIn('outsideSearched', first)
            first_pass_calls = inspect.call_count
            final = server.identify('test-user', request, self.notes, inspect, lookup)
            self.assertEqual(inspect.call_count, first_pass_calls)
            self.assertEqual(final['status'], 'outside_catalog')
            self.assertTrue(final['outsideCatalog']['noteId'])
            self.assertEqual(len(server.catalog_suggestions()), 1)

    def test_legacy_ambiguity_can_be_resolved_and_analyzed_from_same_front(self):
        outcome = {'status': 'ambiguous', 'candidates': [], 'observation': '', 'serialNumber': None}
        inspect = Mock(return_value=outcome)
        review = {
            'metadata': {'country': 'Argentina', 'currency': 'ars', 'denomination': '500', 'series': 'Fauna Argentina'},
            'observation': 'Visible design matches the issuer reference.',
            'securityFeatures': ['Watermark showing a jaguar in transmitted light'],
            'sources': [{'url': 'https://www.bcra.gob.ar/billete-de-500/', 'title': 'Billete de $500'}],
        }
        lookup = Mock(return_value=review)
        images = [base64.b64encode(b'\xff\xd8\xff' + bytes([i]) + b'\xff\xd9').decode() for i in range(3)]
        request = {'image': images[0], 'language': 'es', 'countryHint': 'AR', 'outsideCatalogReview': True}
        front_id = server.identification_fingerprint('es', server.image_hash(images[0]))
        with TemporaryDirectory() as directory, patch.object(server, 'DB', Path(directory) / 'db.sqlite3'):
            server.initialize()
            server.provision('test-user')
            server.provision('other-user')
            server.atomic(lambda db: db.put('identifications', {
                'user_id': 'test-user', 'id': front_id, 'created_at': '2026-01-01', 'result': json.dumps(outcome),
            }))
            result = server.identify('test-user', request, self.notes, inspect, lookup)
            self.assertEqual(result['status'], 'outside_catalog')
            self.assertEqual(inspect.call_count, 3)
            self.assertEqual(server.account('test-user')['credits'], 2)
            outside = result['outsideCatalog']
            self.assertEqual(outside['captureRoles'], ['front', 'back', 'backlight'])
            payload = {
                'noteId': outside['noteId'], 'language': 'es', 'images': images, 'imageRoles': outside['captureRoles'],
                'securityFeatures': ['Client-supplied features are ignored'],
            }
            report_model = Mock(return_value={'summary': 'Visual observations'})
            with self.assertRaises(server.ApiError) as wrong_account:
                server.analyze('other-user', 'outside_review', payload, self.notes, report_model)
            self.assertEqual(wrong_account.exception.code, 'identification_required')
            with self.assertRaises(server.ApiError) as wrong_front:
                server.analyze('test-user', 'outside_review', {**payload, 'images': images[::-1]}, self.notes, report_model)
            self.assertEqual(wrong_front.exception.code, 'identification_required')
            with self.assertRaises(server.ApiError) as wrong_plan:
                server.analyze('test-user', 'outside_review', {**payload, 'imageRoles': ['front', 'back', 'detail']},
                               self.notes, report_model)
            self.assertEqual(wrong_plan.exception.code, 'invalid_capture_plan')
            with self.assertRaises(server.ApiError) as failed_report:
                server.analyze('test-user', 'outside_review', payload, self.notes, Mock(side_effect=ValueError))
            self.assertEqual(failed_report.exception.code, 'analysis_failed')
            self.assertEqual(server.account('test-user')['credits'], 2)
            report = server.analyze('test-user', 'outside_review', payload, self.notes, report_model)
            self.assertEqual(report_model.call_args.args[0]['security_features'], review['securityFeatures'])
            self.assertEqual(report['credits'], 1)
            self.assertNotIn('serialNumber', report['report'])
            self.assertEqual(report['report']['outsideCatalog'], {key: review[key] for key in ('metadata', 'sources')})
            self.assertEqual(report, server.analyze('test-user', 'outside_review', payload, self.notes, report_model))
            report_model.assert_called_once()
            self.assertEqual(server.account('test-user')['history'][0]['report'], report['report'])

    def test_exact_issuer_identity_already_in_catalog_uses_catalog_plan(self):
        metadata = {'country': 'Argentina', 'currency': 'ars', 'denomination': '500', 'series': 'Fauna Argentina'}
        notes = {'ars_500': metadata}
        inspect = Mock(return_value={'status': 'unidentified', 'candidates': [], 'observation': ''})
        lookup = Mock(return_value={'metadata': {**metadata, 'series': '  fauna argentina '}, 'observation': 'Issuer match'})
        request = {
            'image': base64.b64encode(b'\xff\xd8\xffx\xff\xd9').decode(),
            'language': 'es', 'countryHint': 'AR', 'outsideCatalogReview': True,
        }
        with TemporaryDirectory() as directory, patch.object(server, 'DB', Path(directory) / 'db.sqlite3'):
            server.initialize()
            server.provision('test-user')
            result = server.identify('test-user', request, notes, inspect, lookup)
            self.assertEqual(result['status'], 'matched')
            self.assertEqual(result['candidates'][0]['noteId'], 'ars_500')
            self.assertEqual(result['captureRoles'], ['front', 'back'])
            self.assertEqual(server.catalog_suggestions(), [])


class ThreePhotoReviewTest(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.enterContext(patch.object(server, 'DB', Path(directory.name) / 'db.sqlite3'))
        server.initialize()
        server.provision('test-user')
        self.images = [base64.b64encode(b'\xff\xd8\xff' + bytes([i]) + b'\xff\xd9').decode() for i in range(4)]
        self.request = {
            'image': self.images[0], 'backImage': self.images[1], 'backlightImage': self.images[2],
            'language': 'es', 'countryHint': 'AR', 'outsideCatalogReview': True,
        }
        self.note_id = 'ars_20000'
        self.note = {'currency': 'ars', 'security_features': ['Watermark in transmitted light', 'Microprinting']}
        self.notes = {self.note_id: self.note}
        self.match = {'status': 'matched', 'candidates': [{'noteId': self.note_id, 'reason': 'Front design'}],
                      'observation': 'Matched', 'serialNumber': None}
        self.inspect = Mock(return_value=self.match)
        self.model_report = Mock(side_effect=lambda *_: {'summary': 'Visual observations', 'features': []})

    def initial_report(self, note_id, **overrides):
        return server.analyze('test-user', 'three_photo_report', {
            'noteId': note_id, 'language': 'es', 'images': self.images[:3], 'reportStage': 'initial',
            'imageRoles': ['front', 'back', 'backlight'], **overrides,
        }, self.notes, self.model_report)

    def test_serial_falls_back_to_other_photos_and_the_report_requires_all_identified_images(self):
        serial = Mock(return_value='  AD   12345678 ')
        identity = server.identify('test-user', self.request, self.notes, self.inspect, inspect_serial=serial)
        self.assertEqual(identity['captureRoles'], ['front', 'back', 'backlight'])
        self.assertEqual(identity['serialNumber'], 'AD 12345678')
        serial.assert_called_once_with(self.note, list(zip(['front', 'back', 'backlight'], self.images)))
        self.assertEqual(server.identify('test-user', self.request, self.notes, self.inspect, inspect_serial=serial),
                         identity)
        serial.assert_called_once()
        with self.assertRaises(server.ApiError) as different_backlight:
            self.initial_report(self.note_id, images=[*self.images[:2], self.images[3]])
        self.assertEqual(different_backlight.exception.code, 'identification_required')
        report = self.initial_report(self.note_id)
        self.assertEqual(report['report']['serialNumber'], 'AD 12345678')
        self.assertFalse(report['report']['backlightAvailable'])
        self.assertTrue(report['report']['detailAvailable'])
        self.assertEqual(report['credits'], 1)

    def test_readable_serial_from_identification_skips_fallback(self):
        self.inspect.return_value = {**self.match, 'serialNumber': 'AD12345678'}
        serial = Mock()
        result = server.identify('test-user', self.request, self.notes, self.inspect, inspect_serial=serial)
        self.assertEqual(result['serialNumber'], 'AD12345678')
        serial.assert_not_called()

    def test_missing_serial_is_read_in_the_three_photo_report(self):
        serial = Mock()
        identity = server.identify('test-user', {**self.request, 'serialInReport': True},
                                   self.notes, self.inspect, inspect_serial=serial)
        self.assertTrue(identity['serialDeferred'])
        serial.assert_not_called()
        self.model_report.side_effect = None
        self.model_report.return_value = {'summary': 'Visual observations', 'features': [],
                                          'serialNumber': 'AD12345678'}
        result = self.initial_report(self.note_id, serialInReport=True)
        self.assertEqual(result['report']['serialNumber'], 'AD12345678')
        self.model_report.assert_called_once_with(
            self.note, 'es', self.images[:3], ['front', 'back', 'backlight'], read_serial=True,
        )

    def test_three_photos_must_be_distinct_and_include_the_back(self):
        with self.assertRaises(server.ApiError) as duplicate:
            server.identify('test-user', {**self.request, 'backlightImage': self.images[1]}, self.notes, self.inspect)
        self.assertEqual(duplicate.exception.code, 'duplicate_photos')
        incomplete = {key: value for key, value in self.request.items() if key != 'backImage'}
        with self.assertRaises(server.ApiError) as missing:
            server.identify('test-user', incomplete, self.notes, self.inspect)
        self.assertEqual(missing.exception.code, 'invalid_capture_plan')
        self.inspect.assert_not_called()

    def test_unrelated_required_photo_stops_the_review_without_web_or_serial(self):
        self.inspect.return_value = {'status': 'not_banknote', 'candidates': [], 'observation': '',
                                     'serialNumber': None}
        lookup, serial = Mock(), Mock()
        result = server.identify('test-user', self.request, self.notes, self.inspect, lookup, serial)
        self.assertEqual(result['status'], 'not_banknote')
        self.inspect.assert_called_once_with(self.images[0], 'es', self.notes,
                                             back_image=self.images[1], backlight_image=self.images[2])
        lookup.assert_not_called()
        serial.assert_not_called()
        self.assertEqual(server.account('test-user')['credits'], 2)

    def test_detail_can_supply_missing_serial_without_using_another_credit(self):
        server.identify('test-user', self.request, self.notes, self.inspect, inspect_serial=Mock(return_value=None))
        first = self.initial_report(self.note_id)
        detail = Mock(return_value='AD12345678')
        data = {'noteId': self.note_id, 'language': 'es', 'images': self.images, 'reportStage': 'refinement',
                'imageRoles': ['front', 'back', 'backlight', 'detail']}
        latest = server.analyze('test-user', 'three_photo_report', data, self.notes, self.model_report, detail)
        detail.assert_called_once_with(self.note, [('detail', self.images[3])])
        self.assertEqual(latest['report']['serialNumber'], 'AD12345678')
        self.assertFalse(latest['report']['detailAvailable'])
        self.assertEqual(latest['credits'], first['credits'])
        self.assertEqual(server.analyze('test-user', 'three_photo_report', data, self.notes,
                                        self.model_report, detail), latest)
        detail.assert_called_once()

    def test_official_reference_uses_the_same_report_and_records_a_single_sighting(self):
        self.inspect.return_value = {'status': 'unidentified', 'candidates': [], 'observation': ''}
        review = {
            'metadata': {'country': 'Argentina', 'currency': 'ars', 'denomination': '500', 'series': 'Fauna Argentina'},
            'observation': 'Design matches.',
            'securityFeatures': ['Watermark showing a jaguar in transmitted light'],
            'sources': [{'url': 'https://www.bcra.gob.ar/billete-de-500/', 'title': 'Billete de $500'}],
        }
        lookup = Mock(return_value=review)
        serial = Mock(return_value='AD12345678')
        identity = server.identify('test-user', self.request, self.notes, self.inspect, lookup, serial)
        self.assertEqual(lookup.call_args.kwargs['back_image'], self.images[1])
        self.assertEqual(lookup.call_args.kwargs['backlight_image'], self.images[2])
        outside = identity['outsideCatalog']
        self.assertEqual(outside['captureRoles'], ['front', 'back', 'backlight'])
        report = self.initial_report(outside['noteId'])
        self.assertEqual(report['report']['serialNumber'], 'AD12345678')
        self.assertFalse(report['report']['backlightAvailable'])
        args = self.model_report.call_args.args
        self.assertEqual(args[0]['security_features'], review['securityFeatures'])
        self.assertEqual(args[2:], (self.images[:3], ['front', 'back', 'backlight']))
        self.assertEqual(server.identify('test-user', self.request, self.notes, self.inspect, lookup, serial), identity)
        lookup.assert_called_once()
        suggestions = server.catalog_suggestions()
        self.assertEqual(len(suggestions), 1)
        self.assertEqual(suggestions[0]['sightings'], 1)
