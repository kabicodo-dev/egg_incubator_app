"""Verify pinned SDK files locally; --acquire downloads only approved npm artifacts."""
import argparse
import base64
import hashlib
import io
import json
from pathlib import Path
import tarfile
import urllib.request

ROOT = Path(__file__).resolve().parent / 'vendor'
VERSION = '2.120.0'
INTEGRITY = 'sha512-OYTEJXaNElU3rx1lyIIsaA2kiGGN0yKDCWRhoYfL528hHyHAjiHaQw8Hulte+xRTaUkYLOCs2USyaGiL9xgRlA=='
PACKAGES = [('@supabase/' + name, VERSION) for name in (
    'supabase-js', 'auth-js', 'functions-js', 'postgrest-js',
    'realtime-js', 'storage-js')] + [
    ('tslib', '2.8.1'), ('@supabase/phoenix', '0.4.5'), ('iceberg-js', '0.8.1')]


def acquire():
    if ROOT.exists():
        raise SystemExit('Refusing to overwrite an existing vendor directory.')
    files = {}
    artifacts = []
    for name, version in PACKAGES:
        url = f'https://registry.npmjs.org/{name}/{version}'
        with urllib.request.urlopen(url, timeout=30) as response:
            metadata = json.load(response)
        dist = metadata['dist']
        if name == '@supabase/supabase-js' and dist['integrity'] != INTEGRITY:
            raise SystemExit('Pinned SDK registry integrity changed.')
        with urllib.request.urlopen(dist['tarball'], timeout=30) as response:
            raw = response.read()
        actual = 'sha512-' + base64.b64encode(hashlib.sha512(raw).digest()).decode()
        if actual != dist['integrity']:
            raise SystemExit('Artifact integrity mismatch: ' + name)
        with tarfile.open(fileobj=io.BytesIO(raw), mode='r:gz') as archive:
            if name == '@supabase/supabase-js':
                files['supabase-2.120.0.js'] = archive.extractfile(
                    'package/dist/umd/supabase.js').read()
            licenses = [m for m in archive.getmembers() if m.isfile()
                        and m.name.rsplit('/', 1)[-1].lower() in (
                            'license', 'license.md', 'license.txt', 'license.html',
                            'copyrightnotice.txt')]
            if not licenses:
                raise SystemExit('Missing licence: ' + name)
            notice = '\n'.join(archive.extractfile(m).read().decode('utf-8')
                               for m in licenses)
            files['licenses/' + name.replace('@', '').replace('/', '-') + '.txt'] = (
                f'{name}@{version}\nDeclared licence: {metadata["license"]}\n\n' +
                notice).encode()
        artifacts.append({'package': name, 'version': version,
                          'license': metadata['license'], 'url': dist['tarball'],
                          'integrity': actual})
    for name, data in files.items():
        target = ROOT / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    manifest = {'sdkVersion': VERSION, 'source': 'official npm registry',
                'dependencyResolutionSource': 'supabase-js v2.120.0 pnpm-lock.yaml',
                'artifacts': artifacts,
                'files': {name: hashlib.sha256(data).hexdigest()
                          for name, data in sorted(files.items())}}
    (ROOT / 'manifest.json').write_text(
        json.dumps(manifest, indent=2) + '\n', encoding='utf-8')


def verify():
    manifest = json.loads((ROOT / 'manifest.json').read_text(encoding='utf-8'))
    if manifest['sdkVersion'] != VERSION:
        raise SystemExit('Unexpected SDK version.')
    for name, expected in manifest['files'].items():
        path = ROOT / name
        if not path.resolve().is_relative_to(ROOT.resolve()):
            raise SystemExit('Invalid manifest path.')
        if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
            raise SystemExit('Vendored file mismatch: ' + name)
    bundle = (ROOT / 'supabase-2.120.0.js').read_bytes()
    sri = 'sha384-' + base64.b64encode(hashlib.sha384(bundle).digest()).decode()
    if sri != 'sha384-52qrr4g2otI6DO3GY9aVkrMvpcIQmZsUFXzMF3SqV/x7cWDxfdXmNBaNj1lio1MV':
        raise SystemExit('Pinned browser bundle mismatch.')
    print(f'PASS: {len(manifest["files"])} vendor files; browser bundle SRI matches.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--acquire', action='store_true')
    args = parser.parse_args()
    if args.acquire:
        acquire()
    verify()
