import copy
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from datetime import timedelta
import server


class LessonRecapTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.env = patch.dict(os.environ, {'PEERUP_ALLOW_LOCAL_TEST_AUTH': '1', 'CLERK_ISSUER_URL': ''}); cls.env.start()
        cls.temp = tempfile.TemporaryDirectory(); server.init_db(Path(cls.temp.name) / 'recaps.sqlite')
        cls.users = []; cls.tokens = []
        with server.conn() as c:
            for role in ['student', 'tutor', 'student']:
                uid = server.ident(); cls.users.append(uid)
                c.execute('INSERT INTO users VALUES(?,?,?,?,?,?,?)', (uid, uid+'@fixture.local', 'test-only', role,
                          json.dumps({'name': role, 'grade': 11, 'needs': ['Matematik'], 'offers': [], 'days': server.DAYS, 'start': '09:00', 'end': '18:00', 'format': 'Çevrim içi'}), server.stamp(), 'fixture'))
                cls.tokens.append(server.issue_token(c, uid))

    @classmethod
    def tearDownClass(cls):
        server.learning.stop_workers(); server.database.close_pools(); cls.temp.cleanup(); cls.env.stop()

    def setUp(self):
        self.bid = server.ident(); self.task = server.ident()
        with server.conn() as c:
            c.execute('INSERT INTO bookings VALUES(?,?,?,?,?,?,?,?,?,?,?)', (self.bid, self.users[0], self.users[1],
                'Matematik', 'Denklemler', server.stamp(server.now()-timedelta(days=1)), 45, 'Çevrim içi', 'completed', server.stamp(), server.stamp()))
            c.execute('INSERT INTO reflections(booking_id,user_id,notes,reflection) VALUES(?,?,?,?)',
                      (self.bid,self.users[0],'Private fixture note','Private fixture reflection'))
        self.path = '/bookings/' + self.bid + '/recap'
        self.draft = {'summary': 'Denklemde dengeyi korumayı öğrendik.', 'takeaways': ['İki tarafa aynı işlemi uygula.'],
                      'feedback': 'Çözümünü yerine koyarak kontrol et.', 'tasks': [{'id': self.task, 'title': 'Beş soru çöz.'}]}

    def call(self, method='GET', suffix='', payload=None, who=0):
        return server.route(method, self.path+suffix, payload or {}, {'Authorization': 'Bearer '+self.tokens[who]})

    def save(self, publish=True, revision=0, draft=None):
        return self.call('PUT', payload={'draft': draft or self.draft, 'publish': publish, 'revision': revision}, who=1)

    def fails(self, status, action):
        with self.assertRaises(server.APIError) as caught: action()
        self.assertEqual(caught.exception.status,status)

    def test_participants_only_and_no_private_reflection_leak(self):
        self.save()
        self.fails(404, lambda: self.call(who=2))
        self.fails(403, lambda: self.call('PUT',payload={'draft': self.draft,'publish':True,'revision':1}))
        result = json.dumps(self.call(who=1))
        self.assertNotIn('Private fixture', result)

    def test_draft_is_private_and_published_version_remains_while_editing(self):
        first=self.save(False); self.assertFalse(first['isPublished'])
        learner=self.call(); self.assertIsNone(learner['draft']); self.assertIsNone(learner['content'])
        self.save(True,1)
        draft=copy.deepcopy(self.draft);draft['summary']='Unpublished revision.'
        self.save(False,2,draft)
        self.assertEqual(self.call()['content']['summary'],self.draft['summary'])
        self.assertEqual(self.call(who=1)['draft']['summary'],'Unpublished revision.')
        self.assertEqual(self.call()['revision'],2)

    def test_conflicting_editor_does_not_overwrite_published_content(self):
        self.save(); stale=copy.deepcopy(self.draft);stale['summary']='Stale content'
        self.fails(409,lambda:self.save(True,0,stale))
        self.assertEqual(self.call()['content']['summary'],self.draft['summary'])

    def test_learner_tasks_persist_and_tutor_can_view_but_not_change_them(self):
        self.save()
        result=self.call('PATCH','/tasks/'+self.task,{'done':True})
        self.assertTrue(result['content']['tasks'][0]['done'])
        self.assertTrue(self.call(who=1)['content']['tasks'][0]['done'])
        self.fails(403, lambda:self.call('PATCH','/tasks/'+self.task,{'done':False},1))
        self.fails(404, lambda:self.call('PATCH','/tasks/'+self.task,{'done':False},2))
        self.save(True,1)
        self.assertTrue(self.call()['content']['tasks'][0]['done'])

    def test_replaced_tasks_retire_completion_and_cannot_be_toggled(self):
        self.save();self.call('PATCH','/tasks/'+self.task,{'done':True})
        new=copy.deepcopy(self.draft);new['tasks'][0]['id']=server.ident();self.save(True,1,new)
        self.fails(404,lambda:self.call('PATCH','/tasks/'+self.task,{'done':True}))
        self.assertFalse(self.call()['content']['tasks'][0]['done'])

    def test_note_is_shared_only_with_the_booked_tutor(self):
        self.save(); self.call('POST','/note',{'note':'İkinci sorunun son adımında takıldım.'})
        self.assertIn('İkinci',self.call(who=1)['learnerNote'])
        self.fails(403,lambda:self.call('POST','/note',{'note':'override'},1))
        self.fails(404,lambda:self.call(who=2))

    def test_unpublished_and_uncompleted_sessions_cannot_accept_work(self):
        self.fails(409,lambda:self.call('PATCH','/tasks/'+self.task,{'done':True}))
        with server.conn() as c:c.execute("UPDATE bookings SET status='confirmed' WHERE id=?",(self.bid,))
        self.fails(409,lambda:self.save())
        self.fails(409,lambda:self.call())

    def test_validation_limits_and_duplicate_tasks(self):
        for draft in [dict(self.draft,summary=''),dict(self.draft,takeaways=[]),
                      dict(self.draft,tasks=self.draft['tasks']*2),dict(self.draft,tasks=[{'id':'not-uuid','title':'x'}]),
                      dict(self.draft,takeaways=['x']*9),dict(self.draft,summary='x'*4001)]:
            self.fails(422,lambda d=draft:self.save(draft=d))

    def test_blocked_peers_keep_history_but_cannot_send_new_content(self):
        self.save()
        with server.conn() as c:c.execute('INSERT INTO blocks VALUES(?,?)',(self.users[0],self.users[1]))
        try:
            self.assertTrue(self.call()['isPublished'])
            self.fails(403,lambda:self.call('POST','/note',{'note':'new'}))
            self.fails(403,lambda:self.save(revision=1))
        finally:
            with server.conn() as c:c.execute('DELETE FROM blocks WHERE user_id=? AND peer_id=?',(self.users[0],self.users[1]))




    def test_export_respects_draft_visibility_and_includes_homework(self):
        self.save()
        self.call('PATCH','/tasks/'+self.task,{'done':True})
        draft=copy.deepcopy(self.draft);draft['summary']='Tutor-only draft.'
        self.save(False,1,draft)
        learner=server.route('GET','/me/export',{}, {'Authorization':'Bearer '+self.tokens[0]})
        tutor=server.route('GET','/me/export',{}, {'Authorization':'Bearer '+self.tokens[1]})
        one=next(r for r in learner['lessonRecaps'] if r['bookingID']==self.bid)
        two=next(r for r in tutor['lessonRecaps'] if r['bookingID']==self.bid)
        self.assertIsNone(one['draft']);self.assertTrue(one['content']['tasks'][0]['done'])
        self.assertEqual(two['draft']['summary'],'Tutor-only draft.')
        self.assertEqual(one['updatedAt'],one['publishedAt'])
