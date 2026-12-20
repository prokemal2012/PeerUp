import json,time,uuid,unittest
from unittest.mock import patch
import httpx,learning,server,ai_transport
from test_server import APIIntegrationTests

class AIRepairTests(APIIntegrationTests):
 def test_pip_is_independent_private_exported_and_deleted(self):
  with patch.object(learning,'provider',return_value={'answer':'Önce içteki fonksiyonu hesapla.'}):
   status,result=self.request('POST','/pip/messages',{'question':'Bileşke fonksiyon nedir?','turn':0,'aiConsent':True},self.student)
  self.assertEqual(status,200,result);self.assertEqual(len(result['messages']),1)
  self.assertEqual(self.request('GET','/pip/messages',auth=self.stranger)[1],{'messages':[]})
  self.assertEqual(self.request('POST','/pip/messages',{'question':'Tekrar anlat','turn':0,'aiConsent':True},self.student)[0],409)
  self.assertEqual(self.request('POST','/pip/messages',{'question':'Tekrar anlat','turn':1,'aiConsent':False},self.student)[0],422)
  self.assertEqual(len(self.request('GET','/me/export',auth=self.student)[1]['pipMessages']),1)
  self.assertEqual(self.request('DELETE','/me',{},self.student)[0],200)
  with server.conn() as c:self.assertEqual(c.execute('SELECT COUNT(*) FROM pip_messages WHERE user_id=?',(self.student['data']['userID'],)).fetchone()[0],0)
 def test_completed_job_retry_never_generates_or_saves_twice(self):
  body={'path':'/pip/messages','payload':{'question':'Bir örnek göster','turn':0,'aiConsent':True},'requestID':str(uuid.uuid4())}
  with patch.object(learning,'provider',return_value={'answer':'f(x)=2x ise f(3)=6 olur.'}) as provider:
   status,job=self.request('POST','/ai/jobs',body,self.student);self.assertEqual(status,200,job)
   for _ in range(100):
    _,result=self.request('GET','/ai/jobs/'+job['id'],auth=self.student)
    if result['status'] not in ('queued','running'):break
    time.sleep(.05)
   self.assertEqual(result['status'],'succeeded',result)
   status,replayed=self.request('POST','/ai/jobs',body,self.student)
   self.assertEqual(status,200,replayed);self.assertEqual(job['id'],replayed['id']);self.assertEqual(provider.call_count,1)
   self.assertEqual(len(replayed['result']['messages']),1)
   changed=json.loads(json.dumps(body));changed['payload']['question']='Başka bir istek'
   self.assertEqual(self.request('POST','/ai/jobs',changed,self.student)[0],409)
  self.assertEqual(self.request('GET','/ai/jobs/'+job['id'],auth=self.stranger)[0],404)
 def test_invalid_reply_is_repaired_before_saving(self):
  with patch.object(learning,'provider',side_effect=[{'answer':''},{'answer':'Yeni bir örnekle birlikte düşünelim.'}]) as provider:
   status,result=self.request('POST','/pip/messages',{'question':'Bir örnek göster','turn':0,'aiConsent':True},self.student)
  self.assertEqual(status,200,result);self.assertEqual(provider.call_count,2)

class ProviderRetryTests(unittest.TestCase):
 def test_timeout_recovers_with_same_request(self):
  seen=[]
  def respond(request):
   seen.append(json.loads(request.content))
   if len(seen)==1:raise httpx.ReadTimeout('synthetic timeout')
   return httpx.Response(200,json={'choices':[{'message':{'content':'{"answer":"4"}'}}]})
  transport=ai_transport.ProviderTransport(httpx.Client(transport=httpx.MockTransport(respond)))
  try:
   reply=transport.request({'model':'nvidia/nemotron-3.5-lightning:free'},'synthetic-test-key')
   self.assertEqual(len(seen),2);self.assertEqual(seen[0],seen[1]);self.assertTrue(reply['choices'])
  finally:transport.close()
 def test_quota_credentials_and_http_200_errors(self):
  for status in [401,402,403,429]:
   for http in [status,200]:
    calls=[]
    def respond(request):calls.append(1);return httpx.Response(http,json={'error':{'code':status}})
    transport=ai_transport.ProviderTransport(httpx.Client(transport=httpx.MockTransport(respond)))
    try:
     with self.assertRaises(ai_transport.ProviderFailure) as error:transport.request({},'synthetic-test-key')
     self.assertEqual(error.exception.status,status);self.assertEqual(len(calls),1)
    finally:transport.close()
if __name__=='__main__':unittest.main()
