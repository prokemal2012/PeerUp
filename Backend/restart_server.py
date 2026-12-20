"""Stop only this project's listener; unrelated processes are never signalled."""
import os, signal, subprocess, shlex, sys, time
from pathlib import Path
port=os.environ.get('PEERUP_PORT','8787')
if not port.isdigit(): raise SystemExit('Invalid PEERUP_PORT.')
expected=Path(__file__).resolve().with_name('server.py')
r=subprocess.run(['lsof','-nP','-t',f'-iTCP:{port}','-sTCP:LISTEN'],capture_output=True,text=True)
for item in sorted(set(r.stdout.split())):
    pid=int(item)
    command=subprocess.run(['ps','-p',str(pid),'-o','command='],capture_output=True,text=True).stdout.strip()
    cwd_result=subprocess.run(['lsof','-a','-p',str(pid),'-d','cwd','-Fn'],capture_output=True,text=True).stdout.splitlines()
    cwd=next((Path(line[1:]) for line in cwd_result if line.startswith('n')),None)
    args=shlex.split(command)
    script=next((Path(arg) for arg in args if arg.endswith('/server.py') or arg=='server.py'),None)
    if not args or 'python' not in Path(args[0]).name.lower() or script is None or cwd is None or (cwd/script).resolve()!=expected:
        raise SystemExit(f'Port {port} belongs to another process. Stop it yourself or choose PEERUP_PORT; nothing was stopped.')
    print(f'Stopping this PeerUp backend (PID {pid}).',flush=True)
    os.kill(pid,signal.SIGINT)
    for _ in range(400):
        try: os.kill(pid,0)
        except ProcessLookupError: break
        time.sleep(.1)
    else: raise SystemExit('Backend is still shutting down. Wait and retry; no force kill was used.')
