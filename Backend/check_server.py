import json,os,sys,urllib.request,hashlib
from pathlib import Path
try:
    with urllib.request.urlopen('http://127.0.0.1:'+str(int(sys.argv[1]))+'/health',timeout=1) as response:
        value=json.load(response)
    if value.get('service')!='PeerUp API' or value.get('status')!='ok': sys.exit(1)
    expectedFingerprint=hashlib.sha256(b''.join(Path(__file__).with_name(n).read_bytes() for n in ('server.py','social.py','learning.py','clerk_auth.py','educators.py','recaps.py','database.py','verification.py','http_runtime.py','runtime_support.py','job_queue.py','ai_transport.py','course_checkpoints.py'))).hexdigest()
    if value.get('apiVersion')!='pip-interactions-2' or value.get('apiFingerprint')!=expectedFingerprint:sys.exit(2)
    if value.get('aiModel')!=os.environ.get('OPENROUTER_MODEL','nvidia/nemotron-3.5-super-vl:free'):sys.exit(2)
    if os.environ.get('OPENROUTER_API_KEY') and not value.get('aiConfigured'):sys.exit(2)
    if (os.environ.get('FIREBASE_PHONE_ENABLED')=='1' and bool(os.environ.get('FIREBASE_PROJECT_ID')))!=value.get('phoneConfigured',False):sys.exit(2)
    expected='clerk' if os.environ.get('CLERK_ISSUER_URL') else 'local'
    if value.get('auth','local')!=expected: sys.exit(2)
    if expected=='clerk' and value.get('clerkIssuer')!=os.environ.get('CLERK_ISSUER_URL','').rstrip('/'): sys.exit(2)
    if os.environ.get('PEERUP_HOST')=='0.0.0.0' and value.get('listenHost') not in ('0.0.0.0','::'):sys.exit(2)
    sys.exit(0)
except Exception: sys.exit(1)
