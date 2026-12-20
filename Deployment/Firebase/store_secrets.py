#!/usr/bin/env python3
"""Owner-run: hidden prompts -> Google Secret Manager stdin, never command arguments."""
import getpass,json,subprocess,urllib.parse
from pathlib import Path
folder=Path(__file__).resolve().parent
config=json.loads((folder/'config.json').read_text());project=config['projectID']
def store(name,value):
 if not value:raise SystemExit('Empty value; nothing was stored for '+name)
 exists=subprocess.run(['gcloud','secrets','describe',name,'--project',project],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode==0
 if not exists:subprocess.run(['gcloud','secrets','create',name,'--project',project,'--replication-policy','automatic'],check=True)
 subprocess.run(['gcloud','secrets','versions','add',name,'--project',project,'--data-file=-'],input=value.encode(),check=True)
password=getpass.getpass('Cloud SQL password for the peerup database user: ')
connection=project+':'+config['region']+':'+config['sqlInstance']
url='postgresql://peerup:'+urllib.parse.quote(password,safe='')+'@/peerup?host='+urllib.parse.quote('/cloudsql/'+connection,safe='')
store('peerup-database-url',url)
store('peerup-openrouter-api-key',getpass.getpass('Existing OpenRouter API key: '))
print('Stored two secret versions in Secret Manager. Email delivery is managed by Clerk. No secret files were written.')
