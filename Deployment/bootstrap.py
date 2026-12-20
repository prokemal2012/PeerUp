"""Install a versioned, SHA-256-checked source snapshot into the public Python image."""
import base64,hashlib,json,os,subprocess,sys,zlib
from pathlib import Path
raw=zlib.decompress(base64.b64decode(os.environ['PEERUP_SOURCE_B64']))
if hashlib.sha256(raw).hexdigest()!=os.environ['PEERUP_SOURCE_SHA256']:raise SystemExit('Source checksum mismatch')
files=json.loads(raw)
allowed={'server.py','social.py','clerk_auth.py','learning.py','educators.py','cloud_start.py','requirements.txt'}
if set(files)!=allowed:raise SystemExit('Unexpected source files')
root=Path('/app');root.mkdir(exist_ok=True)
for name,content in files.items():(root/name).write_text(content)
subprocess.run([sys.executable,'-m','pip','install','--no-cache-dir','-r',str(root/'requirements.txt')],check=True)
os.chdir(root)
os.execv(sys.executable,[sys.executable,str(root/'cloud_start.py')])
