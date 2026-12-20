import json,unittest,time
from unittest.mock import patch
import test_server,server,learning
class CourseTests(test_server.APIIntegrationTests):
 def fixture(self):
  return {'title':'Fonksiyon yolculuğu','summary':'Bileşke fonksiyonları anlayıp çöz.','lessons':[{'id':server.ident(),'title':'Ders '+str(i+1),'goal':'Fonksiyonları keşfet','body':'İçteki fonksiyon önce uygulanır. f(x)=2x ve g(x)=x+1 için f(g(x))=2x+2.','minutes':10,'questions':[{'prompt':'f(2) nedir? Kontrol '+str(j+1),'options':['4','2','3','5'],'correct':0,'explanation':'2 çarpı 2 eşittir 4.'} for j in range(3)]} for i in range(6)]}
 def create(self):
  with patch.object(learning,'generate_course',return_value=self.fixture()):return self.request('POST','/ai/course',{'aiConsent':True,'subject':'Matematik','description':'Bileşke fonksiyonları sıfırdan öğrenmek istiyorum.','level':'Başlangıç','dailyMinutes':10},self.student)
 def test_course_unlock_answers_retry_ownership_export_delete(self):
  status,c=self.create();self.assertEqual(status,200,c);cid=c['id'];first=c['lessons'][0]['id'];second=c['lessons'][1]['id']
  self.assertFalse(c['lessons'][0]['locked']);self.assertTrue(c['lessons'][1]['locked']);self.assertNotIn('questions',c['lessons'][0])
  status,_=self.request('GET','/courses/'+cid,auth=self.stranger);self.assertEqual(status,404)
  status,_=self.request('GET',f'/courses/{cid}/lessons/{second}',auth=self.student);self.assertEqual(status,409)
  status,l=self.request('GET',f'/courses/{cid}/lessons/{first}',auth=self.student);self.assertEqual(status,200);self.assertNotIn('correct',l['questions'][0]);self.assertEqual(l['videos'][0]['id'],'ciYDFcHtswI')
  status,r=self.request('POST',f'/courses/{cid}/lessons/{first}/submit',{'answers':[1,1,1]},self.student);self.assertEqual(status,200);self.assertFalse(r['passed']);self.assertTrue(r['course']['lessons'][1]['locked'])
  status,r=self.request('POST',f'/courses/{cid}/lessons/{first}/submit',{'answers':[0,0,0]},self.student);self.assertEqual(status,200);self.assertTrue(r['passed']);self.assertFalse(r['course']['lessons'][1]['locked'])
  _,again=self.request('POST',f'/courses/{cid}/lessons/{first}/submit',{'answers':[3,3,3]},self.student);self.assertEqual(again['score'],3);self.assertEqual(again['course']['completedLessons'],1)
  _,summary=self.request('GET','/learning',auth=self.student);self.assertEqual(summary['completedLessons'],1)
  _,export=self.request('GET','/me/export',auth=self.student);self.assertEqual(len(export['courseContents']),1);self.assertEqual(len(export['courseResults']),1)
  user=self.student['data']['userID'];self.request('DELETE','/me',auth=self.student)
  with server.conn() as db:
   self.assertEqual(db.execute('SELECT COUNT(*) FROM learning_courses WHERE user_id=?',(user,)).fetchone()[0],0);self.assertEqual(db.execute('SELECT COUNT(*) FROM course_results WHERE user_id=?',(user,)).fetchone()[0],0)
 def test_short_valid_practice_uses_actual_question_count(self):
  fixture=self.fixture()
  for l in fixture['lessons']:l['questions']=l['questions'][:1]
  with patch.object(learning,'generate_course',return_value=fixture):
   _,c=self.request('POST','/ai/course',{'aiConsent':True,'subject':'Matematik','description':'Fonksiyonları sıfırdan öğrenmek istiyorum.','level':'Başlangıç','dailyMinutes':10},self.student)
  l=c['lessons'][0];status,r=self.request('POST',f"/courses/{c['id']}/lessons/{l['id']}/submit",{'answers':[0]},self.student)
  self.assertEqual(status,200,r);self.assertEqual(r['total'],1);self.assertTrue(r['passed']);self.assertFalse(r['course']['lessons'][1]['locked'])
 def test_incomplete_course_practice_does_not_grant_lesson_or_certificate_credit(self):
  fixture=self.fixture()
  for lesson in fixture['lessons']:lesson['questions']=lesson['questions']+[dict(lesson['questions'][0]) for _ in range(2)]
  with patch.object(learning,'generate_course',return_value=fixture):
   _,course=self.request('POST','/ai/course',{'aiConsent':True,'subject':'Matematik','description':'Fonksiyonları sıfırdan öğrenmek istiyorum.','level':'Başlangıç','dailyMinutes':10},self.student)
  first=course['lessons'][0]
  status,result=self.request('POST',f"/courses/{course['id']}/lessons/{first['id']}/submit",{'answers':[0,0,0,0,1]},self.student)
  self.assertEqual(status,200);self.assertFalse(result['passed']);self.assertTrue(result['course']['lessons'][1]['locked'])
  _,summary=self.request('GET','/learning',auth=self.student);self.assertEqual(summary['completedLessons'],0)
  _,profile=self.request('GET','/me/social',auth=self.student);self.assertEqual(profile['learning']['completedLessons'],0)
  self.assertEqual(sum(d['count'] for d in profile['learning']['weekly']),0)
 def test_road_can_extend_in_units_without_duplicate_progress(self):
  _,course=self.create();cid=course['id'];target='/ai/course/'+cid+'/extend'
  status,_=self.request('POST',target,{'aiConsent':True,'expectedLessons':6},self.stranger);self.assertEqual(status,404)
  status,_=self.request('POST',target,{'aiConsent':True,'expectedLessons':6},self.student);self.assertEqual(status,409)
  for node in course['lessons']:self.request('POST',f"/courses/{cid}/lessons/{node['id']}/submit",{'answers':[0,0,0]},self.student)
  for expected in (6,12):
   with patch.object(learning,'generate_course',return_value=self.fixture()) as provider:
    status,course=self.request('POST',target,{'aiConsent':True,'expectedLessons':expected},self.student)
    self.assertEqual(status,200,course);self.assertEqual(len(course['lessons']),expected+6);self.assertFalse(course['lessons'][expected]['locked']);self.assertTrue(course['lessons'][expected+1]['locked']);self.assertEqual(course['completedLessons'],expected)
    _,again=self.request('POST',target,{'aiConsent':True,'expectedLessons':expected},self.student);self.assertEqual(len(again['lessons']),expected+6);self.assertEqual(provider.call_count,1)
   _,profile=self.request('GET','/me/social',auth=self.student);self.assertEqual(profile['learning']['completedCourses'],expected//6);self.assertTrue(next(b for b in profile['achievements'] if b['id']=='pathfinder')['earnedAt'])
   for node in course['lessons'][expected:]:self.request('POST',f"/courses/{cid}/lessons/{node['id']}/submit",{'answers':[0,0,0]},self.student)
  self.assertEqual(len(course['units']),3)
  status,_=self.request('POST',target,{'aiConsent':False,'expectedLessons':18},self.student);self.assertEqual(status,422)
  status,_=self.request('POST',target,{'aiConsent':True,'expectedLessons':True},self.student);self.assertEqual(status,422)
 def test_next_section_can_be_generated_through_the_async_job_api(self):
  _,course=self.create();cid=course['id']
  for node in course['lessons']:self.request('POST',f"/courses/{cid}/lessons/{node['id']}/submit",{'answers':[0,0,0]},self.student)
  with patch.object(learning,'generate_course',return_value=self.fixture()):
   status,job=self.request('POST','/ai/jobs',{'path':'/ai/course/'+cid+'/extend','payload':{'aiConsent':True,'expectedLessons':6}},self.student);self.assertEqual(status,200,job)
   for _ in range(100):
    _,job=self.request('GET','/ai/jobs/'+job['id'],auth=self.student)
    if job['status'] not in ('queued','running'):break
    time.sleep(0.05)
   self.assertEqual(job['status'],'succeeded',job);self.assertEqual(len(job['result']['lessons']),12)
 def test_math_answers_are_computed_without_executing_model_code(self):
  data=self.fixture();q=data['lessons'][0]['questions'][0];q.update(prompt='f(x) = (x - 5)² ifadesinde x = 8 sonucunu bul.',options=['3','9','64','16'],correct=3,explanation='Yanlış indeks')
  r=learning.check_course_math(data)['lessons'][0]['questions'][0];self.assertEqual(r['options'][r['correct']],'9');self.assertEqual(len(set(r['options'])),4)
  data=self.fixture();q=data['lessons'][0]['questions'][0];q.update(prompt='f(x) = √(2x + 1) ifadesinde x = 4 sonucunu bul.',options=['3','√9','9','4'],correct=1)
  r=learning.check_course_math(data)['lessons'][0]['questions'][0];self.assertEqual(r['options'][r['correct']],'3')
 def test_review_rejects_unverified_or_missing_questions(self):
  with patch.object(learning,'provider',return_value={'verified':False}):
   with self.assertRaises(server.APIError):learning.review_course('test',self.fixture())
  with patch.object(learning,'provider',return_value={'verified':True,'lessons':[]}):
   with self.assertRaises(server.APIError):learning.review_course('test',self.fixture())
 def test_course_validation_completion_badges_and_limits(self):
  bad=self.fixture();bad['lessons'][0]['questions'][0]['correct']=True
  with self.assertRaises(server.APIError):learning.validate_course(bad)
  bad=self.fixture();bad['lessons']=bad['lessons'][:2]
  with self.assertRaises(server.APIError):learning.validate_course(bad)
  s,_=self.request('POST','/ai/course',{'aiConsent':False},self.student);self.assertEqual(s,422)
  _,c=self.create();cid=c['id']
  for l in c['lessons']:
   status,r=self.request('POST',f"/courses/{cid}/lessons/{l['id']}/submit",{'answers':[0,0,0]},self.student);self.assertEqual(status,200,r)
  self.assertEqual(r['course']['completedLessons'],6)
  user=self.student['data']['userID']
  with server.conn() as db:
   badges={b['id']:b for b in server.social.achievements(db,user)};self.assertTrue(badges['pathfinder']['earnedAt']);self.assertTrue(badges['first-flight']['earnedAt'])
  _,listing=self.request('GET','/courses',auth=self.student);self.assertEqual(len(listing['courses']),1)
  self.assertEqual(learning.course_video_resources('Matematik','Türev','Limitler'),[])
  self.assertEqual(learning.course_video_resources('Bilgisayar','Python','Değişkenler')[0]['id'],'rfscVS0vtbw')
  self.assertEqual(learning.course_video_resources('Bilgisayar','Python functions','Fonksiyonlar')[0]['id'],'rfscVS0vtbw')
if __name__=='__main__':unittest.main()
