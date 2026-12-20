#!/usr/bin/env python3
"""Explicit owner-run one-time copy: SQLite snapshot -> EMPTY PostgreSQL.

Never resets a destination, never writes to the SQLite source, and keeps row IDs
used for stable message pagination. Credentials are read from an environment var.
"""
import argparse,os,sqlite3,tempfile
from pathlib import Path
import database,server

def migrate(source,target):
 if not database.is_postgres(target):raise ValueError('A PostgreSQL target is required.')
 source=Path(source).expanduser().resolve(strict=True)
 with tempfile.TemporaryDirectory() as tmp:
  snapshot=Path(tmp)/'snapshot.sqlite'
  with sqlite3.connect(source.as_uri()+'?mode=ro',uri=True) as original,sqlite3.connect(snapshot) as copy:original.backup(copy)
  old=sqlite3.connect(snapshot);old.row_factory=sqlite3.Row
  tables=[r[0] for r in old.execute("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'")]
  remaining=set(tables);ordered=[]
  while remaining:
   available=[t for t in remaining if not ({r[2] for r in old.execute('PRAGMA foreign_key_list('+t+')')} & remaining)]
   if not available:raise ValueError('Foreign key cycle; manual migration required.')
   ordered.extend(sorted(available));remaining.difference_update(available)
  server.init_db(target);counts={}
  with database.connect(target) as dest:
   dest.execute('BEGIN IMMEDIATE')
   destination=[r[0] for r in dest.execute("SELECT table_name FROM information_schema.tables WHERE table_schema=current_schema() AND table_type='BASE TABLE'")]
   if set(tables)-set(destination):raise ValueError('Unknown source tables; migration stopped.')
   for table in destination:
    if dest.execute('SELECT COUNT(*) FROM '+table).fetchone()[0]:raise ValueError('Destination is not empty. No account records were changed.')
   for table in ordered:
    columns=[r[1] for r in old.execute('PRAGMA table_info('+table+')')]
    if table in database._ORDERED:columns=['rowid']+columns
    rows=old.execute('SELECT '+','.join(columns)+' FROM '+table).fetchall()
    for row in rows:dest.execute('INSERT INTO '+table+' ('+','.join(columns)+') VALUES('+','.join('?' for _ in columns)+')',tuple(row))
    count=dest.execute('SELECT COUNT(*) FROM '+table).fetchone()[0]
    if count!=len(rows):raise ValueError('Count mismatch; migration rolled back.')
    counts[table]=count
    if table in database._ORDERED:dest.execute("SELECT setval(pg_get_serial_sequence(?, 'rowid'),COALESCE((SELECT MAX(rowid) FROM "+table+"),0)+1,false)",(table,))
   dest.commit()
  old.close()
 return counts
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--source',required=True);p.add_argument('--target-env',default='PEERUP_MIGRATION_DATABASE_URL');a=p.parse_args()
 try:counts=migrate(a.source,os.environ.get(a.target_env,''))
 except Exception as e:raise SystemExit(str(e))
 print('Migration committed. Counts only:',counts)
