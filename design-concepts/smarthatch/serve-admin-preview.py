"""Loopback-only website preview with an explicit public-file allowlist."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json
import mimetypes
import os
import re
import tempfile
from urllib.parse import urlsplit

SOURCE = Path(__file__).resolve().parent
REPO = SOURCE.parents[1]
PUBLIC = {f'/{name}': SOURCE / name for name in (
    'index.html', 'preview.html', 'main-account-page.js', 'real-workspace.js', 'workspace-contract.js', 'public-config.js', 'account-page.css',
    'elapsed-time.js', 'admin-config.js', 'account-boundary.js', 'real-account-auth.js', 'app.js', 'account.js', 'fonts.css', 'style.css', 'repo-ui.css',
    'offline.css', 'admin-demo.js', 'admin-demo.css', 'favicon.ico', 'favicon-16x16.png',
    'favicon-32x32.png', 'apple-touch-icon.png', 'og-image.png',
)}
PUBLIC['/'] = SOURCE / 'index.html'
for name in ('manifest.json', 'supabase-2.120.0.js',
             'licenses/iceberg-js.txt', 'licenses/tslib.txt',
             'licenses/supabase-auth-js.txt', 'licenses/supabase-functions-js.txt',
             'licenses/supabase-phoenix.txt', 'licenses/supabase-postgrest-js.txt',
             'licenses/supabase-realtime-js.txt', 'licenses/supabase-storage-js.txt',
             'licenses/supabase-supabase-js.txt'):
    PUBLIC[f'/vendor/{name}'] = SOURCE / 'vendor' / name
for name in ('logo.png', 'physicalincubator1.png', 'physicalincubator2.png',
             'species/chicken.png', 'species/duck.png', 'species/quail.png'):
    PUBLIC[f'/assets/{name}'] = REPO / 'assets' / name
for weight in ('Regular', 'Medium', 'SemiBold', 'Bold'):
    name = f'Poppins-{weight}.ttf'
    PUBLIC[f'/fonts/{name}'] = REPO / 'docs/video/fonts' / name
for name in ('smarthatch-overview.mp4', 'smarthatch-overview-poster.jpg',
             'smarthatch-actual-web.mp4', 'smarthatch-actual-poster.jpg'):
    PUBLIC[f'/media/{name}'] = SOURCE / 'media' / name

# Local-only opt-in overlay for the real-account configuration path. The
# tracked public-config.js stays the served default; nothing else changes.
# SMARTHATCH_PUBLIC_CONFIG may point at exactly one generated config file that
# resolves inside an allowed overlay root and outside the repository, so a
# key/URL never has to be written into a tracked file. Unset keeps today's
# behaviour byte-for-byte.
CONFIG_OVERLAY_ENV = 'SMARTHATCH_PUBLIC_CONFIG'
CONFIG_OVERLAY_ROOTS = (Path(tempfile.gettempdir()).resolve(),)
CONFIG_MARKER = b'const REAL_ACCOUNT_CONFIG='
# The preview may only ever contact this one Supabase origin. The project ref is
# a public identifier already pinned in main-account-page.js; pinning it here
# means an activated preview can never be pointed at a third-party origin.
EXPECTED_PROJECT_REF = 'suopuhgtwyqkpupzvdng'
CSP_CLOSED = "connect-src 'none'"


def config_origin(config_path):
    """Validate the overlay's origin and fail closed on anything unexpected."""
    try:
        payload = config_path.read_text(encoding='utf-8').split(
            'Object.freeze(', 1)[1].rsplit(')', 1)[0]
        settings = json.loads(payload)
    except (ValueError, IndexError, OSError):
        raise SystemExit(CONFIG_OVERLAY_ENV
                         + ' is not a parseable public config: '
                         + str(config_path))
    url, ref = settings.get('url'), settings.get('expectedProjectRef')
    if ref != EXPECTED_PROJECT_REF:
        raise SystemExit(CONFIG_OVERLAY_ENV + ' must carry expected project ref '
                         + EXPECTED_PROJECT_REF + '.')
    if url != 'https://' + EXPECTED_PROJECT_REF + '.supabase.co':
        raise SystemExit(CONFIG_OVERLAY_ENV + ' must use the pinned origin '
                         + 'https://' + EXPECTED_PROJECT_REF + '.supabase.co.')
    return url


def config_overlay():
    """Resolve the external config file; None keeps the tracked null default."""
    raw = os.environ.get(CONFIG_OVERLAY_ENV, '').strip()
    if not raw:
        return None
    try:
        resolved = Path(raw).expanduser().resolve()
    except (OSError, RuntimeError):
        raise SystemExit(CONFIG_OVERLAY_ENV + ' must be a readable file path.')
    if not any(resolved == root or root in resolved.parents
               for root in CONFIG_OVERLAY_ROOTS):
        raise SystemExit(
            CONFIG_OVERLAY_ENV + ' must resolve inside an allowed overlay root: '
            + ', '.join(str(root) for root in CONFIG_OVERLAY_ROOTS))
    if resolved == REPO or REPO in resolved.parents:
        raise SystemExit(CONFIG_OVERLAY_ENV + ' must not be inside the repository.')
    if not resolved.is_file():
        raise SystemExit(CONFIG_OVERLAY_ENV + ' is not a file: ' + str(resolved))
    if CONFIG_MARKER not in resolved.read_bytes():
        raise SystemExit(CONFIG_OVERLAY_ENV
                         + ' is not a generated public config: ' + str(resolved))
    return resolved


EXTERNAL_CONFIG = config_overlay()
# None keeps today's strict `connect-src 'none'`; an activated overlay may only
# widen it to the single pinned project origin, never to anything else.
ACTIVATED_CSP_ORIGIN = None
if EXTERNAL_CONFIG is not None:
    PUBLIC['/public-config.js'] = EXTERNAL_CONFIG
    ACTIVATED_CSP_ORIGIN = config_origin(EXTERNAL_CONFIG)


class Preview(BaseHTTPRequestHandler):
    def do_GET(self):
        path = PUBLIC.get(urlsplit(self.path).path)
        if path is None or not path.is_file():
            self.send_error(404)
            return
        data = path.read_bytes()
        if path.suffix in ('.html', '.js', '.css') and not path.is_relative_to(SOURCE / 'vendor'):
            text = data.decode('utf-8').replace('../../assets/', 'assets/')
            if path.name == 'style.css':
                text = re.sub(r'^@import[^\r\n]*\r?\n', '', text)
                faces = []
                for weight, number in (('Regular', '400'), ('Medium', '500'),
                                       ('SemiBold', '600'), ('Bold', '700 800')):
                    faces.append('@font-face{font-family:Poppins;font-weight:'
                                 + number + ';font-style:normal;font-display:swap;'
                                 + f"src:url('fonts/Poppins-{weight}.ttf')"
                                 + " format('truetype')}")
                text = '\n'.join(faces) + '\n' + text
            if path.suffix == '.html' and ACTIVATED_CSP_ORIGIN is not None:
                # Tracked pages keep `connect-src 'none'`; only the bytes served
                # by an activated preview allow the pinned project origin.
                text = text.replace(CSP_CLOSED,
                                    'connect-src ' + ACTIVATED_CSP_ORIGIN)
            data = text.encode('utf-8')
        self.send_response(200)
        self.send_header('Content-Type', mimetypes.guess_type(path.name)[0]
                         or 'application/octet-stream')
        self.send_header('Content-Length', str(len(data)))
        self.send_header('Cache-Control', 'no-store')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.end_headers()
        try:
            self.wfile.write(data)
        except (BrokenPipeError, ConnectionResetError):
            pass


if __name__ == '__main__':
    try:
        port = int(os.environ.get('SMARTHATCH_PREVIEW_PORT') or 8767)
    except ValueError:
        raise SystemExit('SMARTHATCH_PREVIEW_PORT must be an integer.')
    server = ThreadingHTTPServer(('127.0.0.1', port), Preview)
    bound = server.server_address[1]
    print('Local main account landing: http://127.0.0.1:' + str(bound), flush=True)
    print('Local simulator preview: http://127.0.0.1:' + str(bound) + '/preview.html', flush=True)
    if EXTERNAL_CONFIG is None:
        print('Public allowlist only; null real config, no hosted connections.', flush=True)
        print("Served CSP keeps connect-src 'none'.", flush=True)
    else:
        print('Public allowlist only; external config overlay active: '
              + str(EXTERNAL_CONFIG), flush=True)
        print('Loopback only; allowlist unchanged; no hosted request is made.',
              flush=True)
        print('Served CSP allows only ' + ACTIVATED_CSP_ORIGIN + '.', flush=True)
    server.serve_forever()
