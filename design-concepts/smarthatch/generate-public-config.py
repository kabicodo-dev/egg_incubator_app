"""Generate explicit public client settings; never reads .env or environment."""
import argparse
import base64
import json
from pathlib import Path
import re


def generate(url, public_key, expected_project):
    url, public_key = url.strip(), public_key.strip()
    if not re.fullmatch(r'[a-z0-9]{20}', expected_project):
        raise ValueError('Explicit expected project reference required.')
    if url.rstrip('/') != f'https://{expected_project}.supabase.co':
        raise ValueError('URL does not match the explicit expected project.')
    if not public_key.startswith('sb_publishable_'):
        try:
            payload = public_key.split('.')[1]
            role = json.loads(base64.urlsafe_b64decode(
                payload + '=' * (-len(payload) % 4)))['role']
        except Exception:
            raise ValueError('Supply only a public publishable/anon key.') from None
        if role != 'anon':
            raise ValueError('Privileged keys are forbidden.')
    elif public_key == 'sb_publishable_':
        raise ValueError('Empty public key.')
    # External script only; JSON escaping prevents executable config values.
    return "'use strict';\nconst REAL_ACCOUNT_CONFIG=Object.freeze(" + json.dumps(
        {'url': url, 'publicKey': public_key, 'expectedProjectRef': expected_project}, ensure_ascii=True
    ).replace('<', '\\u003c') + ');\n'


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--url', required=True)
    parser.add_argument('--public-key', required=True)
    parser.add_argument('--expected-project', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[2]
    if args.output.resolve().is_relative_to(repo):
        parser.error('Generated settings must stay outside the repository.')
    text = generate(args.url, args.public_key, args.expected_project)
    with args.output.open('x', encoding='utf-8') as output:
        output.write(text)
    print('Public configuration generated outside repository; not activated.')
