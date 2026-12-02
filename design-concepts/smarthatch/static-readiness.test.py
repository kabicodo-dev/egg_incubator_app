"""Local-only readiness checks; no staging, publishing or network."""
import importlib.util
from pathlib import Path
import re
import unittest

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


if __name__ == '__main__':
    unittest.main()
