"""Failure, privacy, concurrency and real production-transport regression checks."""
import asyncio
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager,closing
import gzip
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from types import SimpleNamespace
from unittest.mock import patch

import httpx
import ai_transport
import backup_database
import database
import http_runtime
import job_queue
import server
import social
from runtime_support import BoundedCache

PROFILE=dict(name='Fixture learner',grade=11,needs=['Matematik'],offers=['Fizik'],topic='Functions',
             days=server.DAYS,start='00:00',end='23:59',format='Her ikisi de')


class Fixture(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.env=patch.dict(os.environ,{'CLERK_ISSUER_URL':'','PEERUP_ALLOW_LOCAL_TEST_AUTH':'1'})
        self.env.start();server.init_db(Path(self.temp.name)/'fixture.sqlite')
        with server.conn() as c:
            for uid in ('viewer','peer','private'):
                c.execute('INSERT INTO users VALUES(?,?,?,?,?,?,?)',(uid,uid+'@example.invalid','fixture','student',json.dumps(dict(PROFILE,name=uid)),server.stamp(),'fixture'))
            c.execute('INSERT INTO tokens VALUES(?,?,?)',(server.digest('fixture-token'),'viewer',time.time()+3600))
        self.headers={'Authorization':'Bearer fixture-token'}
    def tearDown(self):
        server.learning.stop_workers();database.close_pools();self.env.stop();self.temp.cleanup()


class DatabaseTests(unittest.TestCase):
    def test_online_backup_includes_committed_wal_and_preserves_source(self):
        import sqlite3
        with tempfile.TemporaryDirectory() as tmp:
            source=Path(tmp)/'live.sqlite'
            with closing(sqlite3.connect(source)) as c:
                c.execute('PRAGMA journal_mode=WAL');c.execute('CREATE TABLE example(value TEXT)')
                c.execute('INSERT INTO example VALUES(?)',('preserved',));c.commit()
                destination=backup_database.backup(source,Path(tmp)/'backups')
                with closing(sqlite3.connect(destination)) as saved:self.assertEqual(saved.execute('SELECT value FROM example').fetchone()[0],'preserved')
                self.assertEqual(c.execute('SELECT COUNT(*) FROM example').fetchone()[0],1)
            self.assertEqual(destination.stat().st_mode&0o777,0o600)
    def test_pool_reuse_rollbacks_and_foreign_keys(self):
        with tempfile.TemporaryDirectory() as tmp:
            target=str(Path(tmp)/'pool.sqlite')
            with database.connect(target) as c:
                c.execute('CREATE TABLE example(id INTEGER PRIMARY KEY)');c.execute('INSERT INTO example VALUES(1)')
            with self.assertRaises(RuntimeError):
                with database.connect(target) as c:
                    c.execute('BEGIN IMMEDIATE');c.execute('INSERT INTO example VALUES(2)');raise RuntimeError()
            with database.connect(target) as c:
                self.assertEqual(c.execute('SELECT COUNT(*) FROM example').fetchone()[0],1)
                self.assertEqual(c.execute('PRAGMA foreign_keys').fetchone()[0],1)
                self.assertEqual(c.execute('PRAGMA synchronous').fetchone()[0],2)
            self.assertEqual(database.stats(target)['created'],1)
            self.assertGreaterEqual(database.stats(target)['reused'],2);database.close_pools()
    def test_pool_bounds_and_exclusive_lease(self):
        with tempfile.TemporaryDirectory() as tmp:
            pool=database.ConnectionPool(str(Path(tmp)/'pool.sqlite'),maximum=1,timeout=.02)
            c=pool.acquire()
            with self.assertRaises(database.PoolBusy):pool.acquire()
            pool.release(c)
            with ThreadPoolExecutor(max_workers=1) as executor:
                other=executor.submit(pool.acquire).result();self.assertIs(other,c);pool.release(other)
            self.assertEqual(pool.stats()['waitTimeouts'],1);pool.close()
    def test_bad_connection_creation_does_not_leak_capacity(self):
        pool=database.ConnectionPool('/not-an-existing-directory/database.sqlite',maximum=1,timeout=.01)
        for _ in range(2):
            with self.assertRaises(Exception):pool.acquire()
        self.assertEqual(pool.stats()['connections'],0);pool.close()


class BatchPrivacyTests(Fixture):
    def test_batch_course_progress_and_badges_match_single_profile(self):
        with server.conn() as c:
            course={'lessons':[{'id':'one'},{'id':'two'}],'units':[{'startIndex':0,'lessonCount':1},{'startIndex':1,'lessonCount':1}]}
            c.execute('INSERT INTO learning_courses VALUES(?,?,?,?,?,?,?,?)',('course','peer','Matematik','private goal','Başlangıç',10,json.dumps(course),server.stamp()))
            c.execute('INSERT INTO course_results VALUES(?,?,?,?,?,?,?)',('course','one','peer',5,5,'[]',server.stamp()))
            c.execute('INSERT INTO course_results VALUES(?,?,?,?,?,?,?)',('course','two','peer',2,5,'[]',server.stamp()))
            c.execute('INSERT INTO learning_items VALUES(?,?,?,?,?,?,?)',('quiz','peer','quiz','Fizik','Private topic','{}',server.stamp()))
            c.execute('INSERT INTO quiz_results VALUES(?,?,?,?,?,?)',('quiz','peer',4,5,'[]',server.stamp()))
            for i in range(3):
                c.execute('INSERT INTO bookings VALUES(?,?,?,?,?,?,?,?,?,?,?)',('b'+str(i),'viewer','peer',['Fizik','Kimya','Biyoloji'][i],'Example',server.stamp(),30,'Çevrim içi','completed',server.stamp(),server.stamp()))
            expected=social.public_profile(c,'peer','viewer')
            self.assertEqual(social.public_profiles(c,['peer'],'viewer'),[expected])
            self.assertNotIn('private goal',json.dumps(expected))
    def test_full_batch_profiles_match_individual_contract(self):
        with server.conn() as c:
            c.execute('INSERT INTO follows VALUES(?,?,?)',('viewer','peer',server.stamp()))
            c.execute('INSERT INTO plans VALUES(?,?)',('peer',json.dumps({'steps':[{'done':True}]})))
            c.execute('INSERT INTO social_profiles VALUES(?,?)',('peer',json.dumps({'bio':'Example bio','leaderboardOptIn':True})))
            c.execute('INSERT INTO social_profiles VALUES(?,?)',('private',json.dumps({'discoverable':False})))
            expected=[social.public_profile(c,uid,'viewer') for uid in ('viewer','peer')]
            actual=social.public_profiles(c,['viewer','peer','private'],'viewer')
            self.assertEqual(actual,expected)
            c.execute('INSERT INTO blocks VALUES(?,?)',('peer','viewer'))
            self.assertEqual(social.public_profiles(c,['peer'],'viewer'),[])
    def test_media_cache_never_bypasses_changed_privacy_or_deletion(self):
        with server.conn() as c:
            c.execute('INSERT INTO media VALUES(?,?,?,?,?,?)',('photo','peer','image','image/jpeg',b'fixture-jpeg',server.stamp()))
            c.execute('INSERT INTO social_profiles VALUES(?,?)',('peer',json.dumps({'avatarID':'photo','discoverable':True})))
        self.assertTrue(server.route('GET','/media/photo',{},self.headers)['data'])
        self.assertTrue(server.route('GET','/media/photo',{},self.headers)['data'])
        with server.conn() as c:c.execute('UPDATE social_profiles SET payload=? WHERE user_id=?',(json.dumps({'avatarID':'photo','discoverable':False}),'peer'))
        with self.assertRaises(server.APIError):server.route('GET','/media/photo',{},self.headers)
        with server.conn() as c:c.execute('DELETE FROM media WHERE id=?',('photo',))
        with self.assertRaises(server.APIError):server.route('GET','/media/photo',{},self.headers)
    def test_diagnostics_are_admin_only(self):
        with self.assertRaises(server.APIError) as error:server.route('GET','/admin/diagnostics',{},self.headers)
        self.assertEqual(error.exception.status,403)
        with server.conn() as c:c.execute("UPDATE users SET role='admin' WHERE id='viewer'")
        value=server.route('GET','/admin/diagnostics',{},self.headers)
        self.assertIn('database',value);self.assertNotIn('fixture-token',json.dumps(value))


class QueueTests(Fixture):
    def add(self,jid='job',state='queued'):
        with server.conn() as c:
            c.execute('CREATE TABLE IF NOT EXISTS fixture_effects(id TEXT PRIMARY KEY)')
            c.execute('INSERT INTO ai_jobs VALUES(?,?,?,?,?,?,?,?,?,?)',(jid,'viewer','/fixture','{}',state,'Queued',None,None,server.stamp(),server.stamp()))
    def queue(self,execute,workers=1):
        target=server.DB
        return job_queue.JobQueue(lambda:database.connect(target),execute,server.stamp,workers=workers,poll_seconds=.02,lease_seconds=3)
    def wait(self,jid,state):
        end=time.monotonic()+5
        while time.monotonic()<end:
            with server.conn() as c:r=c.execute('SELECT * FROM ai_jobs WHERE id=?',(jid,)).fetchone()
            if r['status']==state:return r
            time.sleep(.02)
        self.fail('Job did not reach '+state+': '+str(dict(r)))
    def test_queued_work_survives_restart_and_completion_is_atomic(self):
        self.add()
        def execute(c,row,p,connect):c.execute('INSERT INTO fixture_effects VALUES(?)',(row['id'],));return {'ok':True}
        q=self.queue(execute);q.start()
        try:
            self.assertEqual(json.loads(self.wait('job','succeeded')['result']),{'ok':True})
            with server.conn() as c:self.assertEqual(c.execute('SELECT COUNT(*) FROM fixture_effects').fetchone()[0],1)
        finally:q.stop()
    def test_failed_job_rolls_back_domain_writes(self):
        self.add()
        def execute(c,row,p,connect):
            c.execute('INSERT INTO fixture_effects VALUES(?)',(row['id'],));raise RuntimeError('fixture')
        q=self.queue(execute);q.start()
        try:
            self.wait('job','failed')
            with server.conn() as c:self.assertEqual(c.execute('SELECT COUNT(*) FROM fixture_effects').fetchone()[0],0)
        finally:q.stop()
    def test_expired_lease_reclaimed_live_lease_untouched(self):
        self.add('expired','running');self.add('live','running')
        with server.conn() as c:
            c.execute('INSERT INTO ai_job_leases VALUES(?,?,?,?)',('expired','old-worker',time.time()-10,1))
            c.execute('INSERT INTO ai_job_leases VALUES(?,?,?,?)',('live','healthy-worker',time.time()+60,1))
        q=self.queue(lambda *args:{'ok':True},workers=2)
        claim=q.claim();self.assertEqual(claim[0]['id'],'expired')
        with server.conn() as c:
            self.assertEqual(c.execute('SELECT owner FROM ai_job_leases WHERE job_id=?',('live',)).fetchone()[0],'healthy-worker')
            self.assertEqual(c.execute('SELECT attempts FROM ai_job_leases WHERE job_id=?',('expired',)).fetchone()[0],2)
    def test_retry_limit_and_stale_worker_fencing(self):
        self.add('exhausted','running')
        with server.conn() as c:c.execute('INSERT INTO ai_job_leases VALUES(?,?,?,?)',('exhausted','old',time.time()-1,3))
        q=self.queue(lambda *args:{});self.assertIsNone(q.claim());self.wait('exhausted','failed')
        self.add('fenced','running')
        with server.conn() as c:
            c.execute('INSERT INTO ai_job_leases VALUES(?,?,?,?)',('fenced','new-owner',time.time()+30,2))
        with self.assertRaises(job_queue.LeaseLost),server.conn() as c:
            job_queue.JobConnection(c,'fenced','old-owner').execute('INSERT INTO fixture_effects VALUES(?)',('bad',))
        with server.conn() as c:self.assertEqual(c.execute('SELECT COUNT(*) FROM fixture_effects').fetchone()[0],0)
    def test_two_instances_do_not_run_same_job(self):
        self.add();calls=[]
        def execute(c,row,p,connect):calls.append(row['id']);time.sleep(.05);return {'ok':True}
        first=self.queue(execute);second=self.queue(execute);first.start();second.start()
        try:self.wait('job','succeeded');self.assertEqual(calls,['job'])
        finally:first.stop();second.stop()


class CacheTransportTests(unittest.TestCase):
    def test_cache_is_size_and_time_bounded(self):
        c=BoundedCache(entries=2,bytes_limit=5,ttl=.01)
        c.put('a','123',3);c.put('b','456',3);self.assertIsNone(c.get('a'));self.assertEqual(c.get('b'),'456')
        time.sleep(.02);self.assertIsNone(c.get('b'));self.assertEqual(c.stats()['bytes'],0)
    def test_provider_reuses_client_and_stops_hammering_outage(self):
        calls=[]
        def respond(request):calls.append(request);return httpx.Response(503,json={'error':'fixture'})
        client=httpx.Client(transport=httpx.MockTransport(respond))
        transport=ai_transport.ProviderTransport(client)
        try:
            for _ in range(5):
                with self.assertRaises(ai_transport.ProviderFailure):transport.request({},'fixture-only-key')
            self.assertEqual(len(calls),3)
        finally:transport.close()
    def test_provider_timeout_and_oversized_response(self):
        for handler in (lambda request:httpx.Response(200,content=b'x'*200001),
                        lambda request:(_ for _ in ()).throw(httpx.ReadTimeout('fixture'))):
            transport=ai_transport.ProviderTransport(httpx.Client(transport=httpx.MockTransport(handler)))
            try:
                with self.assertRaises(ai_transport.ProviderFailure):transport.request({},'fixture-only-key')
            finally:transport.close()
    def test_gzip_negotiation(self):
        self.assertTrue(http_runtime.allows_gzip('gzip, deflate'))
        self.assertFalse(http_runtime.allows_gzip('gzip;q=0'))
        result=http_runtime.encode(200,{'data':'hello'*1000},'fixture','gzip')
        self.assertEqual(json.loads(gzip.decompress(result[2]))['data'],'hello'*1000)


class ProductionHTTPTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp=tempfile.TemporaryDirectory();cls.log=open(Path(cls.temp.name)/'server.log','w+')
        with socket.socket() as s:s.bind(('127.0.0.1',0));port=s.getsockname()[1]
        env=dict(os.environ,CLERK_ISSUER_URL='',PEERUP_ALLOW_LOCAL_TEST_AUTH='1',OPENROUTER_API_KEY='',
                 PEERUP_HTTP_WORKERS='2',PEERUP_AI_WORKERS='1',PEERUP_DB_CONNECTIONS='4')
        cls.process=subprocess.Popen([sys.executable,str(Path(server.__file__)),'--db',str(Path(cls.temp.name)/'wire.sqlite'),
                                      '--host','127.0.0.1','--port',str(port)],env=env,stdout=cls.log,stderr=cls.log)
        cls.client=httpx.Client(base_url=f'http://127.0.0.1:{port}',timeout=10)
        for _ in range(100):
            try:
                if cls.client.get('/health').status_code==200:break
            except httpx.RequestError:pass
            if cls.process.poll() is not None:
                cls.log.seek(0);raise RuntimeError(cls.log.read())
            time.sleep(.05)
        else:raise RuntimeError('Production server failed to start')
        r=cls.client.post('/auth/register',json={'email':'wire@example.invalid','password':'fixture-password','profile':PROFILE,'acceptedTerms':True})
        if r.status_code!=200:raise RuntimeError(r.text)
        cls.token=r.json()['token']
    @classmethod
    def tearDownClass(cls):
        cls.client.close();cls.process.terminate();cls.process.wait(timeout=35);cls.log.close();cls.temp.cleanup()
    def test_native_api_keepalive_and_errors(self):
        r=self.client.get('/me',headers={'Authorization':'Bearer '+self.token})
        self.assertEqual(r.status_code,200,r.text);self.assertEqual(r.json()['profile']['name'],PROFILE['name'])
        self.assertEqual(r.headers['cache-control'],'no-store');self.assertIn('x-request-id',r.headers)
        self.assertEqual(self.client.get('/ready').status_code,200)
        self.assertEqual(self.client.get('/me').status_code,401)
        self.assertEqual(self.client.post('/plans',content=b'{bad-json').status_code,400)
        self.assertEqual(self.client.post('/plans',content=b'x'*1500001).status_code,413)
        self.assertEqual(self.client.get('/health').status_code,200)
    def test_parallel_requests_and_compression(self):
        headers={'Authorization':'Bearer '+self.token,'Accept-Encoding':'gzip'}
        def get(_):return self.client.get('/me',headers=headers)
        with ThreadPoolExecutor(max_workers=4) as pool:results=list(pool.map(get,range(40)))
        self.assertTrue(all(r.status_code==200 for r in results))
        self.assertTrue(all(r.json()['userID']==results[0].json()['userID'] for r in results))


class AdmissionTests(unittest.IsolatedAsyncioTestCase):
    async def test_overload_cancellation_and_health_do_not_grow_work_queue(self):
        started=threading.Event();release=threading.Event()
        def route(*args):started.set();release.wait(3);return {'ok':True}
        api=SimpleNamespace(route=route,APIError=server.APIError,health=lambda:{'status':'ok'},allow_request=lambda *args:None)
        app=http_runtime.Application(api,workers=1,pending=1)
        async def request(path):
            messages=[]
            async def receive():return {'type':'http.request','body':b''}
            async def send(message):messages.append(message)
            await app({'type':'http','method':'GET','path':path,'headers':[]},receive,send)
            return messages[0]['status']
        first=asyncio.create_task(request('/me'))
        try:
            for _ in range(100):
                if started.is_set():break
                await asyncio.sleep(.005)
            self.assertTrue(started.is_set());self.assertEqual(await request('/me'),503)
            self.assertEqual(await request('/health'),200)
            first.cancel()
            with self.assertRaises(asyncio.CancelledError):await first
            self.assertEqual(app.busy,1);self.assertEqual(await request('/me'),503)
            release.set()
            for _ in range(100):
                if app.busy==0:break
                await asyncio.sleep(.005)
            self.assertEqual(app.busy,0);self.assertEqual(await request('/me'),200)
        finally:release.set();app.executor.shutdown(wait=True)


if __name__=='__main__':unittest.main()
