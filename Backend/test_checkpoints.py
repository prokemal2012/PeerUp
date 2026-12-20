import json,unittest
from test_courses import CourseTests
import server
class CheckpointTests(CourseTests):
 def special(self,c,kind):return f"/courses/{c['id']}/checkpoints/{c['units'][0]['id']}/{kind}"
 def complete(self,c,start=0,end=None):
  for lesson in c['lessons'][start:end]:
   status,result=self.request('POST',f"/courses/{c['id']}/lessons/{lesson['id']}/submit",{'answers':[0,0,0]},self.student)
   self.assertEqual(status,200,result)
  return result['course']
 def test_checkpoint_unlock_ownership_and_answer_redaction(self):
  _,course=self.create();review=self.special(course,'review')
  self.assertEqual(len(course['checkpoints']),4)
  status,_=self.request('GET',review,auth=self.stranger);self.assertEqual(status,404)
  status,_=self.request('GET',review,auth=self.student);self.assertEqual(status,409)
  course=self.complete(course,end=3)
  self.assertFalse(next(s for s in course['checkpoints'] if s['kind']=='review')['locked'])
  self.assertTrue(next(s for s in course['checkpoints'] if s['kind']=='mastery')['locked'])
  status,quiz=self.request('GET',review,auth=self.student);self.assertEqual(status,200,quiz)
  self.assertTrue(quiz['questions']);self.assertNotIn('correct',quiz['questions'][0]);self.assertNotIn('explanation',quiz['questions'][0])
  self.assertTrue(all(len(q['options'])==4 for q in quiz['questions']))
  status,_=self.request('POST',review+'/submit',{'revision':'stale','answers':[0]*len(quiz['questions'])},self.student);self.assertEqual(status,409)
  status,_=self.request('POST',review+'/submit',{'revision':quiz['revision'],'answers':[True]*len(quiz['questions'])},self.student);self.assertEqual(status,422)
 def test_checkpoint_best_score_is_durable_without_double_lesson_credit(self):
  _,course=self.create();course=self.complete(course);path=self.special(course,'mastery')
  _,before=self.request('GET','/learning',auth=self.student)
  _,quiz=self.request('GET',path,auth=self.student)
  # The correct answer in this fixture is '4', independently of option rotation.
  answers=[q['options'].index('4') for q in quiz['questions']]
  status,result=self.request('POST',path+'/submit',{'revision':quiz['revision'],'answers':answers},self.student)
  self.assertEqual(status,200,result);self.assertTrue(result['passed']);self.assertEqual(result['course']['completedLessons'],6)
  _,again=self.request('POST',path+'/submit',{'revision':quiz['revision'],'answers':[(a+1)%4 for a in answers]},self.student)
  self.assertFalse(again['passed']);state=next(s for s in again['course']['checkpoints'] if s['kind']=='mastery');self.assertTrue(state['completed']);self.assertEqual(state['score'],len(answers))
  _,reopened=self.request('GET',path,auth=self.student);self.assertTrue(reopened['checkpoint']['completed'])
  _,after=self.request('GET','/learning',auth=self.student);self.assertEqual(before['completedLessons'],after['completedLessons'])
  _,export=self.request('GET','/me/export',auth=self.student);self.assertEqual(len(export['courseCheckpointResults']),1)
  uid=self.student['data']['userID'];self.request('DELETE','/me',auth=self.student)
  with server.conn() as db:self.assertEqual(db.execute('SELECT COUNT(*) FROM course_checkpoint_results WHERE user_id=?',(uid,)).fetchone()[0],0)
 def test_finish_and_treasure_require_real_completion_and_use_course_content(self):
  _,course=self.create()
  for kind in ('finish','treasure'):
   status,_=self.request('GET',self.special(course,kind),auth=self.student);self.assertEqual(status,409)
  course=self.complete(course)
  for kind in ('finish','treasure'):
   status,summary=self.request('GET',self.special(course,kind),auth=self.student);self.assertEqual(status,200,summary);self.assertEqual(summary['completedLessons'],6);self.assertEqual(len(summary['lessons']),6);self.assertTrue(summary['points']);self.assertNotIn('questions',summary)
   status,_=self.request('POST',self.special(course,kind)+'/submit',{},self.student);self.assertEqual(status,422)
  status,_=self.request('GET',self.special(course,'unknown'),auth=self.student);self.assertEqual(status,404)
if __name__=='__main__':unittest.main()
