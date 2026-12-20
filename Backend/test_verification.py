import base64,hashlib,hmac,json,os,secrets,time,unittest,urllib.request,urllib.error
from unittest.mock import patch
import server,verification,test_server

class VerificationTests(unittest.TestCase):
 setUpClass=classmethod(test_server.APIIntegrationTests.setUpClass.__func__);tearDownClass=classmethod(test_server.APIIntegrationTests.tearDownClass.__func__)
 request=test_server.APIIntegrationTests.request;register=test_server.APIIntegrationTests.register
 def setUp(self):
  test_server.APIIntegrationTests.setUp(self)
  env=patch.dict(os.environ,{'FIREBASE_PROJECT_ID':'fixture-project','FIREBASE_PHONE_ENABLED':'1'});env.start();self.addCleanup(env.stop)
 def proof(self,**changes):
  value={'idToken':'a-firebase-token','consent':True};value.update(changes);return value
 def test_verification_requires_a_peerup_session_and_stays_private(self):
  s,_=self.request('GET','/me/verification');self.assertEqual(s,401)
  with patch.dict(os.environ,{'FIREBASE_PROJECT_ID':'fixture-project'}),patch.object(verification,'verify_firebase_token',return_value=('fixture-uid','+905551234567')):
   s,result=self.request('POST','/me/verification/phone',self.proof(),self.student);self.assertEqual(s,200,result);self.assertTrue(result['phoneVerified']);self.assertEqual(result['phoneMasked'],'•••• 4567');self.assertNotIn('firebase_uid',result)
   s,other=self.request('GET','/me/verification',auth=self.stranger);self.assertFalse(other['phoneVerified'])
   _,public=self.request('GET','/profiles/'+self.student['data']['userID'],auth=self.stranger);self.assertNotIn('phone',json.dumps(public))
   _,export=self.request('GET','/me/export',auth=self.student);self.assertEqual(export['verification']['phone'],'+905551234567')
   self.request('DELETE','/me',auth=self.student)
   with server.conn() as c:self.assertIsNone(c.execute('SELECT 1 FROM verified_phones WHERE user_id=?',(self.student['data']['userID'],)).fetchone());self.assertIsNotNone(c.execute('SELECT 1 FROM firebase_deletions WHERE firebase_uid=?',('fixture-uid',)).fetchone())
 def test_phone_ownership_cannot_move_to_another_account(self):
  with patch.object(verification,'verify_firebase_token',return_value=('same-fixture-uid','+905551234568')):
   for account,expected in [(self.student,200),(self.student,200),(self.stranger,409)]:
    s,_=self.request('POST','/me/verification/phone',self.proof(),account);self.assertEqual(s,expected)
 def test_consent_rate_limits_and_missing_configuration_fail_closed(self):
  s,_=self.request('POST','/me/verification/phone',self.proof(consent=False),self.student);self.assertEqual(s,422)
  with patch.dict(os.environ,{'FIREBASE_PROJECT_ID':''}):
   s,_=self.request('POST','/me/verification/phone',self.proof(),self.student);self.assertEqual(s,503)
  with patch.object(verification,'verify_firebase_token',side_effect=server.APIError(401,'Invalid')):
   for _ in range(10):s,_=self.request('POST','/me/verification/phone',self.proof(),self.student);self.assertEqual(s,401)
   s,_=self.request('POST','/me/verification/phone',self.proof(),self.student);self.assertEqual(s,429)
 def test_hosting_project_does_not_enable_phone_or_record_an_attempt(self):
  with server.conn() as c:before=c.execute('SELECT COUNT(*) FROM verification_attempts').fetchone()[0]
  with patch.dict(os.environ,{'FIREBASE_PROJECT_ID':'hosting-fixture','FIREBASE_PHONE_ENABLED':'0'}),patch.object(verification,'verify_firebase_token') as sdk:
   _,result=self.request('GET','/me/verification',auth=self.student);self.assertFalse(result['phoneAvailable'])
   status,_=self.request('POST','/me/verification/phone',self.proof(),self.student);self.assertEqual(status,503);sdk.assert_not_called()
   with server.conn() as c:self.assertEqual(c.execute('SELECT COUNT(*) FROM verification_attempts').fetchone()[0],before)
 def test_phone_claims_require_a_recent_sms_provider_proof(self):
  claims={'uid':'fixture-uid','phone_number':'+905551234569','auth_time':time.time(),'firebase':{'sign_in_provider':'phone'}}
  with patch.dict(os.environ,{'FIREBASE_PROJECT_ID':'fixture-project'}),patch.object(verification,'_firebase',object()):
   from firebase_admin import auth
   with patch.object(auth,'verify_id_token',return_value=claims) as verify:
    self.assertEqual(verification.verify_firebase_token('valid-token'),('fixture-uid','+905551234569'));self.assertTrue(verify.call_args.kwargs['check_revoked'])
   for delta in [{'auth_time':time.time()-601},{'auth_time':time.time()+60},{'firebase':{'sign_in_provider':'custom'}},{'phone_number':'5551234569'}]:
    with patch.object(auth,'verify_id_token',return_value=dict(claims,**delta)),self.assertRaises(server.APIError):verification.verify_firebase_token('bad-token')
   with patch.object(auth,'verify_id_token',side_effect=ValueError('bad signature')),self.assertRaises(server.APIError):verification.verify_firebase_token('forged-token')

class EmailDeliveryTests(unittest.TestCase):
 @classmethod
 def setUpClass(cls):
  import tempfile
  from pathlib import Path
  cls.temp=tempfile.TemporaryDirectory();server.init_db(Path(cls.temp.name)/'email.sqlite')
 @classmethod
 def tearDownClass(cls):cls.temp.cleanup()
 def setUp(self):
  self.secret=secrets.token_bytes(32);self.env=patch.dict(os.environ,{'CLERK_WEBHOOK_SECRET':'whsec_'+base64.b64encode(self.secret).decode(),'CLERK_INSTANCE_ID':'ins_fixture','RESEND_API_KEY':'re_test_fixture','RESEND_FROM_EMAIL':'PeerUp <learn@example.test>'});self.env.start();self.addCleanup(self.env.stop)
  self.event={'type':'email.created','instance_id':'ins_fixture','timestamp':int(time.time()*1000),'data':{'to_email_address':'learner@example.test','subject':'PeerUp verification','body':'<p>Your code: 123456</p>','delivered_by_clerk':False}}
 def signed(self,event=None,event_id=None,seconds=None):
  raw=json.dumps(event or self.event,separators=(',',':')).encode();eid=event_id or 'msg_'+secrets.token_hex(10);timestamp=str(int(seconds or time.time()))
  signature=base64.b64encode(hmac.new(self.secret,eid.encode()+b'.'+timestamp.encode()+b'.'+raw,hashlib.sha256).digest()).decode()
  return raw,{'svix-id':eid,'svix-timestamp':timestamp,'svix-signature':'v1,'+signature}
 def test_signed_email_delivery_is_idempotent_without_storing_codes(self):
  raw,headers=self.signed()
  with patch.object(verification,'send_email',return_value='provider-fixture') as sender:
   self.assertEqual(verification.webhook(raw,headers),{'ok':True});self.assertTrue(verification.webhook(raw,headers)['duplicate']);self.assertEqual(sender.call_count,1)
  with server.conn() as c:row=dict(c.execute('SELECT * FROM email_deliveries WHERE event_id=?',(headers['svix-id'],)).fetchone())
  self.assertNotIn('123456',json.dumps(row));self.assertNotIn('learner@example.test',json.dumps(row))
 def test_invalid_signature_stale_signature_or_wrong_instance_cannot_send(self):
  raw,headers=self.signed()
  for payload,head in [(raw+b' ',headers),(raw,dict(headers,**{'svix-signature':'v1,bad'})),self.signed(seconds=time.time()-600),self.signed(dict(self.event,instance_id='ins_other'))]:
   with patch.object(verification,'send_email') as send,self.assertRaises(server.APIError):verification.webhook(payload,head)
   send.assert_not_called()
 def test_provider_failure_is_retryable_and_not_marked_delivered(self):
  raw,headers=self.signed()
  with patch.object(verification,'send_email',side_effect=server.APIError(503,'Provider unavailable')):
   with self.assertRaises(server.APIError):verification.webhook(raw,headers)
  with patch.object(verification,'send_email',return_value='delivered'):self.assertEqual(verification.webhook(raw,headers),{'ok':True})
 def test_clerk_delivered_wrong_event_and_expired_code_are_not_sent(self):
  for event in [dict(self.event,type='user.updated'),dict(self.event,data=dict(self.event['data'],delivered_by_clerk=True)),dict(self.event,timestamp=int((time.time()-700)*1000))]:
   with patch.object(verification,'send_email') as send:self.assertTrue(verification.webhook(*self.signed(event))['ok']);send.assert_not_called()
 def test_resend_receives_server_secret_and_same_event_idempotency_key(self):
  import io
  response=io.BytesIO(b'{"id":"test-mail-id"}')
  with patch('urllib.request.urlopen',return_value=response) as network:
   self.assertEqual(verification.send_email('msg_fixture',self.event['data']),'test-mail-id')
   request=network.call_args.args[0];self.assertEqual(request.full_url,'https://api.resend.com/emails');self.assertEqual(request.get_header('Idempotency-key'),'clerk-email/msg_fixture');self.assertEqual(json.loads(request.data)['to'],['learner@example.test'])
