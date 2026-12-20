import copy,json,time,unittest
from unittest.mock import patch
import server,learning,test_server
class TeachingTests(unittest.TestCase):
 setUpClass=classmethod(test_server.APIIntegrationTests.setUpClass.__func__);tearDownClass=classmethod(test_server.APIIntegrationTests.tearDownClass.__func__)
 setUp=test_server.APIIntegrationTests.setUp;request=test_server.APIIntegrationTests.request;register=test_server.APIIntegrationTests.register
 def teaching(self):
  from test_lesson_depth import deep_teaching
  teaching=deep_teaching();teaching['concept']+=' Örnek kural: $f(x)=2x+1$.';return teaching
 def fixture(self):return {'title':'Akıl yürüten fonksiyon yolu','summary':'Kavramı uygula, hatayı bul, yeni örneğe aktar.','lessons':[{'title':f'Ders {i}','goal':'Girdi ve çıktıyı hesapla.','body':'Fonksiyonları öğren.','minutes':10,'teaching':self.teaching(),'questions':[{'prompt':f'f(x)=2x+1 için f({j+2}) nedir?','options':[str(2*(j+2)+1),'0','1','2'],'correct':0,'explanation':'Girdiyi ikiyle çarp, bir ekle.'} for j in range(5)]} for i in range(6)]}
 def course(self):
  with patch.object(learning,'generate_course',return_value=learning.validate_course(self.fixture())):status,c=self.request('POST','/ai/course',{'subject':'Matematik','description':'Fonksiyonları akıl yürüterek öğrenmek istiyorum.','level':'Biraz biliyorum','dailyMinutes':15,'difficulty':'Zorlayıcı','aiConsent':True},self.student)
  self.assertEqual(status,200,c);return c
 def check_path(self,c,index=0):return '/ai/course/'+c['id']+'/lessons/'+c['lessons'][index]['id']+'/check'
 def test_structured_generation_independent_review_and_option_order(self):
  raw=self.fixture();outline={k:raw[k] for k in ('title','summary','lessons')};lesson=raw['lessons'][0];review={'verified':True,'lessons':[dict(lesson,index=0)]}
  with patch.object(learning,'provider',side_effect=[outline,lesson,review]) as provider:data=learning.generate_course('fixture','Matematik','Fonksiyonlar','Biraz biliyorum',15,'Zorlayıcı');data['lessons'][0]=learning.generate_lesson('fixture','Matematik','Fonksiyonlar','Biraz biliyorum','Zorlayıcı',data['lessons'],0)
  self.assertEqual(len(data['lessons']),6);self.assertEqual(data['difficulty'],'Zorlayıcı');self.assertIn('teaching',data['lessons'][0]);self.assertEqual(len(data['lessons'][0]['questions']),5);self.assertTrue(all(l['materialStatus']=='pending' for l in data['lessons'][1:]));self.assertEqual(provider.call_args_list[0].args[2]['difficulty'],'Zorlayıcı')
  for j,q in enumerate(data['lessons'][0]['questions']):self.assertEqual(q['options'][q['correct']],str(2*(j+2)+1))
  self.assertIn('teaching',provider.call_args_list[2].args[2]['lessons'][0])
 def test_generation_rejects_duplicate_questions_missing_scaffold_or_review(self):
  for mode in ['duplicate','scaffold','incomplete']:
   raw=self.fixture()['lessons'][0]
   if mode=='duplicate':raw['questions'][1]=copy.deepcopy(raw['questions'][0])
   elif mode=='scaffold':raw.pop('teaching')
   else:raw['questions']=raw['questions'][:3]
   with patch.object(learning,'provider',return_value=raw):
    with self.assertRaises(server.APIError):learning.generate_lesson('fixture','Matematik','Konu','İleri','Zorlayıcı',[raw],0)
  raw=self.fixture()['lessons'][0];review={'verified':True,'lessons':[{'index':0,'questions':raw['questions']}]}
  with patch.object(learning,'provider',side_effect=[raw,review,review]):
   with self.assertRaises(server.APIError):learning.generate_lesson('fixture','Matematik','Konu','İleri','Zorlayıcı',[raw],0)
 def test_lazy_material_is_private_locked_cached_and_cannot_pass_with_no_questions(self):
  data=learning.validate_outline(self.fixture());first=learning.validate_lesson(self.fixture()['lessons'][0]);first['id']=data['lessons'][0]['id'];data['lessons'][0]=first
  with patch.object(learning,'generate_course',return_value=data):status,c=self.request('POST','/ai/course',{'subject':'Matematik','description':'Fonksiyonları öğrenmek istiyorum.','level':'Başlangıç','dailyMinutes':10,'aiConsent':True},self.student)
  cid=c['id'];second=c['lessons'][1]['id'];target='/ai/course/'+cid+'/lessons/'+second+'/prepare'
  status,_=self.request('POST',target,{'aiConsent':True},self.stranger);self.assertEqual(status,404)
  status,_=self.request('POST',target,{'aiConsent':True},self.student);self.assertEqual(status,409)
  self.request('POST','/courses/'+cid+'/lessons/'+first['id']+'/submit',{'answers':[0]*5},self.student)
  _,state=self.request('GET','/courses/'+cid+'/lessons/'+second,auth=self.student);self.assertFalse(state['ready']);self.assertEqual(state['questions'],[])
  status,_=self.request('POST','/courses/'+cid+'/lessons/'+second+'/submit',{'answers':[]},self.student);self.assertEqual(status,409)
  material=learning.validate_lesson(self.fixture()['lessons'][1]);material['id']=second;material['materialStatus']='ready'
  with patch.object(learning,'generate_lesson',return_value=material) as provider:
   status,l=self.request('POST',target,{'aiConsent':True},self.student);self.assertEqual(status,200,l);self.assertTrue(l['ready']);self.assertNotIn('correct',l['questions'][0]);_,again=self.request('POST',target,{'aiConsent':True},self.student);self.assertEqual(provider.call_count,1);self.assertEqual(again,l)
  _,course=self.request('GET','/courses/'+cid,auth=self.student);self.assertEqual(course['completedLessons'],1)
 def test_private_solution_feedback_is_idempotent_and_does_not_fake_progress(self):
  c=self.course();path=self.check_path(c);body={'response':'Önce 5 yerine koyar, ikiyle çarpar, bir eklerim: 11.','aiConsent':True}
  with patch.object(learning,'provider',return_value={'verified':True,'verdict':'correct','feedback':'İşlem sırası ve sonuç doğru.','nextStep':'Bir başka girdiyle dene.'}) as provider:
   status,result=self.request('POST',path,body,self.student);self.assertEqual(status,200,result);status,again=self.request('POST',path,body,self.student);self.assertEqual(again,result);self.assertEqual(provider.call_count,1)
   self.assertNotIn('profile',provider.call_args.args[2]);self.assertNotIn('age',provider.call_args.args[2])
  _,summary=self.request('GET','/learning',auth=self.student);self.assertEqual(summary['completedLessons'],0)
  _,export=self.request('GET','/me/export',auth=self.student);self.assertEqual(len(export['coursePracticeChecks']),1)
  user=self.student['data']['userID'];self.request('DELETE','/me',auth=self.student)
  with server.conn() as db:self.assertEqual(db.execute('SELECT COUNT(*) FROM course_practice_checks WHERE user_id=?',(user,)).fetchone()[0],0)
 def test_feedback_owner_lock_consent_and_invalid_model_output(self):
  c=self.course();path=self.check_path(c);body={'response':'Sonucu düşünerek anlatıyorum.','aiConsent':True}
  for target,auth,payload,expected in [(path,self.stranger,body,404),(self.check_path(c,1),self.student,body,409),(path,self.student,dict(body,aiConsent=False),422)]:status,_=self.request('POST',target,payload,auth);self.assertEqual(status,expected)
  with patch.object(learning,'provider',return_value={'verified':False,'verdict':'correct'}):status,_=self.request('POST',path,body,self.student);self.assertEqual(status,502)
  with server.conn() as db:self.assertEqual(db.execute('SELECT COUNT(*) FROM course_practice_checks WHERE user_id=?',(self.student['data']['userID'],)).fetchone()[0],0)
 def test_async_feedback_and_difficulty_validation(self):
  c=self.course()
  with patch.object(learning,'provider',return_value={'verified':True,'verdict':'partial','feedback':'Sonucu nasıl bulduğunu açıkla.','nextStep':'İlk işlemi yaz.'}):
   status,job=self.request('POST','/ai/jobs',{'path':self.check_path(c),'payload':{'response':'Sonucu on bir buldum.','aiConsent':True}},self.student);self.assertEqual(status,200,job)
   for _ in range(100):
    _,job=self.request('GET','/ai/jobs/'+job['id'],auth=self.student)
    if job['status'] not in ('queued','running'):break
    time.sleep(.02)
   self.assertEqual(job['status'],'succeeded',job);self.assertEqual(job['result']['verdict'],'partial')
  status,_=self.request('POST','/ai/course',{'subject':'Matematik','description':'Yeni bir konu öğrenmek istiyorum.','level':'Başlangıç','dailyMinutes':10,'difficulty':'Hile','aiConsent':True},self.student);self.assertEqual(status,422)
 def test_provider_uses_supported_parameters_and_has_a_total_deadline(self):
  import os
  encoded={'choices':[{'message':{'content':json.dumps({'title':'Ders','answer':'Yanıt'})}}]}
  with patch.dict(os.environ,{'OPENROUTER_API_KEY':'fixture-key'}),patch.object(learning.ai_transport,'request',return_value=encoded) as request:
   value=learning.provider('private-user','Sadece JSON üret.',{'topic':'Konu'},reasoning=True);self.assertEqual(value['title'],'Ders');body=request.call_args.args[0];self.assertEqual(body.get('response_format'),{'type':'json_object'});self.assertTrue(body['reasoning']['enabled']);self.assertNotEqual(body['user'],'private-user')
  with patch.dict(os.environ,{'OPENROUTER_API_KEY':'fixture-key'}),patch.object(learning.ai_transport,'request',side_effect=learning.ai_transport.ProviderFailure(504)):
   with self.assertRaises(server.APIError) as error:learning.provider('private-user','JSON',{})
   self.assertEqual(error.exception.status,504)
 def test_schema_repair_is_bounded_and_uncertainty_is_not_repaired_into_a_pass(self):
  def validate(value):
   if value.get('verified') is not True:raise server.APIError(502,'Doğrulanamadı.')
   if 'answer' not in value:raise server.APIError(502,'Alan eksik.')
   return value
  with patch.object(learning,'provider',side_effect=[{'verified':True},{'verified':True,'answer':'Tamam'}]) as provider:self.assertEqual(learning.checked_provider('fixture','JSON',{},validate)['answer'],'Tamam');self.assertEqual(provider.call_count,2)
  with patch.object(learning,'provider',return_value={'verified':False}) as provider:
   with self.assertRaises(server.APIError):learning.checked_provider('fixture','JSON',{},validate)
   self.assertEqual(provider.call_count,1)
if __name__=='__main__':unittest.main()
