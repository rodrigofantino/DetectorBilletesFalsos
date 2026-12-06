import base64
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import Mock, patch

import server


class GenericReviewTest(unittest.TestCase):
    def setUp(self):
        directory = self.enterContext(TemporaryDirectory())
        self.enterContext(patch.object(server, 'DB', Path(directory) / 'db.sqlite3'))
        server.initialize()
        server.provision('first')
        server.provision('second')
        self.notes = {'ars_20000': {'currency': 'ars'}}
        self.images = [
            base64.b64encode(b'\xff\xd8\xff' + bytes([n]) + b'\xff\xd9').decode()
            for n in range(3)
        ]
        self.request = dict(zip(('image', 'backImage', 'backlightImage'), self.images))
        self.request.update(language='es', outsideCatalogReview=True, genericReview=True)
        self.identification = Mock(return_value={
            'status': 'unidentified', 'observation': '', 'candidates': [], 'serialNumber': None,
        })
        self.lookup = Mock(return_value=None)
        self.metadata = {
            'verification': 'unverified', 'issuer': 'Banco Central', 'country': 'Argentina',
            'currency': 'ARS', 'denomination': '500', 'series': None, 'issueYear': None,
            'printedEvidence': {'issuer': 'Banco Central', 'country': None, 'currency': None,
                                'denomination': '500', 'issueYear': None},
        }
        self.feature = {'name': 'Posible hilo', 'observation': 'Franja oscura', 'photo': 'backlight'}
        self.report = Mock(return_value={
            'plausibleBanknote': True, 'metadata': self.metadata,
            'observation': 'Se distingue una franja a contraluz.', 'features': [self.feature],
            'condition': {'level': 'good', 'observation': 'Pliegues leves.'},
        })

    def identify(self, **changes):
        return server.identify('first', {**self.request, **changes}, self.notes,
                               self.identification, self.lookup)

    def analyze(self, user, note_id):
        return server.analyze(user, 'generic-report-001', {
            'noteId': note_id, 'language': 'es', 'images': self.images,
            'reportStage': 'initial', 'imageRoles': ['front', 'back', 'backlight'],
        }, self.notes, inspect_generic=self.report)

    def test_generic_report_uses_one_model_call_one_credit_and_one_candidate(self):
        identity = self.identify()
        note_id = identity['genericReview']['noteId']
        with self.assertRaises(server.ApiError):
            self.analyze('second', note_id)
        self.report.assert_not_called()
        self.assertEqual(server.account('second')['credits'], 2)

        result = self.analyze('first', note_id)
        self.assertEqual(result['report']['genericReview']['features'], [self.feature])
        self.assertEqual(result['report']['genericReview']['condition'],
                         {'level': 'good', 'observation': 'Pliegues leves.'})
        self.assertEqual(server.account('first')['history'][0]['report']['genericReview']['condition'],
                         result['report']['genericReview']['condition'])
        self.assertEqual(result['credits'], 1)
        self.assertEqual(self.analyze('first', note_id), result)
        self.report.assert_called_once()
        rows = server.catalog_suggestions()
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]['sightings'], 1)
        self.assertEqual(rows[0]['metadata']['verification'], 'unverified')
        self.assertEqual(rows[0]['sources'], [])
        for photo in self.images:
            self.assertNotIn(photo, str(rows))

    def test_legacy_cached_miss_can_open_generic_review_but_object_cannot(self):
        self.assertNotIn('genericReview', self.identify(genericReview=False))
        self.assertIn('genericReview', self.identify())
        server.provision('object')
        self.identification.return_value = {
            'status': 'not_banknote', 'observation': '', 'candidates': [], 'serialNumber': None,
        }
        result = server.identify('object', self.request, self.notes, self.identification, self.lookup)
        self.assertEqual(result['status'], 'not_banknote')
        self.assertNotIn('genericReview', result)
        self.assertEqual(server.account('object')['credits'], 2)

    def test_identified_without_official_features_still_returns_report(self):
        self.lookup.return_value = {
            'metadata': {'country': 'Argentina', 'currency': 'ars', 'denomination': '10', 'series': 'Serie'},
            'sources': [{'title': 'Emisor', 'url': 'https://www.bcra.gob.ar/billete-de-10/'}],
            'securityFeatures': [],
        }
        self.report.return_value = {**self.report.return_value, 'features': []}
        identity = self.identify()
        self.assertEqual(identity['status'], 'outside_catalog')
        result = self.analyze('first', identity['genericReview']['noteId'])
        self.assertEqual(result['report']['genericReview']['features'], [])
        self.assertEqual(result['credits'], 1)
        self.assertEqual(len(server.catalog_suggestions()), 1)

    def test_ambiguous_note_gets_report_even_when_issuer_search_fails(self):
        self.identification.return_value = {
            'status': 'ambiguous',
            'candidates': [{'noteId': 'ars_20000', 'reason': 'Possible design'}],
            'observation': 'Serie sin confirmar',
        }
        self.lookup.side_effect = server.outside_catalog.SearchUnavailable()
        identity = self.identify()
        self.assertEqual(identity['status'], 'ambiguous')
        self.assertIn('genericReview', identity)
        self.assertEqual(self.identify(), identity)
        self.lookup.assert_called_once()
        self.assertEqual(self.analyze('first', identity['genericReview']['noteId'])['credits'], 1)
