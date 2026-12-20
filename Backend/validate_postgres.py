"""Run API contracts against a disposable local PostgreSQL cluster, never real data.

Requires PostgreSQL's initdb and pg_ctl. There is no remote/database URL option:
the script creates its own temporary cluster, binds localhost and destroys it.
"""
import argparse
import getpass
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import uuid

import psycopg
import database
import server


def main():
    p=argparse.ArgumentParser();p.add_argument('--bin',default='/opt/homebrew/opt/postgresql@14/bin');p.add_argument('--tests',nargs='+')
    args=p.parse_args();bin=Path(args.bin)
    if not (bin/'initdb').is_file():raise SystemExit('Install PostgreSQL and provide its binary directory with --bin.')
    with tempfile.TemporaryDirectory(prefix='peerup-pg-check-') as tmp:
        data=Path(tmp)/'data';log=Path(tmp)/'postgres.log'
        with socket.socket() as s:s.bind(('127.0.0.1',0));port=s.getsockname()[1]
        subprocess.run([str(bin/'initdb'),'-D',str(data),'-A','trust','--no-locale','--encoding=UTF8'],check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        subprocess.run([str(bin/'pg_ctl'),'-D',str(data),'-l',str(log),'-o',f'-h 127.0.0.1 -p {port} -k {tmp}','-w','start'],check=True,stdout=subprocess.DEVNULL)
        target=f'postgresql://{getpass.getuser()}@127.0.0.1:{port}/postgres'
        original=server.init_db
        def initialize(_path):
            server.learning.stop_workers();database.close_pools()
            schema='fixture_'+uuid.uuid4().hex
            with psycopg.connect(target,autocommit=True) as c:c.execute('CREATE SCHEMA '+schema)
            original(target+'?options=-csearch_path%3D'+schema)
        try:
            modules=['test_server','test_social','test_messaging','test_learning','test_courses','test_teaching',
                     'test_educators','test_clerk','test_verification','test_infrastructure.BatchPrivacyTests','test_infrastructure.QueueTests']
            if args.tests:modules=args.tests
            with patch.object(server,'init_db',initialize):
                # Fixture classes imported under aliases are discovered again by
                # unittest. Run each test once, so consecutive duplicate classes
                # cannot accidentally share a database between repeated runs.
                def flatten(suite):
                    for item in suite:
                        if isinstance(item,unittest.TestSuite):yield from flatten(item)
                        else:yield item
                unique={test.id():test for test in flatten(unittest.defaultTestLoader.loadTestsFromNames(modules))}
                result=unittest.TextTestRunner(verbosity=1).run(unittest.TestSuite(unique.values()))
            return 0 if result.wasSuccessful() else 1
        finally:
            server.learning.stop_workers();database.close_pools()
            subprocess.run([str(bin/'pg_ctl'),'-D',str(data),'-m','fast','-w','stop'],check=True,stdout=subprocess.DEVNULL)


if __name__=='__main__':raise SystemExit(main())
