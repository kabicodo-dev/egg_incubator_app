"""Loopback-only website preview with an explicit public-file allowlist."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import mimetypes
import re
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
    print('Local main account landing: http://127.0.0.1:8767', flush=True)
    print('Local simulator preview: http://127.0.0.1:8767/preview.html', flush=True)
    print('Public allowlist only; null real config, no hosted connections.', flush=True)
    ThreadingHTTPServer(('127.0.0.1', 8767), Preview).serve_forever()
