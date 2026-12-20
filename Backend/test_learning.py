import json,unittest
from unittest.mock import patch
import test_server,server,learning
class LearningTests(test_server.APIIntegrationTests):
 def fixture(self,kind):
  if kind=='written':return {'title':'Yazılı','questions':[{'prompt':'Soru '+str(i),'expected':'İki işlem sırasıyla yapılır.','rubric':'Açıklama ve çözüm 2 puan','explanation':'İçteki işlem önce'} for i in range(5)]}
  if kind=='lesson':return {'title':'Ders','summary':'Hedef','sections':[{'title':'Kavram','body':'Somut örnek çözüm','check':'Sen dene'}]*3,'points':['a','b','c'],'checkQuestions':['x','y']}
  if kind=='plan':return {'title':'Plan','steps':[{'id':server.ident(),'title':'Adım','detail':'Örnek çöz','minutes':5,'done':False} for _ in range(3)]}
  if kind=='quiz':return {'title':'Quiz','questions':[{'prompt':'Soru '+str(i),'options':['A','B','C','D'],'correct':i%4,'explanation':'Örnek açıklama'} for i in range(5)]}
  return {'title':'Not','summary':'Özet','points':['a','b','c'],'checkQuestions':['x','y']}
 def generate(self,kind='quiz',auth=None):
  with patch.object(learning,'generate',return_value=self.fixture(kind)):
   return self.request('POST','/ai/'+kind,{'aiConsent':True,'subject':'Matematik','topic':'Fonksiyonlar','duration':15,'source':'Örnek notlar ve açıklamalar.'},auth or self.student)
 def test_quiz_answers_hidden_ownership_and_idempotent_completion(self):
  s,item=self.generate();self.assertEqual(s,200,item);qid=item['id'];self.assertNotIn('correct',item['content']['questions'][0])
  s,_=self.request('GET','/learning/items/'+qid,auth=self.stranger);self.assertEqual(s,404)
  answers=[i%4 for i in range(5)];s,result=self.request('POST','/quizzes/'+qid+'/submit',{'answers':answers},self.student);self.assertEqual(s,200);self.assertEqual(result['completedLessons'],1);self.assertTrue(result['passed'])
  _,repeated=self.request('POST','/quizzes/'+qid+'/submit',{'answers':[0]*5},self.student);self.assertEqual(repeated['score'],5);self.assertEqual(repeated['completedLessons'],1)
 def test_certificate_threshold_verification_and_deletion(self):
  s,_=self.request('POST','/certificates',{},self.student);self.assertEqual(s,409)
  user=self.student['data']['userID']
  with server.conn() as c:
   for _ in range(20):
    q=server.ident();c.execute('INSERT INTO learning_items VALUES(?,?,?,?,?,?,?)',(q,user,'quiz','Matematik','Konu',json.dumps(self.fixture('quiz')),server.stamp()));c.execute('INSERT INTO quiz_results VALUES(?,?,?,?,?,?)',(q,user,4,5,'[0,1,2,3,0]',server.stamp()))
  s,result=self.request('POST','/certificates',{},self.student);self.assertEqual(s,200);cert=result['certificates'][0]
  s,verified=self.request('GET','/certificates/verify/'+cert['token']);self.assertEqual(s,200);self.assertFalse(verified['accredited']);self.assertNotIn('email',verified)
  _,again=self.request('POST','/certificates',{},self.student);self.assertEqual(len(again['certificates']),1)
  self.request('DELETE','/me',auth=self.student);s,_=self.request('GET','/certificates/verify/'+cert['token']);self.assertEqual(s,404)
 def test_consent_validation_quota_and_saved_notes(self):
  s,_=self.request('POST','/ai/quiz',{'subject':'Matematik','topic':'Konu'},self.student);self.assertEqual(s,422)
  with server.conn() as c:c.execute('INSERT INTO ai_usage VALUES(?,?,20)',(self.student['data']['userID'],server.stamp()[:10]))
  s,_=self.generate();self.assertEqual(s,429)
  s,value=self.request('POST','/learning/notes',{'title':'Notum','text':'Birlikte çalıştığım konudaki kendi notum.','subject':'Matematik','topic':'Fonksiyonlar'},self.student);self.assertEqual(s,200);_,saved=self.request('GET','/learning/items/'+value['items'][0]['id'],auth=self.student);self.assertEqual(saved['content']['summary'],'Birlikte çalıştığım konudaki kendi notum.')
 def test_rating_requires_completed_student_session(self):
  self.approve_tutor();_,value=self.booking();bid=value['sessions'][-1]['id']
  s,_=self.request('POST','/bookings/'+bid+'/rating',{'stars':5,'review':'Faydalı'},self.student);self.assertEqual(s,403)
  with server.conn() as c:c.execute("UPDATE bookings SET status='completed' WHERE id=?",(bid,))
  s,_=self.request('POST','/bookings/'+bid+'/rating',{'stars':5,'review':'Faydalı'},self.tutor);self.assertEqual(s,403)
  s,_=self.request('POST','/bookings/'+bid+'/rating',{'stars':True},self.student);self.assertEqual(s,422)
  s,r=self.request('POST','/bookings/'+bid+'/rating',{'stars':5,'review':'Faydalı'},self.student);self.assertEqual(s,200);self.assertEqual(r['count'],1)
  _,r=self.request('POST','/bookings/'+bid+'/rating',{'stars':4,'review':'İyi'},self.student);self.assertEqual(r['average'],4);self.assertEqual(r['count'],1)
 def test_rating_distribution_covers_all_reviews_and_marks_only_owner(self):
  import uuid
  self.approve_tutor();_,value=self.booking();bid=value['sessions'][-1]['id']
  student=self.student['data']['userID'];tutor=self.tutor['data']['userID']
  with server.conn() as c:c.execute("UPDATE bookings SET status='completed' WHERE id=?",(bid,))
  status,_=self.request('POST','/bookings/'+bid+'/rating',{'stars':4,'review':'İyi bir oturum.'},self.student);self.assertEqual(status,200)
  with server.conn() as c:
   original=dict(c.execute('SELECT * FROM bookings WHERE id=?',(bid,)).fetchone())
   for _ in range(30):
    booking=dict(original);booking['id']=str(uuid.uuid4())
    c.execute('INSERT INTO bookings ('+','.join(booking)+') VALUES('+','.join('?' for _ in booking)+')',list(booking.values()))
    c.execute('INSERT INTO tutor_ratings VALUES(?,?,?,?,?,?)',(booking['id'],student,tutor,5,'Başka bir tamamlanan oturum.',server.stamp()))
  status,result=self.request('GET','/tutors/'+tutor+'/ratings',auth=self.student)
  self.assertEqual(status,200);self.assertEqual(result['count'],31);self.assertEqual(len(result['reviews']),30)
  self.assertEqual(result['distribution'],{'4':1,'5':30});self.assertTrue(all(r['isMine'] for r in result['reviews']))
  _,other=self.request('GET','/tutors/'+tutor+'/ratings',auth=self.stranger);self.assertTrue(all(not r['isMine'] for r in other['reviews']))
  self.request('POST','/bookings/'+bid+'/rating',{'stars':2,'review':'Güncel yorum.'},self.student)
  _,updated=self.request('GET','/tutors/'+tutor+'/ratings',auth=self.student)
  self.assertEqual(updated['count'],31);self.assertEqual(updated['distribution'],{'2':1,'5':30})
 def test_plan_and_note_generation_persisted(self):
  for kind in ['plan','notes']:
   s,item=self.generate(kind);self.assertEqual(s,200,item)
   s,loaded=self.request('GET','/learning/items/'+item['id'],auth=self.student);self.assertEqual(s,200);self.assertEqual(loaded['kind'],kind)
  _,snapshot=self.request('GET','/me',auth=self.student);self.assertEqual(len(snapshot['plan']['steps']),3)
 def test_samples_receive_test_bookings_and_labeled_chats(self):
  self.approve_tutor()
  with server.conn() as c:c.execute('INSERT INTO sample_users VALUES(?)',(self.tutor['data']['userID'],))
  s,r=self.booking();self.assertEqual(s,200,r);self.assertEqual(r['sessions'][-1]['status'],'Planlandı')
  s,r=self.request('POST','/conversations',{'peerID':self.tutor['data']['userID']},self.student);self.assertEqual(s,200,r);self.assertEqual(r['status'],'accepted');self.assertIn('örnek sohbet',r['messages'][0]['text']);s,_=self.request('POST','/conversations/'+r['id']+'/messages',{'text':'Örnek merhaba','kind':'text'},self.student);self.assertEqual(s,200)
  _,people=self.request('GET','/tutors',auth=self.student);self.assertTrue(next(p for p in people if p['id']==self.tutor['data']['userID'])['isSample'])
 def test_invalid_model_output_is_rejected(self):
  for data in [{'title':'Quiz','questions':[]},{'title':'Quiz','questions':[{'prompt':'Soru','options':['a','b','c','d'],'correct':True,'explanation':'Neden'}]*5}]:
   with self.assertRaises(server.APIError):learning.validate('quiz',data,15)
 def test_written_owner_consent_hidden_rubric_and_saved_result(self):
  status,item=self.generate('written');self.assertEqual(status,200,item);qid=item['id']
  self.assertNotIn('expected',item['content']['questions'][0]);self.assertEqual(item['content']['questions'][0]['options'],[])
  status,_=self.request('POST','/written-quizzes/'+qid+'/submit',{'answers':['Çözüm']*5,'aiConsent':True},self.stranger);self.assertEqual(status,404)
  status,_=self.request('POST','/written-quizzes/'+qid+'/submit',{'answers':['Çözüm']*5},self.student);self.assertEqual(status,422)
  with patch.object(learning,'provider',return_value={'grades':[{'score':2,'feedback':'Çözüm açık.'}]*5}) as provider:
   status,result=self.request('POST','/written-quizzes/'+qid+'/submit',{'answers':['Önce içteki işlemi çözerim.']*5,'aiConsent':True},self.student);self.assertEqual(status,200,result);self.assertEqual(result['score'],10);self.assertEqual(result['completedLessons'],1)
   status,again=self.request('POST','/written-quizzes/'+qid+'/submit',{},self.student);self.assertEqual(status,200);self.assertEqual(again,result);self.assertEqual(provider.call_count,1)
  _,stored=self.request('GET','/written-quizzes/'+qid+'/result',auth=self.student);self.assertEqual(stored['result'],result)
  status,_=self.request('GET','/written-quizzes/'+qid+'/result',auth=self.stranger);self.assertEqual(status,404)
  _,summary=self.request('GET','/learning',auth=self.student);self.assertEqual(summary['stats']['accuracy'],100);self.assertEqual(summary['stats']['attempts'],1);self.assertEqual(sum(d['count'] for d in summary['stats']['weekly']),1)
 def test_written_invalid_grading_does_not_award_credit(self):
  _,item=self.generate('written');qid=item['id']
  for grades in [[],[{'score':True,'feedback':'x'}]*5,[{'score':3,'feedback':'x'}]*5]:
   with patch.object(learning,'provider',return_value={'grades':grades}):
    status,_=self.request('POST','/written-quizzes/'+qid+'/submit',{'answers':['Cevap']*5,'aiConsent':True},self.student);self.assertEqual(status,502)
  _,summary=self.request('GET','/learning',auth=self.student);self.assertEqual(summary['completedLessons'],0)
 def test_lesson_context_chat_owner_sequence_export_and_deletion(self):
  _,item=self.generate('lesson');lid=item['id']
  status,_=self.request('GET','/lessons/'+lid+'/messages',auth=self.stranger);self.assertEqual(status,404)
  status,_=self.request('POST','/lessons/'+lid+'/messages',{'question':'Bir örnek?','turn':0},self.student);self.assertEqual(status,422)
  with patch.object(learning,'provider',return_value={'answer':'Önce g, sonra f. Sen dene.'}) as provider:
   status,result=self.request('POST','/lessons/'+lid+'/messages',{'question':'Bir örnek?','turn':0,'aiConsent':True},self.student);self.assertEqual(status,200,result);self.assertEqual(len(result['messages']),1)
   self.assertEqual(provider.call_args.args[2]['lesson']['title'],'Ders');self.assertNotIn('profile',provider.call_args.args[2])
   status,_=self.request('POST','/lessons/'+lid+'/messages',{'question':'Tekrar?','turn':0,'aiConsent':True},self.student);self.assertEqual(status,409);self.assertEqual(provider.call_count,1)
  _,export=self.request('GET','/me/export',auth=self.student);self.assertEqual(export['lessonMessages'][0]['answer'],'Önce g, sonra f. Sen dene.')
  _,summary=self.request('GET','/learning',auth=self.student);self.assertEqual(summary['completedLessons'],0)
  self.request('DELETE','/me',auth=self.student)
  with server.conn() as c:self.assertEqual(c.execute('SELECT COUNT(*) FROM lesson_messages WHERE lesson_id=?',(lid,)).fetchone()[0],0)
 def test_teacher_validation_and_message_limit(self):
  for kind in ('lesson','written'):
   with self.assertRaises(server.APIError):learning.validate(kind,{'title':'a','sections':[],'questions':[]},15)
  _,item=self.generate('lesson');lid=item['id']
  with server.conn() as c:
   for i in range(12):c.execute('INSERT INTO lesson_messages VALUES(?,?,?,?,?)',(lid,i,'Soru','Cevap',server.stamp()))
  status,_=self.request('POST','/lessons/'+lid+'/messages',{'question':'Yeni soru','turn':12,'aiConsent':True},self.student);self.assertEqual(status,409)
 def test_question_review_rejects_unverified_content(self):
  with patch.dict(learning.os.environ,{'OPENROUTER_API_KEY':'fixture-key'}), patch.object(learning,'provider',side_effect=[self.fixture('quiz'),{'verified':False}]):
   with self.assertRaises(server.APIError):learning.generate('test-user','quiz','Matematik','Konu')
  with patch.dict(learning.os.environ,{'OPENROUTER_API_KEY':'fixture-key'}), patch.object(learning,'provider',side_effect=[self.fixture('quiz'),{'verified':True,'content':self.fixture('quiz')}]):
   result=learning.generate('test-user','quiz','Matematik','Konu');self.assertEqual(len(result['questions']),5)
 def test_ai_jobs_are_owner_scoped_and_recoverable(self):
  import time
  with patch.object(learning,'generate',return_value=self.fixture('lesson')):
   status,job=self.request('POST','/ai/jobs',{'path':'/ai/lesson','payload':{'aiConsent':True,'subject':'Matematik','topic':'Fonksiyonlar','duration':15}},self.student);self.assertEqual(status,200,job)
   for _ in range(30):
    _,job=self.request('GET','/ai/jobs/'+job['id'],auth=self.student)
    if job['status'] in ('succeeded','failed'):break
    time.sleep(.03)
   self.assertEqual(job['status'],'succeeded',job);self.assertEqual(job['result']['kind'],'lesson')
  status,_=self.request('GET','/ai/jobs/'+job['id'],auth=self.stranger);self.assertEqual(status,404)
  status,_=self.request('POST','/ai/jobs',{'path':'/bookings','payload':{'aiConsent':True}},self.student);self.assertEqual(status,422)
  status,_=self.request('POST','/ai/jobs',{'path':'/ai/quiz','payload':{}},self.student);self.assertEqual(status,422)
 def test_regular_users_can_receive_and_accept_bookings(self):
  status,r=self.booking();self.assertEqual(status,200,r);bid=r['sessions'][-1]['id']
  status,r=self.request('POST','/bookings/'+bid+'/accept',{},self.tutor);self.assertEqual(status,200,r);self.assertEqual(r['sessions'][-1]['status'],'Planlandı')

 def test_library_bookmarks_are_owned_idempotent_and_exported(self):
  _,value=self.generate('notes');iid=value['id']
  s,library=self.request('PUT','/learning/bookmarks/'+iid,{},self.student);self.assertEqual(s,200);self.assertIn(iid,library['bookmarkedIDs'])
  _,again=self.request('PUT','/learning/bookmarks/'+iid,{},self.student);self.assertEqual(again['bookmarkedIDs'].count(iid),1)
  s,_=self.request('PUT','/learning/bookmarks/'+iid,{},self.stranger);self.assertEqual(s,404)
  _,other=self.request('GET','/learning/library',auth=self.stranger);self.assertNotIn(iid,other['bookmarkedIDs']);self.assertFalse(other['items'])
  _,export=self.request('GET','/me/export',auth=self.student);self.assertEqual(export['learningBookmarks'][0]['item_id'],iid)
  _,removed=self.request('DELETE','/learning/bookmarks/'+iid,auth=self.student);self.assertNotIn(iid,removed['bookmarkedIDs'])
 def test_focus_time_pause_resume_ownership_and_completion(self):
  from datetime import timedelta
  current=[server.now()]
  with patch.dict(learning.A,{'now':lambda:current[0],'stamp':lambda:server.stamp(current[0])}):
   p={'subject':'Matematik','topic':'Fonksiyonlar','duration':5}
   s,value=self.request('POST','/focus-sessions',p,self.student);self.assertEqual(s,200,value);fid=value['sessions'][0]['id']
   _,duplicate=self.request('POST','/focus-sessions',p,self.student);self.assertEqual(duplicate['sessions'][0]['id'],fid)
   s,_=self.request('POST','/focus-sessions',dict(p,topic='Başka konu'),self.student);self.assertEqual(s,409)
   s,_=self.request('POST','/focus-sessions/'+fid+'/pause',{},self.stranger);self.assertEqual(s,404)
   current[0]+=timedelta(seconds=80);_,paused=self.request('POST','/focus-sessions/'+fid+'/pause',{},self.student);self.assertEqual(paused['sessions'][0]['elapsedSeconds'],80)
   current[0]+=timedelta(seconds=100);_,still=self.request('GET','/focus-sessions',auth=self.student);self.assertEqual(still['sessions'][0]['elapsedSeconds'],80)
   self.request('POST','/focus-sessions/'+fid+'/resume',{},self.student);current[0]+=timedelta(seconds=20)
   _,done=self.request('POST','/focus-sessions/'+fid+'/complete',{'note':'Kendi notum'},self.student);record=done['sessions'][0];self.assertEqual(record['elapsedSeconds'],100);self.assertEqual(record['note'],'Kendi notum');self.assertEqual(record['status'],'completed')
   _,retry=self.request('POST','/focus-sessions/'+fid+'/complete',{'note':'Farklı'},self.student);self.assertEqual(retry['sessions'][0],record)
   _,progress=self.request('GET','/learning',auth=self.student);self.assertEqual(progress['completedLessons'],0)
   _,export=self.request('GET','/me/export',auth=self.student);self.assertEqual(len(export['focusSessions']),1)
   self.request('DELETE','/me',auth=self.student)
   with server.conn() as c:self.assertEqual(c.execute('SELECT COUNT(*) FROM focus_sessions WHERE id=?',(fid,)).fetchone()[0],0)
 def test_focus_validation_cancellation_and_duration_cap(self):
  from datetime import timedelta
  current=[server.now()]
  with patch.dict(learning.A,{'now':lambda:current[0],'stamp':lambda:server.stamp(current[0])}):
   p={'subject':'Matematik','topic':'Konu','duration':5}
   for duration in (True,0,500):
    s,_=self.request('POST','/focus-sessions',dict(p,duration=duration),self.student);self.assertEqual(s,422)
   _,created=self.request('POST','/focus-sessions',p,self.student);fid=created['sessions'][0]['id']
   s,_=self.request('POST','/focus-sessions/'+fid+'/complete',{},self.student);self.assertEqual(s,409)
   current[0]+=timedelta(seconds=400);_,value=self.request('GET','/focus-sessions',auth=self.student);self.assertEqual(value['sessions'][0]['elapsedSeconds'],300)
   _,cancelled=self.request('POST','/focus-sessions/'+fid+'/cancel',{},self.student);self.assertEqual(cancelled['sessions'][0]['status'],'cancelled')
   s,_=self.request('POST','/focus-sessions/'+fid+'/resume',{},self.student);self.assertEqual(s,409)

if __name__=='__main__':unittest.main(verbosity=2)
