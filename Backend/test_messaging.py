"""Messaging tests use only a temporary database."""
import json, unittest
from concurrent.futures import ThreadPoolExecutor
from test_social import SocialIntegrationTests as F
import server
class MessagingTests(unittest.TestCase):
    setUpClass=classmethod(F.setUpClass.__func__)
    tearDownClass=classmethod(F.tearDownClass.__func__)
    setUp=F.setUp;request=F.request;register=F.register;upload=F.upload;photo=F.photo
    def open(self,accepted=True):
        status,c=self.request('POST','/conversations',{'peerID':self.tutor['data']['userID']},self.student);self.assertEqual(status,200,c)
        if accepted:
            status,c=self.request('POST','/conversations/'+c['id']+'/accept',{},self.tutor);self.assertEqual(status,200,c)
        return c['id']
    def test_pending_intro_retry(self):
        cid=self.open(False);path='/conversations/'+cid+'/messages';body={'kind':'text','text':'First hello','clientID':'intro-client-001'}
        first=self.request('POST',path,body,self.student);again=self.request('POST',path,body,self.student)
        self.assertEqual(first[0],200,first);self.assertEqual(again[0],200,again);self.assertEqual(len(again[1]['messages']),1)
        self.assertEqual(first[1]['messages'][0]['id'],again[1]['messages'][0]['id']);self.assertEqual(again[1]['messages'][0]['clientID'],body['clientID'])
        self.assertEqual(self.request('POST',path,dict(body,clientID='new-intro-002'),self.student)[0],403)
        self.assertEqual(self.request('POST',path,body,self.tutor)[0],403)
    def test_concurrent_retry_and_conflict(self):
        cid=self.open();path='/conversations/'+cid+'/messages';body={'kind':'text','text':'Safe retry','clientID':'concurrent-001'}
        with ThreadPoolExecutor(max_workers=4) as pool:replies=list(pool.map(lambda _:self.request('POST',path,body,self.student),range(4)))
        self.assertTrue(all(s==200 for s,_ in replies),replies);self.assertEqual(len({r['messages'][0]['id'] for _,r in replies}),1)
        self.assertEqual(self.request('POST',path,dict(body,text='Different'),self.student)[0],409)
        s,c=self.request('POST',path,body,self.tutor);self.assertEqual(s,200,c);self.assertEqual(len(c['messages']),2)
        with server.conn() as db:self.assertEqual(db.execute('SELECT COUNT(*) FROM dm_receipts WHERE conversation_id=?',(cid,)).fetchone()[0],2)
    def test_media_retry_and_ownership(self):
        cid=self.open();mid=self.upload(self.student);path='/conversations/'+cid+'/messages';body={'kind':'image','text':'','mediaID':mid,'clientID':'image-client-001'}
        self.assertEqual(self.request('POST',path,body,self.student)[0],200)
        s,c=self.request('POST',path,body,self.student);self.assertEqual(s,200,c);self.assertEqual(len(c['messages']),1)
        self.assertEqual(self.request('POST',path,dict(body,clientID='image-client-002'),self.tutor)[0],422)
    def test_receipts_cannot_bypass_access(self):
        cid=self.open();path='/conversations/'+cid+'/messages';body={'text':'Private hello','clientID':'private-client-001'}
        self.assertEqual(self.request('POST',path,body,self.student)[0],200);self.assertEqual(self.request('POST',path,body,self.stranger)[0],404)
        self.request('POST','/blocks/'+self.tutor['data']['userID'],{},self.student)
        self.assertEqual(self.request('POST',path,body,self.student)[0],403)
        self.assertEqual(self.request('GET','/conversations/'+cid+'/before/anything',auth=self.tutor)[0],403)
    def test_stable_history_and_light_inbox(self):
        cid=self.open();stamp=server.stamp();ids=[]
        with server.conn() as db:
            for i in range(451):
                mid=server.ident();ids.append(mid);db.execute('INSERT INTO direct_messages VALUES(?,?,?,?,?,?,?)',(mid,cid,self.student['data']['userID'],'text','message '+str(i),None,stamp))
        status,inbox=self.request('GET','/conversations',auth=self.student);self.assertEqual(status,200,inbox);summary=next(x for x in inbox if x['id']==cid)
        self.assertTrue(summary['isSummary']);self.assertTrue(summary['hasEarlier']);self.assertEqual([m['id'] for m in summary['messages']],ids[-1:])
        s,latest=self.request('GET','/conversations/'+cid,auth=self.student);self.assertEqual(s,200,latest);self.assertEqual(len(latest['messages']),200)
        s,middle=self.request('GET','/conversations/'+cid+'/before/'+latest['messages'][0]['id'],auth=self.student);self.assertEqual(s,200,middle);self.assertTrue(middle['hasEarlier'])
        s,first=self.request('GET','/conversations/'+cid+'/before/'+middle['messages'][0]['id'],auth=self.student);self.assertEqual(s,200,first);self.assertFalse(first['hasEarlier'])
        self.assertEqual([m['id'] for m in first['messages']+middle['messages']+latest['messages']],ids)
        self.assertLess(len(json.dumps(summary)),len(json.dumps(latest))/20)
        self.assertEqual(self.request('GET','/conversations/'+cid+'/before/not-a-message',auth=self.student)[0],404)
    def test_anchor_scope_and_cascade(self):
        cid=self.open();_,c=self.request('POST','/conversations/'+cid+'/messages',{'text':'Hello','clientID':'cascade-client-001'},self.student);mid=c['messages'][0]['id']
        _,other=self.request('POST','/conversations',{'peerID':self.stranger['data']['userID']},self.student)
        self.assertEqual(self.request('GET','/conversations/'+other['id']+'/before/'+mid,auth=self.student)[0],404)
        self.request('DELETE','/me',{},self.student)
        with server.conn() as db:
            self.assertEqual(db.execute('SELECT COUNT(*) FROM dm_receipts WHERE conversation_id=?',(cid,)).fetchone()[0],0)
            self.assertEqual(db.execute('SELECT COUNT(*) FROM direct_messages WHERE conversation_id=?',(cid,)).fetchone()[0],0)
    def test_client_validation_and_legacy_send(self):
        cid=self.open();path='/conversations/'+cid+'/messages'
        for key in ('short','a/b/c/d/e',True,{},'x'*81):self.assertEqual(self.request('POST',path,{'text':'Hello','clientID':key},self.student)[0],422)
        self.assertEqual(self.request('POST',path,{'text':'Legacy compatible'},self.student)[0],200)
if __name__=='__main__':unittest.main(verbosity=2)
