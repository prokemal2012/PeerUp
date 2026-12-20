"""Set only public native Clerk configuration; never accepts a secret key."""
import base64,plistlib,re
from runtime_config import native_issuer
from pathlib import Path
root=Path(__file__).resolve().parent.parent
key=input('Clerk publishable key (pk_test_ or pk_live_): ').strip()
try: origin=native_issuer(key)
except ValueError as e: raise SystemExit(str(e))
if not origin: raise SystemExit('Expected a publishable key. Configuration was not changed.')
file=root/'PeerUp/Info.plist';value=plistlib.loads(file.read_bytes());value['ClerkPublishableKey']=key;file.write_bytes(plistlib.dumps(value))
env=root/'Backend/.env.local'
if env.exists():
    value=env.read_text()
    line="CLERK_ISSUER_URL='"+origin+"'"
    if re.search(r'^(?:export\s+)?CLERK_ISSUER_URL\s*=.*$',value,re.MULTILINE):
        value=re.sub(r'^(?:export\s+)?CLERK_ISSUER_URL\s*=.*$',lambda m:line,value,flags=re.MULTILINE)
    else:value=value.rstrip()+"\n"+line+"\n"
    env.write_text(value)
else:env.write_text("CLERK_ISSUER_URL='"+origin+"'\n")
env.chmod(0o600)
print('Public native key and backend issuer synchronized. Other environment settings were preserved. No secret key was requested.')
