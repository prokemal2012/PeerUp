import unittest, base64
from test_server import APIIntegrationTests as Base
import server
class SocialIntegrationTests(unittest.TestCase):
    setUpClass=classmethod(Base.setUpClass.__func__)
    tearDownClass=classmethod(Base.tearDownClass.__func__)
    setUp=Base.setUp
    request=Base.request
    register=Base.register
    approve_tutor=Base.approve_tutor
    booking=Base.booking
    photo='/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAAIAAgDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDr6KKK+jPJP//Z'
    def social(self,auth):return self.request('GET','/me/social',auth=auth)[1]
    def upload(self,auth):
        s,r=self.request('POST','/media',{'kind':'image','mime':'image/jpeg','data':self.photo},auth);self.assertEqual(s,200,r);return r['id']
    def test_banner_presets_legacy_roundtrip_and_invalid_values(self):
        profile=self.social(self.student)['profile'];self.assertEqual(profile['bannerID'],'sky')
        for banner in ('coast','dawn','ink','christmas','halloween','summer','winter','spring','math','science','english','music','space','sky'):
            profile['bannerID']=banner
            status,result=self.request('PATCH','/me/social',profile,self.student)
            self.assertEqual(status,200,result);self.assertEqual(result['profile']['bannerID'],banner)
        del profile['bannerID']
        status,result=self.request('PATCH','/me/social',profile,self.student)
        self.assertEqual(status,200);self.assertEqual(result['profile']['bannerID'],'sky')
        for bad in ('unknown','../image',False,{},[]):
            profile['bannerID']=bad;status,_=self.request('PATCH','/me/social',profile,self.student);self.assertEqual(status,422)
        self.assertEqual(self.social(self.student)['profile']['bannerID'],'sky')
        profile['bannerID']=None;profile['coverID']=self.upload(self.student)
        status,result=self.request('PATCH','/me/social',profile,self.student);self.assertEqual(status,200);self.assertIsNone(result['profile']['bannerID']);self.assertTrue(result['profile']['coverID'])
    def test_new_pip_banner_collection_persists_and_rejects_unknown_ids(self):
        profile=self.social(self.student)['profile']
        for name in ['sky','autumn','night','spring','garden','coast','istanbul','winter','lanterns','forest','study','holiday','paris','mountain','space','victory','rest','lake','dream','graduation']:
            banner='pip-'+name;profile['bannerID']=banner
            status,result=self.request('PATCH','/me/social',profile,self.student)
            self.assertEqual(status,200,result);self.assertEqual(result['profile']['bannerID'],banner)
            self.assertEqual(self.social(self.student)['profile']['bannerID'],banner)
        profile['bannerID']='pip-unknown'
        status,_=self.request('PATCH','/me/social',profile,self.student)
        self.assertEqual(status,422)
        self.assertEqual(self.social(self.student)['profile']['bannerID'],'pip-graduation')

    def test_public_learning_counts_are_aggregated_and_private_goals_hidden(self):
        uid=self.student['data']['userID'];cid=server.ident();lid=server.ident()
        with server.conn() as c:
            c.execute('INSERT INTO learning_courses VALUES(?,?,?,?,?,?,?,?)',(cid,uid,'Matematik','Private goal', 'Başlangıç',10,'{"lessons":[{"id":"'+lid+'"}]}',server.stamp()))
            c.execute('INSERT INTO course_results VALUES(?,?,?,?,?,?,?)',(cid,lid,uid,3,3,'[0,0,0]',server.stamp()))
        status,result=self.request('GET','/profiles/'+uid,auth=self.stranger)
        self.assertEqual(status,200,result);self.assertEqual(result['learning']['completedLessons'],1);self.assertEqual(result['learning']['completedCourses'],1);self.assertEqual(result['learning']['activeDays'],1)
        self.assertEqual(sum(x['count'] for x in result['learning']['weekly']),1);self.assertEqual(len(result['learning']['weekly']),7);self.assertNotIn('Private goal',str(result));self.assertNotIn('answers',result);self.assertTrue(result['joinedAt'])
    def test_rich_profile_media_privacy_and_following(self):
        mid=self.upload(self.student);p=self.social(self.student)['profile'];p.update(bio='My learning README',avatarID=mid,blocks=[{'id':'b1','kind':'text','title':'Today','content':'**Functions**'},{'id':'b2','kind':'embed','title':'Clip','content':'https://example.com/clip.mp4'}])
        s,r=self.request('PATCH','/me/social',p,self.student);self.assertEqual(s,200,r);uid=r['id'];self.assertIn('hello',[x['id'] for x in r['achievements'] if x['earnedAt']])
        s,r=self.request('GET','/profiles/'+uid,auth=self.stranger);self.assertEqual(s,200);self.assertNotIn('email',r);self.assertNotIn('notes',r)
        s,_=self.request('GET','/media/'+mid,auth=self.stranger);self.assertEqual(s,200)
        foreign=self.upload(self.stranger);p['avatarID']=foreign;s,_=self.request('PATCH','/me/social',p,self.student);self.assertEqual(s,422);p['avatarID']=mid
        p['featuredBadges']=['mentor'];s,_=self.request('PATCH','/me/social',p,self.student);self.assertEqual(s,422);p['featuredBadges']=[]
        p['blocks'][1]['content']='javascript:alert(1)';s,_=self.request('PATCH','/me/social',p,self.student);self.assertEqual(s,422);p['blocks']=[]
        s,r=self.request('POST','/follow/'+uid,{},self.stranger);self.assertEqual(s,200);self.assertTrue(r['isFollowing']);self.assertEqual(r['followers'],1)
        self.request('POST','/follow/'+uid,{},self.stranger);self.assertEqual(self.social(self.student)['followers'],1)
        p['discoverable']=False;self.request('PATCH','/me/social',p,self.student)
        s,_=self.request('GET','/profiles/'+uid,auth=self.stranger);self.assertEqual(s,404)
        s,_=self.request('GET','/media/'+mid,auth=self.stranger);self.assertEqual(s,404)
    def test_message_consent_participants_media_and_blocking(self):
        peer=self.tutor['data']['userID'];s,c=self.request('POST','/conversations',{'peerID':peer},self.student);self.assertEqual(s,200);cid=c['id'];self.assertEqual(c['status'],'pending')
        self.request('POST','/conversations/'+cid+'/messages',{'kind':'text','text':'Hello'},self.student)
        s,_=self.request('POST','/conversations/'+cid+'/messages',{'kind':'text','text':'Again'},self.student);self.assertEqual(s,403)
        s,_=self.request('GET','/conversations/'+cid,auth=self.stranger);self.assertEqual(s,404)
        s,_=self.request('POST','/conversations/'+cid+'/accept',{},self.student);self.assertEqual(s,409)
        s,c=self.request('POST','/conversations/'+cid+'/accept',{},self.tutor);self.assertEqual(s,200);self.assertEqual(c['status'],'accepted')
        mid=self.upload(self.student);s,c=self.request('POST','/conversations/'+cid+'/messages',{'kind':'image','text':'','mediaID':mid},self.student);self.assertEqual(s,200)
        s,_=self.request('GET','/media/'+mid,auth=self.tutor);self.assertEqual(s,200)
        s,_=self.request('GET','/media/'+mid,auth=self.stranger);self.assertEqual(s,404)
        self.request('POST','/blocks/'+peer,{},self.student)
        s,_=self.request('GET','/conversations/'+cid,auth=self.tutor);self.assertEqual(s,403)
        s,_=self.request('GET','/media/'+mid,auth=self.tutor);self.assertEqual(s,404)
    def test_call_invitation_acceptance_secrets_and_end(self):
        peer=self.tutor['data']['userID'];_,c=self.request('POST','/conversations',{'peerID':peer},self.student);cid=c['id']
        s,_=self.request('POST','/conversations/'+cid+'/call',{'kind':'video'},self.student);self.assertEqual(s,403)
        self.request('POST','/conversations/'+cid+'/accept',{},self.tutor)
        s,c=self.request('POST','/conversations/'+cid+'/call',{'kind':'video'},self.student);self.assertEqual(s,200);call=c['calls'][0];self.assertIsNone(call['secret'])
        s,_=self.request('POST','/calls/'+call['id']+'/accept',{},self.student);self.assertEqual(s,409)
        s,_=self.request('POST','/calls/'+call['id']+'/accept',{},self.stranger);self.assertEqual(s,404)
        s,c=self.request('POST','/calls/'+call['id']+'/accept',{},self.tutor);self.assertEqual(s,200);self.assertTrue(c['calls'][0]['secret'])
        _,caller=self.request('GET','/conversations/'+cid,auth=self.student);self.assertEqual(caller['calls'][0]['secret'],c['calls'][0]['secret'])
        s,_=self.request('POST','/conversations/'+cid+'/call',{'kind':'voice'},self.student);self.assertEqual(s,409)
        s,c=self.request('POST','/calls/'+call['id']+'/end',{},self.student);self.assertEqual(s,200);self.assertEqual(c['calls'][0]['status'],'ended');self.assertIsNone(c['calls'][0]['secret'])
    def test_earned_badges_leaderboard_opt_in_and_early_completion(self):
        self.approve_tutor();_,r=self.booking();bid=r['sessions'][-1]['id'];self.request('POST','/bookings/'+bid+'/accept',{},self.tutor)
        s,_=self.request('POST','/bookings/'+bid+'/complete',{},self.student);self.assertEqual(s,409)
        with server.conn() as c:c.execute('UPDATE bookings SET start=? WHERE id=?',(server.stamp(server.now()-server.timedelta(hours=1)),bid))
        self.request('POST','/bookings/'+bid+'/complete',{'feedback':'Useful'},self.student)
        s,b=self.request('GET','/me/achievements',auth=self.student);self.assertTrue(any(x['id']=='bridge' and x['earnedAt'] for x in b))
        s,board=self.request('GET','/leaderboard',auth=self.student);self.assertFalse(any(x['id']==self.student['data']['userID'] for x in board))
        p=self.social(self.student)['profile'];p['leaderboardOptIn']=True;self.request('PATCH','/me/social',p,self.student)
        _,board=self.request('GET','/leaderboard',auth=self.student);entry=next(x for x in board if x['id']==self.student['data']['userID']);self.assertEqual(entry['points'],100)
        self.request('POST','/bookings/'+bid+'/complete',{'feedback':'Updated'},self.student)
        _,board=self.request('GET','/leaderboard',auth=self.student);self.assertEqual(next(x for x in board if x['id']==self.student['data']['userID'])['points'],100)
    def test_delete_cascades_social_data_and_schedule_sync(self):
        self.approve_tutor();p=dict(self.profile);p['start']='08:00';p['end']='20:00';self.request('PATCH','/me/profile',p,self.tutor)
        _,tutors=self.request('GET','/tutors',auth=self.student);self.assertEqual(next(x for x in tutors if x['id']==self.tutor['data']['userID'])['time'],'08:00–20:00')
        mid=self.upload(self.student);self.request('POST','/follow/'+self.student['data']['userID'],{},self.stranger)
        _,c=self.request('POST','/conversations',{'peerID':self.tutor['data']['userID']},self.student)
        _,export=self.request('GET','/me/export',auth=self.student);self.assertIn('socialProfile',export);self.assertIn('conversations',export)
        self.request('DELETE','/me',{},self.student)
        s,_=self.request('GET','/media/'+mid,auth=self.stranger);self.assertEqual(s,404)
        s,_=self.request('GET','/conversations/'+c['id'],auth=self.tutor);self.assertEqual(s,404)
    def test_private_identity_unique_handles_and_preferences(self):
        p=dict(self.profile);p.update(realName='Private Full Name',age=16,username='student_handle',learningStyle='Görerek',preferredMinutes=45,preferredGoal=3)
        status,data=self.request('PATCH','/me/profile',p,self.student);self.assertEqual(status,200);self.assertEqual(data['profile']['realName'],'Private Full Name');self.assertEqual(data['weeklyGoal'],3)
        status,public=self.request('GET','/profiles/'+self.student['data']['userID'],auth=self.stranger);self.assertEqual(status,200);self.assertEqual(public['username'],'student_handle');self.assertNotIn('realName',public);self.assertNotIn('age',public);self.assertNotIn('Private Full Name',str(public))
        other=dict(self.profile);other['username']='STUDENT_HANDLE';status,_=self.request('PATCH','/me/profile',other,self.stranger);self.assertEqual(status,409)
        _,unchanged=self.request('GET','/me',auth=self.stranger);self.assertNotEqual(unchanged['profile'].get('username'),'student_handle')
        for k,v in [('age',True),('age',12),('age',100),('preferredMinutes',25),('username','bad/name')]:
            invalid=dict(p);invalid[k]=v;status,_=self.request('PATCH','/me/profile',invalid,self.student);self.assertEqual(status,422)
        _,changed=self.request('PUT','/me/goal',{'target':4},self.student);self.assertEqual(changed['profile']['preferredGoal'],4)
        self.request('DELETE','/me',{},self.student);status,_=self.request('PATCH','/me/profile',other,self.stranger);self.assertEqual(status,200)
if __name__=='__main__':unittest.main(verbosity=2)
