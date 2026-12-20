"""Deploy/repoint a small Cloudflare Worker without moving the local database.

Uses the separate peerup-stable Wrangler OAuth profile. Tokens stay in memory;
none are copied into the app, backend environment, deployment state or logs.
No billing/subscription endpoints are called and no paid resources are created.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import time
import urllib.error
import urllib.request
import uuid

ROOT = Path(__file__).resolve().parent.parent
CONFIG = ROOT / 'Deployment/.stable-access.json'
TOOLS = ROOT / 'Deployment/.tools'
PROJECT = 'peerup-native-api-v1'


def credential():
    bundled = Path.home() / '.cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node'
    node = os.environ.get('PEERUP_NODE') or (str(bundled) if bundled.is_file() else shutil.which('node'))
    cli = TOOLS / 'wrangler/node_modules/wrangler/bin/wrangler.js'
    if not node or not cli.is_file():
        raise RuntimeError('Install Node.js 22.17+ and Wrangler in Deployment/.tools/wrangler first.')
    # Wrangler's ordinary command log can include stdout; never log token output.
    env = dict(os.environ, WRANGLER_LOG_PATH=os.devnull, WRANGLER_SEND_METRICS='false')
    # Avoid accidentally selecting credentials belonging to another project.
    for key in list(env):
        if key.startswith('CLOUDFLARE_'): env.pop(key)
    result = subprocess.run([node, str(cli), 'auth', 'token', '--json', '--profile', 'peerup-stable'],
                            cwd=ROOT, env=env, capture_output=True, text=True, timeout=45)
    try:
        value = json.loads(result.stdout)
        if result.returncode or value.get('type') != 'oauth' or not value.get('token'): raise ValueError()
        return value['token']
    except (ValueError, TypeError):
        raise RuntimeError('Sign in again with the peerup-stable Wrangler profile; the saved login is unavailable.') from None


class Cloudflare:
    def __init__(self): self._token = credential()

    def request(self, path, method='GET', value=None, body=None, content_type=None):
        headers = {'Authorization': 'Bearer ' + self._token}
        if value is not None:
            body = json.dumps(value).encode(); content_type = 'application/json'
        if content_type: headers['Content-Type'] = content_type
        request = urllib.request.Request('https://api.cloudflare.com/client/v4' + path,
                                         data=body, headers=headers, method=method)
        try:
            with urllib.request.urlopen(request, timeout=30) as response: data = json.load(response)
        except urllib.error.HTTPError as error:
            # Never echo request headers, OAuth tokens or the full provider response.
            raise RuntimeError('Cloudflare API request failed (HTTP ' + str(error.code) + ').') from None
        if not data.get('success'): raise RuntimeError('Cloudflare rejected the deployment request.')
        return data.get('result')


def validate_config(value):
    if not re.fullmatch(r'[a-f0-9]{32}', value.get('accountID', '')): raise ValueError('Invalid Cloudflare account.')
    if not re.fullmatch(r'peerup-api(?:-[a-f0-9]{8})?', value.get('worker', '')): raise ValueError('Invalid PeerUp Worker name.')
    expected = 'https://' + value['worker'] + '.' + value.get('subdomain', '') + '.workers.dev'
    if not re.fullmatch(r'https://peerup-api(?:-[a-f0-9]{8})?\.[a-z0-9-]+\.workers\.dev', expected):
        raise ValueError('Invalid Workers subdomain.')
    if value.get('origin') != expected: raise ValueError('Stable URL does not match the Worker.')
    return value


def verify(origin, issuer, local):
    from start_public_access import health,api_request
    value = health(origin, issuer)
    if value.get('apiFingerprint') != local.get('apiFingerprint'): raise ValueError('Stable address points to a different backend.')
    with urllib.request.urlopen(api_request(origin + '/ready'), timeout=8) as response:
        if json.load(response).get('status') != 'ready': raise ValueError('Stable backend is not ready.')
    for path in ['/me', '/people', '/tutors', '/conversations']:
        try: urllib.request.urlopen(api_request(origin + path), timeout=8)
        except urllib.error.HTTPError as error:
            if error.code != 401: raise ValueError('Stable address failed the authentication check.')
        else: raise ValueError('Stable address allowed an anonymous account read.')


def publish(api, config, upstream):
    if not re.fullmatch(r'https://[a-z0-9-]+\.trycloudflare\.com', upstream): raise ValueError('Expected a verified Cloudflare tunnel.')
    validate_config(config)
    path = '/accounts/' + config['accountID'] + '/workers/scripts/' + config['worker']
    scripts = api.request('/accounts/' + config['accountID'] + '/workers/scripts')
    if any(script.get('id') == config['worker'] for script in scripts):
        settings = api.request(path + '/settings')
        bindings = {b.get('name'): b.get('text') for b in settings.get('bindings', [])}
        if bindings.get('PEERUP_PROJECT') != PROJECT:
            raise RuntimeError('This Worker belongs to another project; it was not modified.')
    metadata = {'main_module': 'proxy.mjs', 'compatibility_date': '2026-10-01',
                'bindings': [{'type': 'plain_text', 'name': 'UPSTREAM_ORIGIN', 'text': upstream},
                             {'type': 'plain_text', 'name': 'PEERUP_PROJECT', 'text': PROJECT}],
                'observability': {'enabled': False}}
    boundary = 'peerup' + uuid.uuid4().hex
    body = bytearray()
    for name, filename, mime, content in [
        ('metadata', None, 'application/json', json.dumps(metadata).encode()),
        ('proxy.mjs', 'proxy.mjs', 'application/javascript+module', (ROOT / 'Deployment/Cloudflare/proxy.mjs').read_bytes()),
    ]:
        disposition = 'form-data; name="' + name + '"'
        if filename: disposition += '; filename="' + filename + '"'
        body.extend(('--' + boundary + '\r\nContent-Disposition: ' + disposition + '\r\nContent-Type: ' + mime + '\r\n\r\n').encode())
        body.extend(content); body.extend(b'\r\n')
    body.extend(('--' + boundary + '--\r\n').encode())
    api.request(path, 'PUT', body=bytes(body), content_type='multipart/form-data; boundary=' + boundary)
    api.request(path + '/subdomain', 'POST', value={'enabled': True, 'previews_enabled': False})


def activate(upstream, issuer, local, config=None):
    from start_public_access import verify_public
    verify_public(upstream, issuer, local)
    config = validate_config(config or json.loads(CONFIG.read_text()))
    publish(Cloudflare(), config, upstream)
    for attempt in range(24):
        try: verify(config['origin'], issuer, local); break
        except (OSError, ValueError):
            if attempt == 23: raise RuntimeError('Worker deployed but verification failed. The app URL was not changed.') from None
            time.sleep(1)
    config['upstreamOrigin'] = upstream; config['verifiedAt'] = time.time()
    temporary = CONFIG.with_suffix('.tmp')
    temporary.write_text(json.dumps(config, indent=2) + '\n'); temporary.replace(CONFIG)
    return config['origin']


def setup(account_id=None):
    from start_public_access import STATE, health
    from runtime_config import native_issuer
    settings = plistlib.loads((ROOT / 'PeerUp/Info.plist').read_bytes())
    issuer = native_issuer(settings.get('ClerkPublishableKey', ''))
    local = health('http://127.0.0.1:' + os.environ.get('PEERUP_PORT', '8787'), issuer)
    tunnel = json.loads(STATE.read_text())
    upstream = tunnel.get('upstreamOrigin') or tunnel['origin']
    if CONFIG.exists(): config = validate_config(json.loads(CONFIG.read_text()))
    else:
        api = Cloudflare(); accounts = api.request('/accounts?per_page=50')
        choices = [a for a in accounts if not account_id or a['id'] == account_id]
        if len(choices) != 1:
            for account in choices: print(account['id'] + '  ' + account['name'])
            raise RuntimeError('Choose a Cloudflare account with --account-id; no deployment was made.')
        account = choices[0]['id']
        subdomain = api.request('/accounts/' + account + '/workers/subdomain').get('subdomain')
        if not subdomain: raise RuntimeError('Set up your free workers.dev subdomain in Cloudflare Workers & Pages first.')
        worker = 'peerup-api-' + hashlib.sha256(str(ROOT).encode()).hexdigest()[:8]
        config = {'accountID': account, 'worker': worker, 'subdomain': subdomain,
                  'origin': 'https://' + worker + '.' + subdomain + '.workers.dev'}
    public = activate(upstream, issuer, local, config)
    settings['PeerUpAPIBaseURL'] = public
    (ROOT / 'PeerUp/Info.plist').write_bytes(plistlib.dumps(settings))
    tunnel.update(origin=public, upstreamOrigin=upstream, temporary=False, provider='Cloudflare Worker + Tunnel')
    STATE.write_text(json.dumps(tunnel, indent=2) + '\n')
    print('PeerUp stable API: ' + public)
    print('Verified Clerk, backend fingerprint, database readiness and private endpoints. Rebuild the app once.')
    print('Keep this Mac and Start Internet Backend.command running. The address remains the same after restarts.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(); parser.add_argument('--account-id'); args = parser.parse_args()
    try: setup(args.account_id)
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as error: raise SystemExit(str(error))
