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

    def review(self, hint='ars', **photos):
        return outside_catalog.review(
            self.photo, 'es', structured_response=self.structured, request_json=self.web,
            official_urls=[
                ('ARS', self.issuer), ('ARS', 'https://www.numista.com/mirror'),
                ('USD', 'https://www.bep.gov/reference'),
            ],
            currency_hint=hint,
            **photos,
        )

    def test_all_three_photos_reach_vision_but_not_web_search(self):
        self.structured.side_effect = [{'currency': 'ARS', 'denomination': 200}, self.structured.return_value]
        photos = [self.photo, 'back-photo-content', 'backlit-photo-content']
        result = self.review(None, back_image=photos[1], backlight_image=photos[2])
        self.assertIsNotNone(result)
        for call in self.structured.call_args_list:
            self.assertEqual([part['image_url'].split(',', 1)[1] for part in call.args[0]
                              if part['type'] == 'input_image'], photos)
        for photo in photos:
            self.assertNotIn(photo, str(self.web.call_args.kwargs['payload']))

    def test_corroborated_identification_hint_skips_dedicated_photo_read(self):
        result = self.review(None, identification_hint={'currency': 'ARS', 'denomination': 200,
                                                         'issueYear': 2016})
        self.assertIsNotNone(result)
        self.structured.assert_called_once()
        payload = self.web.call_args.kwargs['payload']
        self.assertIn('200', str(payload))
        self.assertIn('2016', str(payload))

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
        self.structured.side_effect = [{'currency': 'ARS', 'denomination': 200, 'issueYear': 2016}, self.structured.return_value]
        self.assertIsNotNone(self.review(None))
        payload = self.web.call_args.kwargs['payload']
        self.assertIn('200 ARS', payload['input'])
        self.assertIn('printed issue year 2016', payload['input'])
        self.assertEqual(payload['max_tool_calls'], 4)

    def test_markdown_issue_heading_can_use_an_inline_issuer_citation(self):
        part = self.web.return_value['output'][1]['content'][0]
        label = 'Official reference'
        part['text'] = part['text'].replace('ISSUE:', '### **ISSUE:**').replace(self.issuer, label)
        index = part['text'].index(label)
        part['annotations'][0].update(start_index=index, end_index=index + len(label))
        result = self.review()
        self.assertEqual(result['metadata']['series'], 'Fauna Argentina')
        self.assertEqual(result['sources'][0]['url'], self.issuer)
        self.assertEqual(result['securityFeatures'], ['Watermark shows a whale in transmitted light.'])

    def test_incomplete_search_can_be_retried(self):
        self.web.return_value['status'] = 'incomplete'
        with self.assertRaises(outside_catalog.SearchUnavailable):
            self.review()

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
