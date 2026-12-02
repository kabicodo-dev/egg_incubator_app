"""Local-only readiness checks; no staging, publishing or network."""
import importlib.util
from pathlib import Path
import re
import unittest
import json
import base64
import threading
import urllib.request
import urllib.error

SOURCE = Path(__file__).resolve().parent


class StaticReadiness(unittest.TestCase):
    def test_preview_font_routes_resolve_source_files(self):
        spec = importlib.util.spec_from_file_location(
            'preview', SOURCE / 'serve-admin-preview.py')
        preview = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(preview)
        fonts = re.findall(r"url\('([^']+)'\)", (SOURCE / 'fonts.css').read_text())
        self.assertEqual(len(fonts), 4)
        for font in fonts:
            with self.subTest(font=font):
                path = preview.PUBLIC['/' + font]
                self.assertTrue(path.is_file(), str(path))
                self.assertEqual(path.read_bytes()[:4], b'\x00\x01\x00\x00')
        self.assertNotIn('/account-boundary.test.cjs', preview.PUBLIC)
        self.assertEqual(preview.PUBLIC['/account-boundary.js'],
                         SOURCE / 'account-boundary.js')

    def test_staging_keeps_explicit_font_and_boundary_paths(self):
        stage = (SOURCE / 'stage-day11.py').read_text()
        self.assertIn("REPO / 'docs/video/fonts' / name", stage)
        self.assertIn("STAGE / 'fonts' / name", stage)
        self.assertIn("'account-boundary.js'", stage)
        # Historical staging still requires external release artifacts:
        # these tests intentionally do not run stage() or copy any APK.
        self.assertIn("PREVIOUS / 'downloads'", stage)

    def test_vendored_files_are_explicitly_allowlisted(self):
        spec = importlib.util.spec_from_file_location(
            'preview_vendor', SOURCE / 'serve-admin-preview.py')
        preview = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(preview)
        manifest = json.loads((SOURCE / 'vendor/manifest.json').read_text())
        stage = (SOURCE / 'stage-day11.py').read_text()
        for name in [*manifest['files'], 'manifest.json']:
            self.assertEqual(preview.PUBLIC['/vendor/' + name],
                             SOURCE / 'vendor' / name)
            self.assertIn(repr(name), stage)
        self.assertNotIn('/real-account-config.js', preview.PUBLIC)

    def test_public_config_is_explicit_and_rejects_privileged_keys(self):
        spec = importlib.util.spec_from_file_location(
            'config_generator', SOURCE / 'generate-public-config.py')
        generator = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(generator)
        project = 'abcdefghijklmnopqrst'
        url = f'https://{project}.supabase.co'
        text = generator.generate(url, 'sb_publishable_mock-only', project)
        self.assertIn('REAL_ACCOUNT_CONFIG', text)
        for key in ('sb_secret_mock-only', '', 'sb_publishable_'):
            with self.assertRaises(ValueError):
                generator.generate(url, key, project)
        for role in ('anon', 'service_role'):
            payload = base64.urlsafe_b64encode(json.dumps(
                {'role': role}).encode()).decode().rstrip('=')
            key = 'header.' + payload + '.mock'
            if role == 'anon':
                self.assertIn(key, generator.generate(url, key, project))
            else:
                with self.assertRaises(ValueError):
                    generator.generate(url, key, project)
        with self.assertRaises(ValueError):
            generator.generate('https://wrong.supabase.co',
                               'sb_publishable_mock-only', project)

    def test_loopback_main_preview_and_exact_vendor_bytes(self):
        spec = importlib.util.spec_from_file_location(
            'preview_http', SOURCE / 'serve-admin-preview.py')
        preview = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(preview)

        class QuietPreview(preview.Preview):
            def log_message(self, *_args):
                pass

        server = preview.ThreadingHTTPServer(('127.0.0.1', 0), QuietPreview)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        base = f'http://127.0.0.1:{server.server_port}'
        try:
            for route in ('/', '/preview.html', '/public-config.js',
                          '/main-account-page.js', '/account-page.css',
                          '/fonts/Poppins-Regular.ttf'):
                with urllib.request.urlopen(base + route, timeout=5) as response:
                    self.assertEqual(response.status, 200)
                    self.assertEqual(response.headers['X-Content-Type-Options'],
                                     'nosniff')
            with urllib.request.urlopen(
                    base + '/vendor/supabase-2.120.0.js', timeout=5) as response:
                self.assertEqual(response.read(), (
                    SOURCE / 'vendor/supabase-2.120.0.js').read_bytes())
            with urllib.request.urlopen(
                    base + '/public-config.js', timeout=5) as response:
                self.assertIn(b'REAL_ACCOUNT_CONFIG=null', response.read())
            for route in ('/.env', '/generate-public-config.py',
                          '/main-account-page.test.cjs'):
                with self.assertRaises(urllib.error.HTTPError) as error:
                    urllib.request.urlopen(base + route, timeout=5)
                self.assertEqual(error.exception.code, 404)
                error.exception.close()
        finally:
            server.shutdown()
            server.server_close()
            thread.join(timeout=5)


if __name__ == '__main__':
    unittest.main()
