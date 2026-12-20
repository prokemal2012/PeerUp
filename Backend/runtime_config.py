"""Derive backend auth from the native public key; refuse divergent instances."""
import base64, os, plistlib, re
from pathlib import Path

def native_issuer(key):
    if not key: return ''
    if not re.fullmatch(r'pk_(?:test|live)_[A-Za-z0-9_-]+',key): raise ValueError('Invalid Clerk publishable key in PeerUp/Info.plist.')
    try:
        payload=key.split('_',2)[2]
        decoded=base64.b64decode(payload+'='*((-len(payload))%4),altchars=b'-_',validate=True).decode()
        if not decoded.endswith('$'): raise ValueError()
        host=decoded[:-1]
        if not re.fullmatch(r'[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?',host) or '.' not in host: raise ValueError()
    except Exception: raise ValueError('Invalid Clerk publishable key encoding.') from None
    return 'https://'+host.lower()

def resolve(key,configured):
    expected=native_issuer(key);configured=configured.strip().rstrip('/')
    if expected and configured and expected!=configured:
        raise ValueError('App and backend use different Clerk instances. Run Configure Clerk.command with the intended publishable key, or correct CLERK_ISSUER_URL in Backend/.env.local.')
    if configured and not expected:
        raise ValueError('Backend uses Clerk but the app has no publishable key. Run Configure Clerk.command first.')
    return expected or configured

if __name__=='__main__':
    try:
        p=Path(__file__).resolve().parent.parent/'PeerUp/Info.plist'
        key=plistlib.loads(p.read_bytes()).get('ClerkPublishableKey','')
        print(resolve(key,os.environ.get('CLERK_ISSUER_URL','')))
    except (ValueError,OSError) as e: raise SystemExit(str(e))
