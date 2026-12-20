"""Expose the existing Clerk-protected API via a verified HTTPS tunnel.

No database migration, router port forwarding, provider keys or billing setup.
The foreground process owns only the tunnel (and a backend it started itself).
"""
import fcntl
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import time
import urllib.error
import urllib.request

ROOT=Path(__file__).resolve().parent.parent
STATE=ROOT/'Deployment/.public-access.json'
TOOLS=ROOT/'Deployment/.tools'
sys.path.insert(0,str(ROOT/'Backend'))
from runtime_config import native_issuer


def api_request(url):
    # Identify our verifier; Cloudflare rejects the generic Python user agent on workers.dev.
    return urllib.request.Request(url,headers={'User-Agent':'PeerUp/1.0 (Deployment verification)'})


def health(origin,issuer):
    with urllib.request.urlopen(api_request(origin+'/health'),timeout=5) as response:value=json.load(response)
    if value.get('status')!='ok' or value.get('service')!='PeerUp API' or value.get('auth')!='clerk' or value.get('clerkIssuer')!=issuer:
        raise ValueError('Expected the existing Clerk-protected PeerUp backend.')
    return value


def verify_public(origin,issuer,local):
    if not re.fullmatch(r'https://[a-z0-9-]+\.trycloudflare\.com',origin):raise ValueError('Invalid tunnel origin')
    value=health(origin,issuer)
    if value.get('apiFingerprint')!=local.get('apiFingerprint'):raise ValueError('Public API differs from the local server')
    with urllib.request.urlopen(api_request(origin+'/ready'),timeout=5) as response:
        if json.load(response).get('status')!='ready':raise ValueError('Database not ready')
    try:urllib.request.urlopen(api_request(origin+'/me'),timeout=5)
    except urllib.error.HTTPError as e:
        if e.code!=401:raise ValueError('Public API authentication check failed')
    else:raise ValueError('Public API unexpectedly allowed an anonymous account read')


class TunnelUnavailable(RuntimeError):
    pass


def monitor(tunnel, origin, issuer, local, interval=30):
    """A Quick Tunnel can expire while its process keeps running indefinitely."""
    failures=0
    while tunnel.poll() is None:
        time.sleep(interval)
        if tunnel.poll() is not None:return  # An explicit Stop must stay stopped.
        try:
            current=health(origin,issuer)
            if current.get('apiFingerprint')!=local.get('apiFingerprint'):
                raise ValueError('Backend changed')
            failures=0
        except (OSError,ValueError):
            failures+=1
            if failures>=3:raise TunnelUnavailable('Public connection became unavailable; reconnecting the same PeerUp address.')


def main():
    TOOLS.mkdir(exist_ok=True)
    settings=plistlib.loads((ROOT/'PeerUp/Info.plist').read_bytes())
    issuer=native_issuer(settings.get('ClerkPublishableKey',''))
    if not issuer:raise SystemExit('Configure Clerk before enabling Internet access.')
    port=int(os.environ.get('PEERUP_PORT','8787'))
    origin='http://127.0.0.1:'+str(port)
    lock=open(TOOLS/'public-access.lock','w')
    try:fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    except BlockingIOError:
        try:
            previous=json.loads(STATE.read_text());local=health(origin,issuer)
            verify_public(previous.get('upstreamOrigin') or previous['origin'],issuer,local)
            if not previous.get('temporary',True):
                from stable_access import CONFIG,validate_config,verify
                configured=validate_config(json.loads(CONFIG.read_text()))
                if previous['origin']!=configured['origin']:raise ValueError('Stable address differs from the configured Worker')
                verify(previous['origin'],issuer,local)
            print('PeerUp Internet access is already running: '+previous['origin'],flush=True)
            return
        except Exception:raise SystemExit('A tunnel is starting or reconnecting. Keep its existing terminal open and try again shortly.')
    binary=shutil.which('cloudflared') or str(TOOLS/'cloudflared')
    if not Path(binary).is_file():raise SystemExit('Run python3 Deployment/install_tunnel.py first.')
    owned_backend=None;tunnel=None;awake=None
    try:
        try:local=health(origin,issuer)
        except (OSError,ValueError):
            # Never replace an incompatible listener or load private values here.
            with open(TOOLS/'public-backend.log','w') as log:
                owned_backend=subprocess.Popen([str(ROOT/'Start Backend.command')],cwd=ROOT,stdout=log,stderr=subprocess.STDOUT)
            for _ in range(100):
                if owned_backend.poll() is not None:raise RuntimeError('Backend startup failed. See Deployment/.tools/public-backend.log.')
                try:local=health(origin,issuer);break
                except (OSError,ValueError):time.sleep(.2)
            else:raise RuntimeError('Backend did not become ready.')
        log_path=TOOLS/'public-tunnel.log'
        with open(log_path,'w') as log:
            tunnel=subprocess.Popen([binary,'tunnel','--no-autoupdate','--protocol','http2','--url',origin],stdout=log,stderr=subprocess.STDOUT)
        print('Connecting the existing backend to public HTTPS…',flush=True)
        public=None
        deadline=time.monotonic()+90
        while time.monotonic()<deadline:
            if tunnel.poll() is not None:raise RuntimeError('Tunnel stopped. See Deployment/.tools/public-tunnel.log.')
            match=re.search(r'https://[a-z0-9-]+\.trycloudflare\.com',log_path.read_text(errors='replace'))
            if match:
                candidate=match[0]
                try:verify_public(candidate,issuer,local);public=candidate;break
                except (OSError,ValueError):time.sleep(.5)
            else:time.sleep(.2)
        if public is None:raise RuntimeError('Public HTTPS connection did not become ready.')
        upstream=public
        from stable_access import CONFIG,activate
        stable=CONFIG.exists()
        if stable:
            print('Updating the stable Cloudflare address…',flush=True)
            public=activate(upstream,issuer,local)
        state={'origin':public,'upstreamOrigin':upstream,
               'provider':'Cloudflare Worker + Tunnel' if stable else 'Cloudflare Quick Tunnel',
               'temporary':not stable,'pid':tunnel.pid,
               'database':'existing local SQLite','startedAt':time.time()}
        temporary=STATE.with_suffix('.tmp');temporary.write_text(json.dumps(state,indent=2)+'\n');temporary.replace(STATE)
        # Verification above completes before modifying the native build setting.
        settings['PeerUpAPIBaseURL']=public
        (ROOT/'PeerUp/Info.plist').write_bytes(plistlib.dumps(settings))
        if shutil.which('caffeinate'):
            awake=subprocess.Popen(['caffeinate','-i','-s','-w',str(tunnel.pid)])
        print('\nPeerUp public API: '+public,flush=True)
        print('Works from Wi-Fi and mobile data. Clerk authentication is required.',flush=True)
        print('The Xcode project uses this fixed address. Rebuild after an address change.',flush=True)
        print('Keep this Mac connected, its lid open and this terminal running. Control-C closes Internet access.',flush=True)
        print(('This address stays the same after restarts.' if stable else 'This temporary address changes if the tunnel is restarted.')+
              ' Voice/video calls still use the local network.',flush=True)
        monitor(tunnel,public,issuer,local)
    except KeyboardInterrupt:pass
    finally:
        for process in (tunnel,awake,owned_backend):
            if process and process.poll() is None:
                process.terminate()
                try:process.wait(timeout=8)
                except subprocess.TimeoutExpired:
                    process.kill();process.wait(timeout=3)
        fcntl.flock(lock,fcntl.LOCK_UN);lock.close()


if __name__=='__main__':
    def interrupted(_signal,_frame):raise KeyboardInterrupt()
    signal.signal(signal.SIGTERM,interrupted)
    signal.signal(signal.SIGHUP,interrupted)
    while True:
        try:
            main();break
        except TunnelUnavailable as error:
            print(str(error),flush=True);time.sleep(3)
        except (OSError,ValueError,RuntimeError) as error:raise SystemExit(str(error))
