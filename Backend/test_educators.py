import copy,json,time,unittest,threading
from datetime import timedelta
from unittest.mock import patch
from concurrent.futures import ThreadPoolExecutor
import server,learning,educators,test_server
class EducatorTests(unittest.TestCase):
 setUpClass=classmethod(test_server.APIIntegrationTests.setUpClass.__func__);tearDownClass=classmethod(test_server.APIIntegrationTests.tearDownClass.__func__)
 setUp=test_server.APIIntegrationTests.setUp;request=test_server.APIIntegrationTests.request;register=test_server.APIIntegrationTests.register
 def fixture(self):return {'verified':True,'demoPrompt':'Akranına fonksiyon gösterimini açıkla, örnek çöz ve bir soru bırak.','questions':[{'subject':'Matematik','prompt':f'f(x)=2x+1 için f({i+2}) kaçtır?','options':[str(2*(i+2)+1),'0','1','2'],'correct':0,'explanation':'İkiyle çarp, bir ekle.'} for i in range(5)]}
 def exam(self):
  with patch.object(learning,'provider',side_effect=[self.fixture(),self.fixture()]):status,x=self.request('POST','/ai/educator/assessment',{'subjects':['Matematik'],'aiConsent':True},self.student)
  self.assertEqual(status,200,x)
  with server.conn() as c:qs=json.loads(c.execute('SELECT payload FROM educator_assessments WHERE id=?',(x['id'],)).fetchone()[0])['questions']
  return x,[q['correct'] for q in qs]
 def payload(self,x,answers):return {'subjects':['Matematik'],'headline':'Birlikte öğrenelim','bio':'Örnekleri adım adım çözer, öğrencinin anlamasını kontrol ederim.','experience':'Akran öğrenme grubu.','days':server.DAYS,'start':'00:00','end':'23:59','format':'Her ikisi de','assessmentID':x['id'],'assessmentAnswers':answers,'teachingDemo':'Girdiyi işlem makinesine giren sayı gibi düşünelim. f(x)=2x+1 için 3 yazarsak önce 2 ile çarpar, sonra 1 ekleriz: sonuç 7. f çarpma işareti değildir, kuralın adıdır. Şimdi 5 girdisini sen dene; önce hangi işlemi yaparsın? Takılırsan çarpma adımına birlikte döneriz.','aiConsent':True,'status':'approved','role':'tutor','score':100}
 def application(self,x=None,answers=None):
  if x is None:x,answers=self.exam()
  status,a=self.request('POST','/tutor-application',self.payload(x,answers),self.student);self.assertEqual(status,200,a);return a['tutorApplication']
 def report(self,score=4,confidence='high'):return {'verified':True,'safe':True,'confidence':confidence,'summary':'Örnek doğru ve bağımsız deneme var.','criteria':[{'id':k,'score':score,'feedback':'Öğretim örneğinden somut gerekçe.'} for k in educators.CRITERIA],'strengths':['Adımlar açık.'],'improvements':['İşlem sırasının nedenini de iste.']}
 def review(self,a,reports=None):
  with patch.object(learning,'provider',side_effect=reports or [self.report(),self.report()]) as provider:status,data=self.request('POST','/ai/educator/review',{'applicationID':a['id'],'aiConsent':True,'status':'approved','score':100},self.student)
  return status,data,provider
 def test_private_assessment_qualification_and_idempotence(self):
  x,answers=self.exam();self.assertNotIn('correct',x['questions'][0]);self.assertNotIn('explanation',x['questions'][0]);a=self.application(x,answers);self.assertEqual(a['status'],'pending')
  status,data,provider=self.review(a);self.assertEqual(status,200,data);self.assertEqual(data['role'],'student');a=data['tutorApplication'];self.assertEqual(a['status'],'pending');self.assertTrue(a['aiReview']['requiresCoordinator']);self.assertFalse(a['aiReview']['credential']);self.assertEqual(a['aiReview']['knowledge'][0]['score'],5)
  for call in provider.call_args_list:
   for key in ['profile','name','age','bio','experience']:self.assertNotIn(key,call.args[2])
  with patch.object(learning,'provider') as provider:status,again=self.request('POST','/ai/educator/review',{'applicationID':a['id'],'aiConsent':True},self.student);self.assertEqual(status,200);provider.assert_not_called()
  status,_=self.request('POST','/admin/applications/'+a['id'],{'status':'approved','reviewNote':'Öğretim kanıtı incelendi.'},self.admin);self.assertEqual(status,200);_,people=self.request('GET','/tutors',auth=self.stranger);self.assertEqual(next(p for p in people if p['id']==self.student['data']['userID'])['reviewSource'],'coordinator')
 def test_weak_knowledge_and_weak_teaching_cannot_unlock_role(self):
  x,answers=self.exam();a=self.application(x,[(v+1)%4 for v in answers]);status,data,_=self.review(a);self.assertEqual(status,200,data);self.assertEqual(data['role'],'student');self.assertEqual(data['tutorApplication']['status'],'pending');self.assertEqual(data['tutorApplication']['aiReview']['decision'],'improve');self.assertEqual(data['tutorApplication']['aiReview']['knowledge'][0]['score'],0)
  self.student=self.stranger;a=self.application();status,data,_=self.review(a,[self.report(2),self.report(2)]);self.assertEqual(data['tutorApplication']['status'],'pending');self.assertEqual(data['tutorApplication']['aiReview']['decision'],'improve');self.assertEqual(data['role'],'student')
 def test_uncertain_review_stays_pending(self):
  a=self.application();status,data,_=self.review(a,[self.report(confidence='low'),self.report()]);self.assertEqual(status,200,data);self.assertEqual(data['role'],'student');self.assertEqual(data['tutorApplication']['aiReview']['decision'],'manual');self.assertEqual(data['tutorApplication']['status'],'pending')
 def test_invalid_rubric_preserves_submission_and_retry(self):
  a=self.application();bad=self.report();bad['criteria'][0]['score']=True;status,_,_=self.review(a,[bad,bad]);self.assertEqual(status,502)
  _,data=self.request('GET','/me',auth=self.student);self.assertEqual(data['tutorApplication']['aiReview']['status'],'unavailable');self.assertEqual(data['role'],'student');status,data,_=self.review(a);self.assertEqual(status,200,data);self.assertEqual(data['role'],'student')
 def test_owner_consent_expiry_subject_and_single_use(self):
  x,answers=self.exam();p=self.payload(x,answers)
  status,_=self.request('POST','/tutor-application',p,self.stranger);self.assertEqual(status,404)
  for change in [dict(subjects=['Fizik']),dict(assessmentAnswers=[True]*5),dict(aiConsent=False)]:status,_=self.request('POST','/tutor-application',dict(p,**change),self.student);self.assertEqual(status,422)
  with server.conn() as c:c.execute('UPDATE educator_assessments SET expires=? WHERE id=?',(server.stamp(server.now()-timedelta(seconds=1)),x['id']))
  status,_=self.request('POST','/tutor-application',p,self.student);self.assertEqual(status,409)
  with server.conn() as c:c.execute('UPDATE educator_assessments SET expires=? WHERE id=?',(server.stamp(server.now()+timedelta(hours=1)),x['id']))
  a=self.application(x,answers)
  status,_=self.request('POST','/ai/educator/review',{'applicationID':a['id'],'aiConsent':True},self.stranger);self.assertEqual(status,404)
  status,_=self.request('POST','/ai/educator/review',{'applicationID':a['id'],'aiConsent':False},self.student);self.assertEqual(status,422)
  status,_=self.request('POST','/tutor-application',p,self.student);self.assertEqual(status,409)
 def test_coordinator_override_wins_during_ai_review(self):
  a=self.application();started=threading.Event();release=threading.Event()
  def provider(*args,**kwargs):started.set();release.wait(5);return self.report()
  with patch.object(learning,'provider',side_effect=provider),ThreadPoolExecutor(max_workers=1) as pool:
   future=pool.submit(self.request,'POST','/ai/educator/review',{'applicationID':a['id'],'aiConsent':True},self.student);self.assertTrue(started.wait(3));status,_=self.request('POST','/admin/applications/'+a['id'],{'status':'rejected','reviewNote':'Ek kanıt gerekli.'},self.admin);self.assertEqual(status,200);release.set();status,data=future.result(5)
  self.assertEqual(status,200,data);self.assertEqual(data['tutorApplication']['status'],'rejected');self.assertEqual(data['tutorApplication']['reviewNote'],'Ek kanıt gerekli.');self.assertEqual(data['tutorApplication']['aiReview']['status'],'superseded');self.assertEqual(data['role'],'student')
 def test_async_review_export_delete(self):
  a=self.application()
  with patch.object(learning,'provider',side_effect=[self.report(),self.report()]):
   status,job=self.request('POST','/ai/jobs',{'path':'/ai/educator/review','payload':{'applicationID':a['id'],'aiConsent':True}},self.student);self.assertEqual(status,200,job)
   for _ in range(100):
    _,job=self.request('GET','/ai/jobs/'+job['id'],auth=self.student)
    if job['status'] not in ('queued','running'):break
    time.sleep(.02)
   self.assertEqual(job['status'],'succeeded',job);self.assertEqual(job['result']['role'],'student')
  _,export=self.request('GET','/me/export',auth=self.student);self.assertEqual(len(export['educatorAssessments']),1);user=self.student['data']['userID'];self.request('DELETE','/me',auth=self.student)
  with server.conn() as c:self.assertEqual(c.execute('SELECT COUNT(*) FROM educator_assessments WHERE user_id=?',(user,)).fetchone()[0],0)
 def test_invalid_exam_and_duplicate_criteria_rejected(self):
  for bad in [dict(self.fixture(),questions=[]),dict(self.fixture(),verified=False)]:
   with patch.object(learning,'provider',side_effect=[self.fixture(),bad,bad]):status,_=self.request('POST','/ai/educator/assessment',{'subjects':['Matematik'],'aiConsent':True},self.student)
   self.assertEqual(status,502)
  bad=self.report();bad['criteria'][1]=copy.deepcopy(bad['criteria'][0])
  with self.assertRaises(server.APIError):educators.rubric(bad)
 def test_named_criterion_object_is_normalized_without_changing_scores(self):
  value=self.report(3);value['criteria']={c['id']:{'score':c['score'],'feedback':c['feedback']} for c in value['criteria']}
  result=educators.rubric(value);self.assertEqual(set(result['criteria']),set(educators.CRITERIA));self.assertTrue(all(c['score']==3 for c in result['criteria'].values()))
  value['criteria']['invented']=value['criteria'].pop('support')
  with self.assertRaises(server.APIError):educators.rubric(value)
 def test_account_export_never_exposes_qualification_answer_keys(self):
  exam,answers=self.exam();_,data=self.request('GET','/me/export',auth=self.student);row=data['educatorAssessments'][0]
  self.assertNotIn('payload',row);self.assertNotIn('correct',row['questions'][0]);self.assertNotIn('explanation',row['questions'][0])
  self.application(exam,answers);_,data=self.request('GET','/me/export',auth=self.student);self.assertEqual(data['educatorAssessments'][0]['submission']['answers'],answers);self.assertNotIn('correct',data['educatorAssessments'][0]['questions'][0])
if __name__=='__main__':unittest.main()
