"""Measure the production Uvicorn stack with disposable synthetic data only."""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import socket
import statistics
import subprocess
import sys
import tempfile
import time
from unittest.mock import patch

import httpx
import benchmark_backend
import database
import server


def main():
    p=argparse.ArgumentParser();p.add_argument('--output',required=True);p.add_argument('--workers',type=int,default=8);args=p.parse_args()
    with tempfile.TemporaryDirectory(prefix='peerup-http-benchmark-') as tmp:
        target=str(Path(tmp)/'fixture.sqlite');server.init_db(target);benchmark_backend.seed()
        with server.conn() as c:c.execute("UPDATE users SET role='admin' WHERE id='fixture-0000'")
        database.close_pools()
        with socket.socket() as s:s.bind(('127.0.0.1',0));port=s.getsockname()[1]
        env=dict(os.environ,CLERK_ISSUER_URL='',PEERUP_ALLOW_LOCAL_TEST_AUTH='1',OPENROUTER_API_KEY='',PEERUP_HTTP_WORKERS=str(args.workers))
        with open(Path(tmp)/'runtime.log','w+') as log:
            process=subprocess.Popen([sys.executable,str(Path(server.__file__)),'--db',target,'--port',str(port)],env=env,stdout=log,stderr=log)
            try:
                with httpx.Client(base_url=f'http://127.0.0.1:{port}',headers={'Authorization':'Bearer fixture-benchmark-token','Accept-Encoding':'gzip'},
                                  limits=httpx.Limits(max_connections=8,max_keepalive_connections=8),timeout=20) as client:
                    for _ in range(100):
                        try:
                            if client.get('/health').status_code==200:break
                        except httpx.RequestError:pass
                        if process.poll() is not None:log.seek(0);raise RuntimeError(log.read())
                        time.sleep(.05)
                    else:raise RuntimeError('Production server failed to start')
                    endpoints={}
                    for path in ('/me','/people','/tutors','/conversations','/leaderboard'):
                        elapsed=[]
                        for _ in range(7):
                            start=time.perf_counter();r=client.get(path);r.raise_for_status()
                            elapsed.append((time.perf_counter()-start)*1000)
                        endpoints[path]={'median_ms':round(statistics.median(elapsed[2:]),3),
                                         'decoded_bytes':len(r.content),'wire_body_bytes':int(r.headers['content-length']),
                                         'content_encoding':r.headers.get('content-encoding','identity')}
                    routes=list(endpoints)
                    def get(i):
                        start=time.perf_counter();r=client.get(routes[i%len(routes)])
                        return r.status_code,(time.perf_counter()-start)*1000
                    start=time.perf_counter()
                    with ThreadPoolExecutor(max_workers=8) as pool:results=list(pool.map(get,range(100)))
                    total=time.perf_counter()-start
                    diagnostic=client.get('/admin/diagnostics');diagnostic.raise_for_status()
                    output={'scope':'Loopback HTTP; production Uvicorn/uvloop; SQLite synthetic fixture; gzip; local test auth; no external AI',
                            'fixture':{'users':201,'bookings':200,'conversations':80,'direct_messages':800},'http_workers':args.workers,'endpoints':endpoints,
                            'mixed_load':{'requests':len(results),'concurrency':8,'statuses':dict(Counter(str(s) for s,_ in results)),
                                          'requests_per_second':round(len(results)/total,2),
                                          'p95_ms':round(sorted(t for _,t in results)[94],3)},'diagnostics':diagnostic.json()}
                    Path(args.output).write_text(json.dumps(output,indent=2)+'\n');print(json.dumps(output,indent=2))
            finally:
                process.terminate();process.wait(timeout=35)


if __name__=='__main__':main()
