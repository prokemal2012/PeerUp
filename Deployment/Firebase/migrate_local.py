#!/usr/bin/env python3
"""Owner-run migration with a temporary Cloud SQL proxy and hidden password."""
import getpass,json,os,socket,subprocess,sys,time,urllib.parse
from pathlib import Path
folder=Path(__file__).resolve().parent;root=folder.parents[1]
sys.path.insert(0,str(root/'Backend'))
from migrate_postgres import migrate
config=json.loads((folder/'config.json').read_text());connection=config['projectID']+':'+config['region']+':'+config['sqlInstance']
# A dedicated port; never stop or replace another listener.
port=55432
with socket.socket() as probe:
 if probe.connect_ex(('127.0.0.1',port))==0:raise SystemExit('Port 55432 is occupied; nothing was stopped.')
listener=subprocess.run(['lsof','-nP','-t','-iTCP:8787','-sTCP:LISTEN'],capture_output=True,text=True)
if listener.stdout.strip():raise SystemExit('Stop the old local backend first to prevent writes during migration. No process was stopped.')
password=getpass.getpass('Cloud SQL peerup user password: ')
process=subprocess.Popen(['cloud-sql-proxy','--address','127.0.0.1','--port',str(port),connection],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
try:
 deadline=time.monotonic()+30
 while time.monotonic()<deadline:
  if process.poll() is not None:raise RuntimeError('Cloud SQL proxy failed. Check your ADC login and Cloud SQL access.')
  with socket.socket() as probe:
   if probe.connect_ex(('127.0.0.1',port))==0:break
  time.sleep(.2)
 else:raise RuntimeError('Cloud SQL proxy did not start in time.')
 target='postgresql://peerup:'+urllib.parse.quote(password,safe='')+'@127.0.0.1:'+str(port)+'/peerup'
 print('Verified table counts:',migrate(root/'Backend/data/peerup.sqlite',target))
finally:
 process.terminate()
 try:process.wait(timeout=10)
 except subprocess.TimeoutExpired:process.kill();process.wait()
