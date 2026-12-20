"""Stop only this project's verified quick tunnel, keeping the local API intact."""
import json
import os
from pathlib import Path
import shlex
import shutil
import signal
import subprocess

root=Path(__file__).resolve().parent
state=root/'.public-access.json'
if not state.exists():raise SystemExit('No PeerUp Internet tunnel has been started.')
value=json.loads(state.read_text());pid=value.get('pid')
if type(pid) is not int or pid<=1:raise SystemExit('Invalid tunnel state; no process was stopped.')
command=subprocess.run(['ps','-p',str(pid),'-o','command='],capture_output=True,text=True).stdout.strip()
if not command:raise SystemExit('PeerUp Internet access is already stopped.')
args=shlex.split(command)
allowed={(root/'.tools/cloudflared').resolve()}
if shutil.which('cloudflared'):allowed.add(Path(shutil.which('cloudflared')).resolve())
if not args or Path(args[0]).resolve() not in allowed or 'tunnel' not in args or '--url' not in args:
    raise SystemExit('Process identity changed; nothing was stopped.')
index=args.index('--url')+1
if index>=len(args):raise SystemExit('Tunnel arguments are invalid; nothing was stopped.')
target=args[index]
if not target.startswith('http://127.0.0.1:') or not target.removeprefix('http://127.0.0.1:').isdigit():
    raise SystemExit('This is not the PeerUp loopback tunnel; nothing was stopped.')
os.kill(pid,signal.SIGINT)
print('PeerUp Internet access stopped. The existing local backend was not reset.')
