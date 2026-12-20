#!/usr/bin/env python3
"""Deploy the maintained backend after the owner creates/configures the project.

Uses Cloud SQL for all records and uploaded media. One always-allocated instance
keeps the existing background AI jobs alive between polling requests.
"""
import json,os,subprocess,tempfile,shutil
from pathlib import Path
folder=Path(__file__).resolve().parent;root=folder.parents[1]
config=json.loads((folder/'config.json').read_text())
firebase_cli=shutil.which('firebase') or str(folder/'.tools/node_modules/.bin/firebase')
if not Path(firebase_cli).is_file():raise SystemExit('Install Firebase CLI: npm install --prefix Deployment/Firebase/.tools firebase-tools')
project=config['projectID'];region=config['region'];service=config['service']
if region!='europe-west1' or service!='peerup-api':raise SystemExit('Update firebase.json and the setup guide before changing deployment region/service.')
account='peerup-api@'+project+'.iam.gserviceaccount.com'
connection=project+':'+region+':'+config['sqlInstance']
for secret in ['peerup-database-url','peerup-openrouter-api-key']:
 subprocess.run(['gcloud','secrets','describe',secret,'--project',project],check=True,stdout=subprocess.DEVNULL)
env={'FIREBASE_PROJECT_ID':project,'FIREBASE_PHONE_ENABLED':'0','CLERK_ISSUER_URL':config['clerkIssuer'],'OPENROUTER_MODEL':'nvidia/nemotron-3.5-super-vl:free'}
if config.get('clerkAuthorizedParties'):env['CLERK_AUTHORIZED_PARTIES']=config['clerkAuthorizedParties']
secrets='DATABASE_URL=peerup-database-url:latest,OPENROUTER_API_KEY=peerup-openrouter-api-key:latest'
with tempfile.TemporaryDirectory(prefix='peerup-cloud-source-') as staging, tempfile.NamedTemporaryFile(mode='w',suffix='.json') as file:
 for name in ['server.py','social.py','clerk_auth.py','learning.py','educators.py','verification.py','database.py','cloud_start.py','http_runtime.py','runtime_support.py','job_queue.py','ai_transport.py','requirements.txt','requirements.lock.txt','Dockerfile']:
  shutil.copyfile(root/'Backend'/name,Path(staging)/name)
 json.dump(env,file);file.flush()
 subprocess.run(['gcloud','run','deploy',service,'--project',project,'--region',region,'--source',staging,'--service-account',account,'--build-service-account','projects/'+project+'/serviceAccounts/peerup-build@'+project+'.iam.gserviceaccount.com','--allow-unauthenticated','--add-cloudsql-instances',connection,'--set-secrets',secrets,'--env-vars-file',file.name,'--min-instances','1','--max-instances','1','--concurrency','16','--cpu','1','--memory','1Gi','--no-cpu-throttling','--timeout','60','--quiet'],check=True)
subprocess.run([firebase_cli,'deploy','--only','hosting','--project',project,'--config',str(folder/'firebase.json')],cwd=folder,check=True)
print('Backend origin: https://'+project+'.web.app')
print('Now verify /health, migrate existing accounts if needed, and run configure_ios.py again with --api-url. Email codes are sent and verified by Clerk; keep Delivered by Clerk enabled.')
