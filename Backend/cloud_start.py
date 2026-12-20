"""Cloud entrypoint: require Clerk and durable PostgreSQL on Cloud Run; keep the existing volume path for Railway."""
import os,sys
from pathlib import Path
from urllib.parse import urlparse

def options(env):
    issuer=env.get('CLERK_ISSUER_URL','').rstrip('/');u=urlparse(issuer)
    if u.scheme!='https' or not u.hostname or u.path or u.query or u.fragment or u.username or u.password:
        raise ValueError('Cloud deployments require CLERK_ISSUER_URL as an HTTPS origin.')
    port=int(env.get('PORT','8787'))
    if not 1<=port<=65535:raise ValueError('PORT must be between 1 and 65535.')
    if env.get('PEERUP_ALLOW_LOCAL_TEST_AUTH')=='1':raise ValueError('Local test authentication is forbidden in cloud deployments.')
    if env.get('FIREBASE_AUTH_EMULATOR_HOST'):raise ValueError('Firebase emulator credentials are forbidden in cloud deployments.')
    if env.get('K_SERVICE') or env.get('DATABASE_URL'):
        target=env.get('DATABASE_URL','')
        if not target.startswith(('postgres://','postgresql://')):raise ValueError('Cloud Run requires a durable PostgreSQL DATABASE_URL. SQLite is not supported on ephemeral storage.')
        return port,target
    mount=Path(env.get('RAILWAY_VOLUME_MOUNT_PATH','/data')).resolve()
    db=Path(env.get('PEERUP_DB_PATH',str(mount/'peerup.sqlite'))).resolve()
    if not db.is_relative_to(mount):raise ValueError('Database must be inside the persistent volume.')
    if env.get('RAILWAY_ENVIRONMENT_ID') and not env.get('RAILWAY_VOLUME_MOUNT_PATH'):
        raise ValueError('Attach a Railway volume at /data before deploying.')
    if not env.get('RAILWAY_VOLUME_MOUNT_PATH') and env.get('PEERUP_PERSISTENT_STORAGE')!='1':
        raise ValueError('Attach a persistent /data volume and set PEERUP_PERSISTENT_STORAGE=1, or configure a PostgreSQL DATABASE_URL. Do not store accounts on an ephemeral filesystem.')
    return port,db

if __name__=='__main__':
    try:port,db=options(os.environ)
    except (ValueError,TypeError) as e:raise SystemExit(str(e))
    if isinstance(db,str):
        if hasattr(os,'getuid') and os.getuid()==0:
            os.setgroups([]);os.setgid(10001);os.setuid(10001)
        os.execv(sys.executable,[sys.executable,str(Path(__file__).with_name('server.py')),'--host','0.0.0.0','--port',str(port)])
    db.parent.mkdir(parents=True,exist_ok=True)
    if hasattr(os,'getuid') and os.getuid()==0:
        os.chown(db.parent,10001,10001)
        for p in [db,Path(str(db)+'-wal'),Path(str(db)+'-shm')]:
            if p.exists():os.chown(p,10001,10001)
        os.setgroups([]);os.setgid(10001);os.setuid(10001)
    os.execv(sys.executable,[sys.executable,str(Path(__file__).with_name('server.py')),'--host','0.0.0.0','--port',str(port),'--db',str(db)])
