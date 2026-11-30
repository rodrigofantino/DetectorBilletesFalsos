from http.client import HTTPConnection
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread
import unittest
from unittest.mock import patch

import server


class CatalogInboxTest(unittest.TestCase):
    def test_operator_access_is_separate_from_app_accounts(self):
        with TemporaryDirectory() as directory, patch.object(server, 'DB', Path(directory) / 'test.sqlite3'), patch.dict(
            'os.environ', {'CATALOG_INBOX_TOKEN': 'operator-test', 'BANKNOTE_STORAGE': 'sqlite'}
        ):
            server.initialize()
            app_token = server.provision('tester')
            server.atomic(lambda db: server.record_catalog_suggestion(db, {
                'metadata': {'currency': 'ars', 'denomination': '500', 'series': 'Example'},
                'sources': [{'url': 'https://example.com', 'title': 'Reference'}],
            }, '2026-01-01T00:00:00+00:00'))
            with server.ThreadingHTTPServer(('127.0.0.1', 0), server.Handler) as httpd:
                thread = Thread(target=httpd.serve_forever, daemon=True)
                thread.start()
                try:
                    self.check_inbox(httpd.server_port, app_token)
                finally:
                    httpd.shutdown()
                    thread.join()

    def check_inbox(self, port, app_token):
        def get(path, token=None):
            connection = HTTPConnection('127.0.0.1', port, timeout=5)
            headers = {'Authorization': 'Bearer ' + token} if token else {}
            try:
                connection.request('GET', path, headers=headers)
                response = connection.getresponse()
                return response.status, dict(response.getheaders()), response.read()
            finally:
                connection.close()

        status, headers, page = get('/catalog-inbox')
        self.assertEqual(status, 200)
        self.assertIn('Content-Security-Policy', headers)
        self.assertIn(b'Sugerencias para el', page)
        self.assertEqual(get('/catalog-inbox/suggestions')[0], 401)
        self.assertEqual(get('/catalog-inbox/suggestions', app_token)[0], 401)
        status, _, data = get('/catalog-inbox/suggestions', 'operator-test')
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(data)['suggestions'][0]['metadata']['currency'], 'ars')
