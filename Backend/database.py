"""SQLite locally; durable PostgreSQL for the Firebase/Cloud Run deployment.

The small adapter preserves the application's bound SQL parameters and sqlite.Row
contract. Cloud transactions use a database advisory lock for BEGIN IMMEDIATE.
"""
import atexit, os, re, sqlite3, threading, time
from contextlib import contextmanager

_ORDERED={'messages','direct_messages','conversations','calls','learning_items','learning_courses','focus_sessions'}
_REPLACE={'social_profiles':('user_id',['payload']),'goals':('user_id',['target']),'plans':('user_id',['payload'])}

def is_postgres(target):return str(target).startswith(('postgres://','postgresql://'))

class Row(dict):
    def __getitem__(self,key):return list(self.values())[key] if isinstance(key,int) else super().__getitem__(key)

class Cursor:
    def __init__(self,cursor):self.cursor=cursor
    def _row(self,value):return None if value is None else Row(zip([c.name for c in self.cursor.description],value))
    def fetchone(self):return self._row(self.cursor.fetchone())
    def fetchall(self):return [self._row(r) for r in self.cursor.fetchall()]
    def __iter__(self):return (self._row(r) for r in self.cursor)
    @property
    def rowcount(self):return self.cursor.rowcount

class Postgres:
    def __init__(self,target):
        import psycopg
        self.raw=psycopg.connect(target,autocommit=True,connect_timeout=5,client_encoding="UTF8")
        self.raw.execute("SET statement_timeout = '15s'")
        self.raw.execute("SET idle_in_transaction_session_timeout = '30s'")
        self.columns={}
    @property
    def in_transaction(self):
        from psycopg.pq import TransactionStatus
        return self.raw.info.transaction_status!=TransactionStatus.IDLE
    def execute(self,sql,parameters=()):
        import psycopg
        if sql.strip().upper().startswith('PRAGMA'):return self.raw.execute('SELECT 1 WHERE false')
        if sql.strip().upper()=='BEGIN IMMEDIATE':
            self.raw.execute('BEGIN')
            return Cursor(self.raw.execute('SELECT pg_advisory_xact_lock(78787001)'))
        statement=sql
        create=re.match(r'\s*CREATE TABLE IF NOT EXISTS (\w+)\s*\(',statement,re.I)
        if create and create[1] in _ORDERED:
            statement=statement[:create.end()]+'rowid BIGSERIAL UNIQUE,'+statement[create.end():]
        statement=re.sub(r'\bBLOB\b','BYTEA',statement,flags=re.I)
        statement=statement.replace('REAL NOT NULL','DOUBLE PRECISION NOT NULL')
        statement=re.sub(r'\s+COLLATE NOCASE','',statement,flags=re.I)
        ignore=bool(re.search(r'INSERT OR IGNORE',statement,re.I))
        replace=bool(re.search(r'INSERT OR REPLACE',statement,re.I))
        statement=re.sub(r'INSERT OR (?:IGNORE|REPLACE)','INSERT',statement,flags=re.I)
        insert=re.match(r'\s*INSERT INTO (\w+)\s+VALUES',statement,re.I)
        if insert and insert[1] in _ORDERED:
            table=insert[1]
            if table not in self.columns:
                self.columns[table]=[r[0] for r in self.raw.execute("SELECT column_name FROM information_schema.columns WHERE table_schema=current_schema() AND table_name=%s AND column_name<>'rowid' ORDER BY ordinal_position",(table,)).fetchall()]
            cols=','.join(self.columns[table]);statement=statement[:insert.start()]+re.sub(r'\s+VALUES$',f' ({cols}) VALUES',insert[0],flags=re.I)+statement[insert.end():]
        if ignore:statement+=' ON CONFLICT DO NOTHING'
        if replace:
            table=re.search(r'INSERT INTO (\w+)',statement,re.I)[1]
            if table not in _REPLACE:raise ValueError('Unsupported replace table')
            key,columns=_REPLACE[table]
            statement+=' ON CONFLICT('+key+') DO UPDATE SET '+','.join(f'{c}=excluded.{c}' for c in columns)
        # Current application SQL never uses question marks in string literals.
        statement=statement.replace('%','%%').replace('?','%s') if parameters else statement
        try:return Cursor(self.raw.execute(statement,parameters or None))
        except psycopg.IntegrityError as e:raise sqlite3.IntegrityError('Database constraint failed') from e
    def executescript(self,sql):
        for statement in sql.split(';'):
            if statement.strip():self.execute(statement)
    def commit(self):self.raw.commit()
    def rollback(self):self.raw.rollback()
    def close(self):self.raw.close()

class PoolBusy(Exception):
    """The bounded pool is occupied; the HTTP layer returns retryable 503."""


def open_connection(target):
    if is_postgres(target):return Postgres(target)
    c=sqlite3.connect(target,timeout=3,isolation_level=None,check_same_thread=False,cached_statements=64)
    c.row_factory=sqlite3.Row
    c.execute('PRAGMA foreign_keys=ON')
    c.execute('PRAGMA busy_timeout=3000')
    c.execute('PRAGMA cache_size=-512')
    # Keep FULL durability: a fast response must not weaken committed writes.
    c.execute('PRAGMA synchronous=FULL')
    return c


class ConnectionPool:
    """Exclusive connection leases, lazy creation, bounded waits and idle recycling.

    A connection is never shared by simultaneous requests. Database transactions
    are always finished before returning a lease to another caller.
    """
    def __init__(self,target,maximum=12,timeout=2.0,idle_seconds=60):
        self.target=target;self.maximum=maximum;self.timeout=timeout;self.idle_seconds=idle_seconds
        self.condition=threading.Condition();self.idle=[];self.total=0;self.closed=False
        self.created=0;self.reused=0;self.wait_timeouts=0

    def acquire(self):
        deadline=time.monotonic()+self.timeout
        while True:
            with self.condition:
                if self.closed:raise PoolBusy('Pool is shutting down')
                if self.idle:
                    c,returned=self.idle.pop()
                    if time.monotonic()-returned<self.idle_seconds:
                        self.reused+=1;return c
                    c.close();self.total-=1
                if self.total<self.maximum:
                    self.total+=1;break
                remaining=deadline-time.monotonic()
                if remaining<=0:
                    self.wait_timeouts+=1;raise PoolBusy('Connection pool occupied')
                self.condition.wait(remaining)
        try:
            c=open_connection(self.target)
            with self.condition:self.created+=1
            return c
        except BaseException:
            with self.condition:self.total-=1;self.condition.notify()
            raise

    def release(self,c,discard=False):
        with self.condition:
            if self.closed or discard:
                try:c.close()
                finally:self.total-=1
            else:self.idle.append((c,time.monotonic()))
            self.condition.notify()

    def close(self):
        with self.condition:
            self.closed=True
            for c,_ in self.idle:c.close()
            self.total-=len(self.idle);self.idle=[];self.condition.notify_all()

    def stats(self):
        with self.condition:
            return dict(connections=self.total,idle=len(self.idle),limit=self.maximum,
                        created=self.created,reused=self.reused,waitTimeouts=self.wait_timeouts)


_pools={}
_pool_lock=threading.Lock()

def pool_for(target):
    # A process owns its connections. Never reuse a pool inherited across a fork.
    key=(os.getpid(),str(target))
    with _pool_lock:
        if key not in _pools:
            maximum=int(os.environ.get('PEERUP_DB_CONNECTIONS','6'))
            if not 2<=maximum<=64:raise ValueError('PEERUP_DB_CONNECTIONS must be 2–64')
            _pools[key]=ConnectionPool(str(target),maximum=maximum)
        return _pools[key]

def close_pools():
    with _pool_lock:
        for pool in _pools.values():pool.close()
        _pools.clear()

def stats(target):return pool_for(target).stats()

atexit.register(close_pools)

@contextmanager
def connect(target):
    pool=pool_for(target);c=pool.acquire();discard=False
    try:
        yield c
        if c.in_transaction:c.commit()
    except BaseException:
        try:
            if c.in_transaction:c.rollback()
        except Exception:discard=True
        # Discard broken PostgreSQL transports; never retry an ambiguous write.
        if isinstance(c,Postgres) and c.raw.closed:discard=True
        raise
    finally:pool.release(c,discard)
