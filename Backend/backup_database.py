"""Make an online, consistent SQLite backup without stopping or resetting accounts.

For PostgreSQL, use pg_dump/provider snapshots instead. Never copy a live SQLite
file with shutil: its committed records may still be in the WAL.
"""
import argparse
from contextlib import closing
from datetime import datetime,timezone
import os
from pathlib import Path
import sqlite3
import tempfile


def backup(source,directory):
    source=Path(source).resolve();directory=Path(directory).resolve()
    if not source.is_file():raise ValueError('Database does not exist')
    directory.mkdir(parents=True,exist_ok=True,mode=0o700)
    destination=directory/('PeerUp-'+datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')+'.sqlite')
    fd,temporary=tempfile.mkstemp(prefix='.backup-',dir=directory);os.close(fd)
    try:
        with closing(sqlite3.connect(source.as_uri()+'?mode=ro',uri=True)) as src,closing(sqlite3.connect(temporary)) as dst:
            src.backup(dst,pages=128,sleep=.01)
            dst.commit()
            if dst.execute('PRAGMA quick_check').fetchone()[0]!='ok':raise RuntimeError('Backup integrity check failed')
        os.chmod(temporary,0o600);os.replace(temporary,destination)
        return destination
    finally:
        if Path(temporary).exists():Path(temporary).unlink()

if __name__=='__main__':
    p=argparse.ArgumentParser()
    p.add_argument('--db',default=str(Path(__file__).parent/'data/peerup.sqlite'))
    p.add_argument('--directory',default=str(Path(__file__).resolve().parents[2]/'PeerUp-Private-Backups'))
    args=p.parse_args();print(backup(args.db,args.directory))
