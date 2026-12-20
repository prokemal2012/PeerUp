"""Install the official macOS tunnel client locally; no account or key required."""
import hashlib
import io
import json
from pathlib import Path
import platform
import tarfile
import urllib.request

def main():
    if platform.system()!='Darwin':raise SystemExit('Install cloudflared for your platform from https://developers.cloudflare.com/tunnel/downloads/')
    root=Path(__file__).resolve().parent/'.tools';root.mkdir(exist_ok=True)
    request=urllib.request.Request('https://api.github.com/repos/cloudflare/cloudflared/releases/latest',headers={'User-Agent':'PeerUp-local-setup','Accept':'application/vnd.github+json'})
    with urllib.request.urlopen(request,timeout=30) as response:release=json.load(response)
    name='cloudflared-darwin-'+('arm64' if platform.machine()=='arm64' else 'amd64')+'.tgz'
    asset=next(a for a in release['assets'] if a['name']==name)
    expected=asset.get('digest')
    if not expected or not expected.startswith('sha256:'):raise SystemExit('Official SHA-256 digest missing; download refused.')
    with urllib.request.urlopen(asset['browser_download_url'],timeout=60) as response:data=response.read(100_000_000)
    actual='sha256:'+hashlib.sha256(data).hexdigest()
    if actual!=expected:raise SystemExit('Download checksum mismatch; install refused.')
    with tarfile.open(fileobj=io.BytesIO(data),mode='r:gz') as archive:
        member=next(m for m in archive.getmembers() if m.name.lstrip('./')=='cloudflared' and m.isfile())
        binary=root/'cloudflared';binary.write_bytes(archive.extractfile(member).read());binary.chmod(0o755)
    (root/'cloudflared-source.json').write_text(json.dumps({'release':release['tag_name'],'url':asset['browser_download_url'],'digest':actual,'matchedOfficialDigest':True},indent=2)+'\n')
    print('Installed official cloudflared '+release['tag_name']+'; SHA-256 verified.')

if __name__=='__main__':main()
