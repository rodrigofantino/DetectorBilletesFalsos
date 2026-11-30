import os
import unittest
from unittest.mock import Mock, patch

import outside_catalog


class OutsideCatalogTest(unittest.TestCase):
    def setUp(self):
        environment = patch.dict(os.environ, {'OPENAI_API_KEY': 'test'})
        environment.start()
        self.addCleanup(environment.stop)
        self.issuer = 'https://www.bcra.gob.ar/reference'
        self.photo = 'test-photo-content'
        self.structured = Mock(return_value={
            'matched': True, 'reference': 0, 'country': 'Argentina',
            'denomination': '200', 'series': 'Fauna Argentina', 'securityFeatures': [
                {'description': 'Watermark shows a whale in transmitted light.', 'reference': 0},
                {'description': 'The security thread changes color when tilted.', 'reference': 0},
            ],
        })
        self.web = Mock(return_value={
            'status': 'completed',
            'output': [
                {'type': 'web_search_call', 'status': 'completed'},
                {'type': 'message', 'content': [{
                    'type': 'output_text',
                    'text': ('ISSUE: Argentina: 200 ARS, Fauna Argentina series, southern right whale.\n'
                             'Watermark shows a whale in transmitted light.\n'
                             f'{self.issuer}\n'
                             'ISSUE: Argentina: 500 ARS, Fauna Argentina series, jaguar.\n'
                             'The security thread changes color when tilted.'),
                    'annotations': [
                        {'type': 'url_citation', 'url': self.issuer, 'title': 'BCRA issuer reference'},
                        {'type': 'url_citation', 'url': 'https://www.bcra.gob.ar.example/reference'},
                    ],
                }]},
            ],
        })

    def review(self, hint='ars'):
        return outside_catalog.review(
            self.photo, 'es', structured_response=self.structured, request_json=self.web,
            official_urls=[
                ('ARS', self.issuer), ('ARS', 'https://www.numista.com/mirror'),
                ('USD', 'https://www.bep.gov/reference'),
            ],
            currency_hint=hint,
        )

    def test_search_sends_only_public_routing_data(self):
        result = self.review()
        payload = self.web.call_args.kwargs['payload']
        self.assertNotIn(self.photo, str(payload))
        self.assertNotIn('numista', str(payload))
        self.assertEqual(payload['tools'][0]['filters']['allowed_domains'], ['bcra.gob.ar'])
        self.assertEqual(result['metadata'], {
            'currency': 'ars', 'country': 'Argentina', 'denomination': '200', 'series': 'Fauna Argentina',
        })
        self.assertEqual(result['sources'], [{'url': self.issuer, 'title': 'BCRA issuer reference'}])
        self.assertEqual(result['securityFeatures'], ['Watermark shows a whale in transmitted light.'])

    def test_search_can_use_an_official_issuer_absent_from_the_catalog(self):
        self.review('thb')
        payload = self.web.call_args.kwargs['payload']
        self.assertIn('THB', payload['input'])
        self.assertEqual(payload['tools'][0]['filters']['allowed_domains'], ['bot.or.th'])

    def test_search_is_targeted_by_denomination_with_one_tool_call(self):
        self.structured.side_effect = [{'currency': 'ARS', 'denomination': 200}, self.structured.return_value]
        self.assertIsNotNone(self.review(None))
        payload = self.web.call_args.kwargs['payload']
        self.assertIn('200 ARS', payload['input'])
        self.assertEqual(payload['max_tool_calls'], 2)

    def test_rejects_untrusted_hint_without_web_call(self):
        self.assertIsNone(self.review('ARS AS123456'))
        self.web.assert_not_called()

    def test_citation_requires_a_completed_tool_call(self):
        self.web.return_value['output'].pop(0)
        self.assertIsNone(self.review())
        self.structured.assert_not_called()

    def test_drops_guessed_photo_metadata(self):
        self.structured.return_value['series'] = 'AS123456'
        self.assertIsNone(self.review())

    def test_drops_non_issuer_citations(self):
        self.web.return_value['output'][1]['content'][0]['annotations'].pop(0)
        self.assertIsNone(self.review())
        self.structured.assert_not_called()
