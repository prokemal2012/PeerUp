#!/usr/bin/env python3
"""Configure Firebase hosting/database metadata and the native API without replacing Clerk."""
import argparse,base64,json,plistlib,re,tempfile,urllib.request
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def configure(source,sender=None,api_url=None):
 values=plistlib.loads(Path(source).expanduser().read_bytes())
 info_path=ROOT/'PeerUp/Info.plist';info=plistlib.loads(info_path.read_bytes())
 if values.get('BUNDLE_ID')!='com.peerup.student.demo':raise ValueError('Register the existing iOS bundle ID com.peerup.student.demo. No app/bundle migration is performed.')
 if not re.fullmatch(r'[a-z][a-z0-9-]{4,28}[a-z0-9]',values.get('PROJECT_ID','')):raise ValueError('A genuine Firebase Project ID is required.')
 if not re.fullmatch(r'1:[0-9]+:ios:[a-fA-F0-9]+',values.get('GOOGLE_APP_ID','')) or not values.get('API_KEY','').startswith('AIza'):raise ValueError('Download a real GoogleService-Info.plist from your registered Firebase iOS app.')
 if values.get('GCM_SENDER_ID')!=values['GOOGLE_APP_ID'].split(':')[1]:raise ValueError('Firebase sender ID does not match the iOS App ID.')
 if sender and not re.fullmatch(r'[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+',sender):raise ValueError('Use a verified sender such as learn@mail.yourdomain.com.')
 key=info['ClerkPublishableKey'][8:];issuer='https://'+base64.urlsafe_b64decode(key+'='*((4-len(key)%4)%4)).decode().rstrip('$')
 if api_url:
  if not re.fullmatch(r'https://[A-Za-z0-9.-]+',api_url.rstrip('/')):raise ValueError('Use an HTTPS backend origin, without a path.')
  with urllib.request.urlopen(api_url.rstrip('/')+'/health',timeout=15) as reply:health=json.load(reply)
  if health.get('status')!='ok' or health.get('auth')!='clerk' or health.get('clerkIssuer')!=issuer:raise ValueError('Backend health/Clerk issuer mismatch. The existing API URL was preserved.')
  info['PeerUpAPIBaseURL']=api_url.rstrip('/')
 types=[t for t in info.get('CFBundleURLTypes',[]) if t.get('CFBundleURLName')!='PeerUp Firebase verification']
 info['CFBundleURLTypes']=types
 # Hosting/database use the server's service identity. No Firebase mobile SDK,
 # phone callback or Firebase credential needs to ship in the iOS application.
 (Path(__file__).parent/'GoogleService-Info.plist').write_bytes(plistlib.dumps(values,sort_keys=False))
 info_path.write_bytes(plistlib.dumps(info,sort_keys=False))
 config_path=Path(__file__).with_name('config.json')
 config=json.loads(config_path.read_text()) if config_path.exists() else {}
 config.update(projectID=values['PROJECT_ID'],region='europe-west1',service='peerup-api',sqlInstance='peerup-db',clerkIssuer=issuer,emailProvider='clerk',phoneVerification=False,analytics=False)
 if sender:config['resendFrom']=sender
 config_path.write_text(json.dumps(config,indent=2)+'\n')
 return config
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('google_plist');p.add_argument('--sender');p.add_argument('--api-url');args=p.parse_args()
 try:config=configure(args.google_plist,args.sender,args.api_url)
 except Exception as e:raise SystemExit(str(e))
 print('Configured Firebase project:',config['projectID']);print('Clerk and existing account records are preserved. Build PeerUp.xcodeproj again.')
 if not args.api_url:print('Backend URL is unchanged until the deployed HTTPS /health endpoint has been verified.')
