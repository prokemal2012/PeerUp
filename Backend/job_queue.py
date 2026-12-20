"""Database-backed AI queue: bounded workers, expiring leases, atomic completion.

Queued work survives restarts. Interrupted work is reclaimed after its lease
expires, with at most three attempts. This is not an external provider's
exactly-once billing guarantee: an interrupted provider call may be repeated.
"""
import json
import logging
import threading
import time
import uuid

log=logging.getLogger('peerup.jobs')


def schema(c):
    c.executescript('''
    CREATE TABLE IF NOT EXISTS ai_job_leases(
      job_id TEXT PRIMARY KEY REFERENCES ai_jobs(id) ON DELETE CASCADE,
      owner TEXT NOT NULL,expires REAL NOT NULL,attempts INTEGER NOT NULL);
    CREATE INDEX IF NOT EXISTS ai_jobs_dispatch ON ai_jobs(status,created,id);
    CREATE INDEX IF NOT EXISTS ai_leases_expiry ON ai_job_leases(expires);
    ''')


class LeaseLost(Exception):pass


class JobConnection:
    """Keep a job's final domain writes and its successful result in one transaction.

    Existing domain code explicitly commits its usage reservation before external
    AI calls. Later writes open a new transaction automatically. Lease ownership
    is checked inside that transaction so a stale worker cannot publish results.
    """
    def __init__(self,c,jid,owner):self.c=c;self.jid=jid;self.owner=owner
    @property
    def in_transaction(self):return self.c.in_transaction
    def check(self):
        r=self.c.execute('SELECT owner,expires FROM ai_job_leases WHERE job_id=?',(self.jid,)).fetchone()
        if not r or r['owner']!=self.owner or r['expires']<=time.time():raise LeaseLost()
    def execute(self,sql,parameters=()):
        command=sql.lstrip().split(None,1)[0].upper()
        if command in ('INSERT','UPDATE','DELETE','BEGIN'):
            if not self.c.in_transaction:
                self.c.execute('BEGIN IMMEDIATE');self.check()
                if command=='BEGIN':return self.c.execute('SELECT 1')
        return self.c.execute(sql,parameters)
    def commit(self):
        if self.in_transaction:self.check()
        self.c.commit()
    def rollback(self):self.c.rollback()


class JobQueue:
    def __init__(self,connect,execute,stamp,recover=None,workers=2,lease_seconds=90,poll_seconds=.5):
        self.connect=connect;self.execute=execute;self.stamp=stamp;self.recover=recover
        self.workers=workers;self.lease_seconds=lease_seconds;self.poll_seconds=poll_seconds
        self.stopping=threading.Event();self.wakeup=threading.Event();self.active={}
        self.lock=threading.Lock();self.threads=[];self.heartbeat=None

    def start(self):
        for i in range(self.workers):
            t=threading.Thread(target=self.work,name=f'peerup-ai-{i}',daemon=True)
            self.threads.append(t);t.start()
        self.heartbeat=threading.Thread(target=self.renew,name='peerup-ai-heartbeat',daemon=True)
        self.heartbeat.start()

    def notify(self):self.wakeup.set()

    def stop(self,timeout=8):
        self.stopping.set();self.wakeup.set();deadline=time.monotonic()+timeout
        for t in self.threads:t.join(max(0,deadline-time.monotonic()))
        if self.heartbeat:self.heartbeat.join(max(0,deadline-time.monotonic()))

    def claim(self):
        with self.connect() as c:
            # The fast empty check avoids taking SQLite's writer lock while idle.
            if not c.execute("SELECT 1 FROM ai_jobs WHERE status IN ('queued','running') LIMIT 1").fetchone():return None
            c.execute('BEGIN IMMEDIATE');now=time.time()
            stale=c.execute("SELECT j.*,COALESCE(l.attempts,0) AS attempts FROM ai_jobs j LEFT JOIN ai_job_leases l ON l.job_id=j.id WHERE j.status='running' AND (l.job_id IS NULL OR l.expires<=?)",(now,)).fetchall()
            for r in stale:
                status='failed' if r['attempts']>=3 else 'queued'
                c.execute('UPDATE ai_jobs SET status=?,error=?,updated=? WHERE id=?',
                          (status,'İşlem kesintiler nedeniyle tamamlanamadı. Yeniden deneyebilirsin.' if status=='failed' else None,self.stamp(),r['id']))
                if self.recover:self.recover(c,r['user_id'])
            active=c.execute("SELECT COUNT(*) FROM ai_jobs j JOIN ai_job_leases l ON j.id=l.job_id WHERE j.status='running' AND l.expires>?",(now,)).fetchone()[0]
            if active>=self.workers:return None
            row=c.execute("SELECT * FROM ai_jobs WHERE status='queued' ORDER BY created,id LIMIT 1").fetchone()
            if not row:return None
            owner=uuid.uuid4().hex
            c.execute('INSERT INTO ai_job_leases VALUES(?,?,?,1) ON CONFLICT(job_id) DO UPDATE SET owner=excluded.owner,expires=excluded.expires,attempts=ai_job_leases.attempts+1',
                      (row['id'],owner,now+self.lease_seconds))
            c.execute("UPDATE ai_jobs SET status='running',phase='Pip konunu hazırlıyor…',updated=? WHERE id=?",(self.stamp(),row['id']))
            return dict(row),owner

    def renew(self):
        while not self.stopping.wait(max(.05,self.lease_seconds/3)):
            with self.lock:active=list(self.active.items())
            if not active:continue
            try:
                with self.connect() as c:
                    c.execute('BEGIN IMMEDIATE')
                    for jid,owner in active:
                        c.execute('UPDATE ai_job_leases SET expires=? WHERE job_id=? AND owner=?',
                                  (time.time()+self.lease_seconds,jid,owner))
            except Exception as e:log.warning('lease_renewal_failed type=%s',type(e).__name__)

    def work(self):
        idle_delay=self.poll_seconds
        while not self.stopping.is_set():
            try:claim=self.claim()
            except Exception as e:
                log.warning('queue_claim_failed type=%s',type(e).__name__);claim=None
            if not claim:
                self.wakeup.wait(idle_delay);self.wakeup.clear()
                idle_delay=min(5,idle_delay*2);continue
            idle_delay=self.poll_seconds
            self.wakeup.set()
            row,owner=claim;jid=row['id']
            with self.lock:self.active[jid]=owner
            try:
                with self.connect() as c:
                    guarded=JobConnection(c,jid,owner)
                    result=self.execute(guarded,row,json.loads(row['payload']),self.connect)
                    if not guarded.in_transaction:guarded.execute('BEGIN IMMEDIATE')
                    guarded.check()
                    c.execute("UPDATE ai_jobs SET status='succeeded',phase='Hazır',result=?,error=NULL,updated=? WHERE id=?",
                              (json.dumps(result),self.stamp(),jid))
                    c.execute('DELETE FROM ai_job_leases WHERE job_id=? AND owner=?',(jid,owner))
                    c.commit()
            except LeaseLost:pass
            except Exception as e:
                message=getattr(e,'message','AI işlemi tamamlanamadı. Yeniden deneyebilirsin.')
                try:
                    with self.connect() as c:
                        c.execute('BEGIN IMMEDIATE')
                        lease=c.execute('SELECT owner FROM ai_job_leases WHERE job_id=?',(jid,)).fetchone()
                        if lease and lease[0]==owner:
                            c.execute("UPDATE ai_jobs SET status='failed',error=?,updated=? WHERE id=?",(message,self.stamp(),jid))
                            c.execute('DELETE FROM ai_job_leases WHERE job_id=?',(jid,))
                except Exception as failure:log.warning('queue_finish_failed type=%s',type(failure).__name__)
            finally:
                with self.lock:self.active.pop(jid,None)
