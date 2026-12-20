"""Verify the deployed public API before pointing the native app at it."""
import argparse,json,plistlib,sys,urllib.request
from pathlib import Path
from urllib.parse import urlparse
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/'Backend'))
from runtime_config import native_issuer
p=argparse.ArgumentParser();p.add_argument('url');args=p.parse_args()
u=urlparse(args.url)
if u.scheme!='https' or not u.hostname or u.username or u.password or u.query or u.fragment or u.path not in ('','/'):
    raise SystemExit('Enter the public HTTPS origin, without credentials or an API path.')
origin=args.url.rstrip('/')
file=Path(__file__).resolve().parent.parent/'PeerUp/Info.plist';settings=plistlib.loads(file.read_bytes())
with urllib.request.urlopen(origin+'/health',timeout=20) as r:health=json.load(r)
if health.get('service')!='PeerUp API' or health.get('status')!='ok' or health.get('auth')!='clerk' or health.get('clerkIssuer')!=native_issuer(settings.get('ClerkPublishableKey','')):
    raise SystemExit('API health/auth instance mismatch; native settings were not changed.')
settings['PeerUpAPIBaseURL']=origin;file.write_bytes(plistlib.dumps(settings))
print('Native API URL updated to '+origin+'. Rebuild the iOS app in Xcode.')
