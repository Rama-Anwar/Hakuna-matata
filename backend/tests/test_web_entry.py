"""Regression checks for the first-login web entry and legacy PWA cache."""
import hashlib
import unittest
from pathlib import Path
from fastapi.testclient import TestClient
from backend.server import app

class WebEntryTests(unittest.TestCase):
    def test_entry_bypasses_legacy_cache(self):
        client = TestClient(app)
        expected = hashlib.sha256((Path(__file__).resolve().parents[2] / 'dist' / 'main.dart.js').read_bytes()).hexdigest()[:16]
        self.assertEqual(client.get('/api/build').text, expected)
        for entry in ('/', '/masar-start', '/index.html'):
            html = client.get(entry)
            self.assertEqual(html.status_code, 200)
            self.assertIn('no-store', html.headers['cache-control'])
            self.assertIn(f'/flutter_bootstrap.js?masar_build={expected}', html.text)
            self.assertIn('r.unregister()', html.text)
        bootstrap = client.get(f'/flutter_bootstrap.js?masar_build={expected}')
        self.assertIn(f'/main.dart.js?masar_build={expected}', bootstrap.text)
        self.assertNotIn('_flut' + 'ter.loader.load({', bootstrap.text)
        self.assertIn('_flutter.loader.load();', bootstrap.text)
        script = client.get(f'/main.dart.js?masar_build={expected}')
        self.assertEqual(script.status_code, 200)
        self.assertEqual(hashlib.sha256(script.content).hexdigest()[:16], expected)
        self.assertIn('Welcome to Masar', script.text)
        self.assertIn('New to Masar? Create account', script.text)
        self.assertIn('no-store', script.headers['cache-control'])

    def test_legacy_worker_retires(self):
        response = TestClient(app).get('/flutter_service_worker.js?v=old')
        self.assertEqual(response.status_code, 200)
        self.assertIn('self.registration.unregister()', response.text)
        self.assertIn('flutter-app-cache', response.text)
        self.assertIn('no-store', response.headers['cache-control'])

if __name__ == '__main__':
    unittest.main()
