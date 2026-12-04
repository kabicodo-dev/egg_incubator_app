"""Stage only approved public website files; never deploy the repository root."""
from pathlib import Path
import hashlib
import json
import re
import shutil
import runpy

REPO = Path(__file__).resolve().parents[2]
SOURCE = Path(__file__).resolve().parent
TEMP = Path(r'C:\Users\ACER\AppData\Local\Temp\opencode')
import os
STAGE = TEMP / os.environ.get('SMARTHATCH_STAGE_NAME', 'smarthatch-vercel-release-20261107')
PREVIOUS = TEMP / 'smarthatch-vercel-0.5'
MAIN_FILES = ['index.html', 'main-account-page.js', 'public-config.js',
              'real-workspace.js', 'workspace-contract.js',
              'account-page.css', 'fonts.css', 'real-account-auth.js',
              'repo-ui.css', 'offline.css', 'admin-demo.css']
TEST_FILES = ['preview.html', 'elapsed-time.js', 'admin-config.js',
              'account-boundary.js', 'app.js', 'account.js', 'admin-demo.js']


def stage():
    # Local integrity check only; never acquire dependencies during staging.
    runpy.run_path(str(SOURCE / 'vendor-sdk.py'))['verify']()
    STAGE.mkdir(exist_ok=False)
    # Explicit legacy/testing opt-in; normal releases contain no local accounts.
    files = MAIN_FILES + (TEST_FILES if os.environ.get('SMARTHATCH_INCLUDE_TEST_PREVIEW') == '1' else [])
    for name in files:
        text = (SOURCE / name).read_text(encoding='utf-8')
        (STAGE / name).write_text(text.replace('../../assets/', 'assets/'), encoding='utf-8')
    # fonts.css declares the local Poppins faces; only drop the remote @import.
    # Copy exact vendor bytes; never decode/rewrite the integrity-pinned bundle.
    for name in ['manifest.json', 'supabase-2.120.0.js',
                 'licenses/iceberg-js.txt', 'licenses/tslib.txt',
                 'licenses/supabase-auth-js.txt', 'licenses/supabase-functions-js.txt',
                 'licenses/supabase-phoenix.txt', 'licenses/supabase-postgrest-js.txt',
                 'licenses/supabase-realtime-js.txt', 'licenses/supabase-storage-js.txt',
                 'licenses/supabase-supabase-js.txt']:
        target = STAGE / 'vendor' / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(SOURCE / 'vendor' / name, target)
    css = re.sub(r'^@import[^\r\n]*\r?\n', '', (SOURCE / 'style.css').read_text(encoding='utf-8'))
    (STAGE / 'style.css').write_text(css, encoding='utf-8')
    for name in ['favicon.ico', 'favicon-16x16.png', 'favicon-32x32.png', 'apple-touch-icon.png', 'og-image.png']:
        shutil.copy2(SOURCE / name, STAGE / name)
    for name in ['logo.png', 'physicalincubator1.png', 'physicalincubator2.png', 'species/chicken.png', 'species/duck.png', 'species/quail.png']:
        target = STAGE / 'assets' / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(REPO / 'assets' / name, target)
    (STAGE / 'fonts').mkdir()
    for weight in ['Regular', 'Medium', 'SemiBold', 'Bold']:
        name = f'Poppins-{weight}.ttf'
        shutil.copy2(REPO / 'docs/video/fonts' / name, STAGE / 'fonts' / name)
    (STAGE / 'media').mkdir()
    for name in ['smarthatch-overview.mp4', 'smarthatch-overview-poster.jpg', 'smarthatch-actual-web.mp4', 'smarthatch-actual-poster.jpg']:
        shutil.copy2(SOURCE / 'media' / name, STAGE / 'media' / name)
    # Historical testing bundles only; normal account releases publish no old APK.
    if os.environ.get('SMARTHATCH_INCLUDE_TEST_PREVIEW') == '1':
        (STAGE / 'downloads').mkdir()
        for name in ['SmartHatch-Virtual-0.4.apk', 'SmartHatch-Virtual-0.5.apk']:
            shutil.copy2(PREVIOUS / 'downloads' / name, STAGE / 'downloads' / name)
    shutil.copy2(PREVIOUS / 'vercel.json', STAGE / 'vercel.json')
    (STAGE / '.vercel').mkdir()
    shutil.copy2(PREVIOUS / '.vercel/project.json', STAGE / '.vercel/project.json')
    manifest = {p.relative_to(STAGE).as_posix(): {'bytes': p.stat().st_size, 'sha256': hashlib.sha256(p.read_bytes()).hexdigest()}
                for p in sorted(STAGE.rglob('*')) if p.is_file() and '.vercel' not in p.parts}
    # Verification evidence is deliberately outside the upload directory.
    (TEMP / 'smarthatch-web-day11-stage-manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    print('Staged', len(manifest), 'explicitly selected files at', STAGE)
    print('No repository files, credentials, test accounts or private documents uploaded.')


if __name__ == '__main__':
    stage()
