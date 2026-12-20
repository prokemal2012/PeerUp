"""Reproducible route benchmark. All records live in a disposable fixture database.

No real accounts, API keys, provider calls or live listener are used.
"""
import argparse
import json
import os
import statistics
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path
from unittest.mock import patch

import database
import server


def seed():
    profile = dict(name='Fixture learner', grade=11, needs=['Matematik'], offers=['Fizik'],
                   days=server.DAYS, start='00:00', end='23:59', format='Her ikisi de', topic='Functions')
    application = dict(subjects=['Fizik'], headline='Fixture tutor', bio='Example teaching profile',
                       experience='Peer learning', days=server.DAYS, start='00:00', end='23:59', format='Her ikisi de')
    with server.conn() as c:
        c.execute('BEGIN IMMEDIATE')
        for i in range(201):
            uid=f'fixture-{i:04d}'
            p=dict(profile, name=f'Learner {i:04d}')
            c.execute('INSERT INTO users VALUES(?,?,?,?,?,?,?)',
                      (uid, uid+'@example.invalid', 'fixture-only', 'student', json.dumps(p), server.stamp(), 'fixture'))
            c.execute('INSERT INTO social_profiles VALUES(?,?)', (uid, json.dumps(dict(discoverable=True, leaderboardOptIn=True, openDMs=True))))
            c.execute('INSERT INTO applications(id,user_id,payload,status,created) VALUES(?,?,?,?,?)',
                      ('application-'+uid, uid, json.dumps(application), 'approved', server.stamp()))
            if i:
                bid='booking-'+uid
                c.execute('INSERT INTO bookings VALUES(?,?,?,?,?,?,?,?,?,?,?)',
                          (bid,'fixture-0000',uid,'Fizik','Example',server.stamp(),30,'Çevrim içi','completed',server.stamp(),server.stamp()))
                c.execute('INSERT INTO tutor_ratings VALUES(?,?,?,?,?,?)', (bid,'fixture-0000',uid,5,'Useful',server.stamp()))
                for j in range(3):
                    c.execute('INSERT INTO messages VALUES(?,?,?,?,?)', (bid+f'-{j}',bid,uid,'Example message',server.stamp()))
                if i<=80:
                    cid='conversation-'+uid
                    c.execute('INSERT INTO conversations VALUES(?,?,?,?,?,?)', (cid,'fixture-0000',uid,'fixture-0000','accepted',server.stamp()))
                    for j in range(10):
                        c.execute('INSERT INTO direct_messages VALUES(?,?,?,?,?,?,?)', (cid+f'-{j}',cid,uid,'text','Example DM',None,server.stamp()))
        c.execute('INSERT INTO tokens VALUES(?,?,?)', (server.digest('fixture-benchmark-token'),'fixture-0000',time.time()+3600))


def run(samples):
    headers={'Authorization':'Bearer fixture-benchmark-token'}
    endpoints=['/health','/me','/tutors','/people','/conversations','/leaderboard','/learning']
    output={}
    real_connect=database.connect
    count=[0]

    @contextmanager
    def traced(target):
        with real_connect(target) as c:
            c.set_trace_callback(lambda _: count.__setitem__(0,count[0]+1))
            try: yield c
            finally: c.set_trace_callback(None)

    with patch.object(database,'connect',traced):
        for endpoint in endpoints:
            elapsed=[];queries=[]
            for i in range(samples+2):
                count[0]=0;start=time.perf_counter()
                value=server.route('GET',endpoint,{},headers)
                # Include payload serialization; use the same encoder for both versions.
                encoded=json.dumps(value,ensure_ascii=False).encode()
                duration=(time.perf_counter()-start)*1000
                if i>=2:elapsed.append(duration);queries.append(count[0])
            output[endpoint]={'median_ms':round(statistics.median(elapsed),3),
                              'p95_ms':round(sorted(elapsed)[min(len(elapsed)-1,int(len(elapsed)*.95))],3),
                              'sql_statements':statistics.median(queries),'json_bytes':len(encoded)}
    return output


def main():
    p=argparse.ArgumentParser();p.add_argument('--output',required=True);p.add_argument('--samples',type=int,default=15)
    args=p.parse_args()
    with tempfile.TemporaryDirectory(prefix='peerup-performance-') as tmp, patch.dict(os.environ,{'CLERK_ISSUER_URL':'','PEERUP_ALLOW_LOCAL_TEST_AUTH':'1'}):
        server.init_db(Path(tmp)/'fixture.sqlite');seed()
        result={'scope':'Local warm route + JSON serialization; synthetic SQLite fixture; no external AI or network latency',
                'fixture':{'users':201,'tutors':201,'bookings':200,'booking_messages':600,'conversations':80,'direct_messages':800},
                'samples_per_endpoint':args.samples,'endpoints':run(args.samples)}
        if hasattr(database,'close_pools'):database.close_pools()
    Path(args.output).write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps(result,indent=2))


if __name__=='__main__':main()
