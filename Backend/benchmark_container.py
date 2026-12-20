"""Verify the built image under a 128 MiB limit using disposable sample data.

Never reads .env.local, provider keys, accounts or the real database. No hosting
account is needed; Docker must be running. Cleans up its own container on exit.
"""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import statistics
import subprocess
import tempfile
import time
from unittest.mock import patch
import uuid

import httpx
import benchmark_backend
import database
import server


def docker(*args):
    return subprocess.check_output(['docker',*args],text=True).strip()


def main():
    p=argparse.ArgumentParser();p.add_argument('--image',default='peerup-backend:local');p.add_argument('--output',required=True)
    args=p.parse_args();name='peerup-resource-check-'+uuid.uuid4().hex[:10]
    with tempfile.TemporaryDirectory(prefix='peerup-resource-fixture-') as tmp:
        root=Path(tmp);target=root/'fixture.sqlite'
        with patch.dict(os.environ,{'CLERK_ISSUER_URL':'','PEERUP_ALLOW_LOCAL_TEST_AUTH':'1'}):
            server.init_db(target);benchmark_backend.seed()
            with server.conn() as c:c.execute("UPDATE users SET role='admin' WHERE id='fixture-0000'")
            database.close_pools()
        root.chmod(0o777);target.chmod(0o666)
        try:
            docker('run','-d','--name',name,'--memory=128m','--memory-swap=128m','--cpus=1','--pids-limit=32',
                   '--user','10001:10001','-p','127.0.0.1::8787','-v',tmp+':/data',
                   '-e','CLERK_ISSUER_URL=','-e','PEERUP_ALLOW_LOCAL_TEST_AUTH=1',
                   args.image,'python','server.py','--host','0.0.0.0','--db','/data/fixture.sqlite')
            binding=json.loads(docker('inspect',name))[0]['NetworkSettings']['Ports']['8787/tcp'][0]
            origin='http://127.0.0.1:'+binding['HostPort']
            with httpx.Client(base_url=origin,headers={'Authorization':'Bearer fixture-benchmark-token'},timeout=20,
                              limits=httpx.Limits(max_connections=8,max_keepalive_connections=8)) as client:
                for _ in range(100):
                    try:
                        if client.get('/health').status_code==200:break
                    except httpx.RequestError:pass
                    time.sleep(.1)
                else:raise RuntimeError('Resource-limited container failed to start: '+docker('logs',name))
                paths=['/me','/people','/tutors','/conversations','/leaderboard']
                # Warm up without timing first-run badge writes/schema setup.
                for path in paths:client.get(path).raise_for_status()
                def get(index):
                    started=time.perf_counter();r=client.get(paths[index%len(paths)])
                    return r.status_code,(time.perf_counter()-started)*1000
                started=time.perf_counter()
                with ThreadPoolExecutor(max_workers=8) as pool:results=list(pool.map(get,range(100)))
                duration=time.perf_counter()-started
                diagnostics=client.get('/admin/diagnostics');diagnostics.raise_for_status()
                ready=client.get('/ready');ready.raise_for_status()
            inspection=json.loads(docker('inspect',name))[0]
            image=json.loads(docker('image','inspect',args.image))[0]
            output={'scope':'Linux Docker, synthetic SQLite data, 128 MiB RAM, 1 CPU, 32 tasks, eight concurrent HTTP clients; no external AI/Clerk calls',
                    'requests':100,'statuses':dict(Counter(str(s) for s,_ in results)),
                    'requestsPerSecond':round(100/duration,2),'p95Ms':round(sorted(t for _,t in results)[94],2),
                    'memoryLimitBytes':inspection['HostConfig']['Memory'],'oomKilled':inspection['State']['OOMKilled'],
                    'ready':ready.json()['status']=='ready','imageBytes':image['Size'],'diagnostics':diagnostics.json()}
            Path(args.output).write_text(json.dumps(output,indent=2)+'\n');print(json.dumps(output,indent=2))
            if output['statuses']!={'200':100} or output['oomKilled']:raise SystemExit(1)
        finally:
            subprocess.run(['docker','rm','-f',name],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)


if __name__=='__main__':main()
