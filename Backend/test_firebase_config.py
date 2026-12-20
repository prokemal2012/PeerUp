import base64,importlib.util,json,plistlib,tempfile,unittest
from pathlib import Path
class FirebaseConfigTests(unittest.TestCase):
 def test_import_preserves_clerk_local_api_and_keeps_firebase_out_of_ios_bundle(self):
  script=Path(__file__).resolve().parents[1]/'Deployment/Firebase/configure_ios.py'
  spec=importlib.util.spec_from_file_location('firebase_config_fixture',script);module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
  with tempfile.TemporaryDirectory() as tmp:
   root=Path(tmp);(root/'PeerUp').mkdir();(root/'Deployment/Firebase').mkdir(parents=True)
   module.ROOT=root;module.__file__=str(root/'Deployment/Firebase/configure_ios.py')
   key='pk_test_'+base64.urlsafe_b64encode(b'fixture.clerk.accounts.dev$').decode().rstrip('=')
   old={'ClerkPublishableKey':key,'PeerUpAPIBaseURL':'http://fixture.local:8787','CFBundleURLTypes':[{'CFBundleURLName':'Clerk','CFBundleURLSchemes':['com.peerup.student.demo']}]}
   path=root/'PeerUp/Info.plist';path.write_bytes(plistlib.dumps(old))
   values={'BUNDLE_ID':'com.peerup.student.demo','PROJECT_ID':'peerup-fixture','GOOGLE_APP_ID':'1:123456:ios:abcdef','GCM_SENDER_ID':'123456','API_KEY':'AIzaFixtureOnly'}
   source=root/'GoogleService-Info.plist';source.write_bytes(plistlib.dumps(values))
   config=module.configure(source,'learn@example.test');new=plistlib.loads(path.read_bytes())
   self.assertEqual(new['ClerkPublishableKey'],key);self.assertEqual(new['PeerUpAPIBaseURL'],old['PeerUpAPIBaseURL']);self.assertEqual(config['projectID'],'peerup-fixture');self.assertEqual(new['CFBundleURLTypes'],old['CFBundleURLTypes']);self.assertFalse(config['phoneVerification']);self.assertFalse(config['analytics']);self.assertFalse((root/'PeerUp/FirebaseConfiguration.plist').exists());self.assertTrue((root/'Deployment/Firebase/GoogleService-Info.plist').exists())
   values['BUNDLE_ID']='another.bundle';source.write_bytes(plistlib.dumps(values))
   with self.assertRaises(ValueError):module.configure(source)
   self.assertEqual(plistlib.loads(path.read_bytes()),new)
