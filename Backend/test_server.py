import os
from unittest.mock import patch
import unittest, tempfile, threading, json, urllib.request, urllib.error, secrets
from datetime import timedelta
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import server

class APIIntegrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.auth_env=patch.dict(os.environ,{'PEERUP_ALLOW_LOCAL_TEST_AUTH':'1','CLERK_ISSUER_URL':''});cls.auth_env.start()
        cls.temp=tempfile.TemporaryDirectory();server.init_db(Path(cls.temp.name)/'test.sqlite')
        cls.http=server.ThreadingHTTPServer(('127.0.0.1',0),server.Handler)
        cls.thread=threading.Thread(target=cls.http.serve_forever,daemon=True);cls.thread.start();cls.url='http://127.0.0.1:'+str(cls.http.server_port)
    @classmethod
    def tearDownClass(cls): cls.http.shutdown();cls.http.server_close();cls.temp.cleanup();cls.auth_env.stop()
    def setUp(self):
        server.RATE.clear()
        self.profile={'name':'Test öğrenci','grade':11,'needs':['Matematik'],'offers':['Fransızca'],'topic':'Fonksiyonlar','days':server.DAYS,'start':'00:00','end':'23:59','format':'Her ikisi de'}
        self.admin=self.register('admin');self.tutor=self.register('tutor');self.student=self.register('student');self.stranger=self.register('stranger')
        with server.conn() as c:c.execute("UPDATE users SET role='admin' WHERE id=?",(self.admin['data']['userID'],))
    def request(self,method,path,p=None,auth=None,key=None):
        headers={'Content-Type':'application/json'}
        if auth:headers['Authorization']='Bearer '+auth['token']
        if key:headers['Idempotency-Key']=key
        req=urllib.request.Request(self.url+path,data=json.dumps(p).encode() if p is not None else None,headers=headers,method=method)
        try:
            with urllib.request.urlopen(req,timeout=10) as r:return r.status,json.load(r)
        except urllib.error.HTTPError as e:return e.code,json.load(e)
    def register(self,label):
        email=label+'-'+secrets.token_hex(8)+'@test.peerup.local'
        status,r=self.request('POST','/auth/register',{'email':email,'password':'test-fixture-password','profile':self.profile,'acceptedTerms':True});self.assertEqual(status,200,r);return r
    def approve_tutor(self):
        a={'subjects':['Matematik'],'headline':'Fonksiyonları birlikte anlayalım','bio':'Birlikte örnek sorular çözerek çalışıyorum.','experience':'Akran öğrenme grubunda destek sunuyorum.','days':server.DAYS,'start':'00:00','end':'23:59','format':'Her ikisi de'}
        s,r=self.request('POST','/tutor-application',a,self.tutor);self.assertEqual(s,200,r);aid=r['tutorApplication']['id']
        s,r=self.request('POST','/admin/applications/'+aid,{'status':'approved','reviewNote':'Test onayı'},self.admin);self.assertEqual(s,200,r)
    def booking(self,student=None,key=None,when=None):
        start=when or (server.now()+timedelta(days=1)).replace(hour=10,minute=0,second=0,microsecond=0)
        p={'tutorID':self.tutor['data']['userID'],'subject':'Matematik','topic':'Fonksiyonlar','date':server.stamp(start),'duration':30,'format':'Çevrim içi'}
        return self.request('POST','/bookings',p,student or self.student,key or secrets.token_hex(16))
    def test_registration_private_data_and_admin_authorization(self):
        status,_=self.request('GET','/me');self.assertEqual(status,401)
        status,_=self.request('GET','/admin/applications',auth=self.student);self.assertEqual(status,403)
        status,r=self.request('GET','/me',auth=self.student);self.assertEqual(status,200);self.assertEqual(r['userID'],self.student['data']['userID'])
        self.assertNotIn('password',r);self.assertNotIn('token',r)
        status,_=self.request('POST','/auth/login',{'email':r['email'],'password':'wrong-password'});self.assertEqual(status,401)
    def test_reviewed_catalog_and_admin_permissions_are_real(self):
        s,_=self.booking();self.assertEqual(s,200)
        a={'subjects':['Matematik'],'headline':'Destek','bio':'Örnek sorular','experience':'Akran grubu','days':server.DAYS,'start':'00:00','end':'23:59','format':'Çevrim içi'}
        s,r=self.request('POST','/tutor-application',a,self.tutor);self.assertEqual(s,200)
        s,_=self.request('POST','/admin/applications/'+r['tutorApplication']['id'],{'status':'approved'},self.tutor);self.assertEqual(s,403)
        s,r=self.request('GET','/tutors',auth=self.student);self.assertEqual(s,200);self.assertFalse(any(x['id']==self.tutor['data']['userID'] for x in r))
    def test_booking_acceptance_messages_notes_and_idempotency(self):
        self.approve_tutor();key=secrets.token_hex(16)
        s,r=self.booking(key=key);self.assertEqual(s,200,r);bid=r['sessions'][-1]['id']
        s,r=self.booking(key=key);self.assertEqual(s,200);self.assertEqual(len(r['sessions']),1)
        s,_=self.request('POST','/bookings/'+bid+'/accept',{},self.student);self.assertEqual(s,409)
        s,r=self.request('POST','/bookings/'+bid+'/accept',{},self.tutor);self.assertEqual(s,200,r);self.assertEqual(r['sessions'][-1]['status'],'Planlandı')
        s,_=self.request('POST','/bookings/'+bid+'/messages',{'text':'Birlikte çalışalım.'},self.stranger);self.assertEqual(s,404)
        s,_=self.request('POST','/bookings/'+bid+'/messages',{'text':'Birlikte çalışalım.'},self.student);self.assertEqual(s,200)
        s,r=self.request('GET','/me',auth=self.tutor);self.assertEqual(r['sessions'][-1]['messages'][0]['text'],'Birlikte çalışalım.');self.assertFalse(r['sessions'][-1]['messages'][0]['isMine'])
        s,_=self.request('POST','/bookings/'+bid+'/notes',{'notes':'Özel not'},self.student);self.assertEqual(s,200)
        _,r=self.request('GET','/me',auth=self.tutor);self.assertEqual(r['sessions'][-1]['notes'],'')
        s,_=self.request('POST','/bookings/'+bid+'/complete',{},self.student);self.assertEqual(s,409)
    def test_concurrent_acceptance_prevents_double_booking(self):
        self.approve_tutor();_,a=self.booking();_,b=self.booking(student=self.stranger);ids=[a['sessions'][-1]['id'],b['sessions'][-1]['id']]
        with ThreadPoolExecutor(max_workers=2) as pool:results=list(pool.map(lambda bid:self.request('POST','/bookings/'+bid+'/accept',{},self.tutor)[0],ids))
        self.assertEqual(sorted(results),[200,409])
    def test_availability_subjects_blocks_and_cancellation(self):
        self.approve_tutor()
        s,_=self.request('POST','/blocks/'+self.tutor['data']['userID'],{},self.student);self.assertEqual(s,200)
        s,_=self.booking();self.assertEqual(s,403)
        self.request('DELETE','/blocks/'+self.tutor['data']['userID'],{},self.student)
        s,r=self.booking();self.assertEqual(s,200);bid=r['sessions'][-1]['id']
        s,r=self.request('POST','/bookings/'+bid+'/cancel',{},self.student);self.assertEqual(s,200);self.assertEqual(r['sessions'][-1]['status'],'İptal edildi')
        s,_=self.request('POST','/bookings/'+bid+'/accept',{},self.tutor);self.assertEqual(s,409)
    def test_plans_reports_goal_and_account_deletion(self):
        s,r=self.request('POST','/plans',{'subject':'Matematik','topic':'Fonksiyonlar','duration':45,'goal':'Temelleri anlamak'},self.student);self.assertEqual(s,200,r);self.assertEqual(sum(x['minutes'] for x in r['plan']['steps']),45)
        step=r['plan']['steps'][0]['id'];s,r=self.request('PATCH','/plans/steps/'+step,{'done':True},self.student);self.assertTrue(r['plan']['steps'][0]['done'])
        s,_=self.request('PUT','/me/goal',{'target':100},self.student);self.assertEqual(s,422)
        s,_=self.request('POST','/reports',{'peerID':self.tutor['data']['userID'],'reason':'Teknik sorun','detail':'Test bildirimi'},self.student);self.assertEqual(s,200)
        s,r=self.request('GET','/admin/reports',auth=self.admin);self.assertTrue(any(x['detail']=='Test bildirimi' for x in r))
        s,r=self.request('GET','/me/export',auth=self.student);self.assertEqual(s,200);self.assertEqual(r['userID'],self.student['data']['userID']);self.assertNotIn('password',r)
        s,_=self.request('DELETE','/me',{},self.student);self.assertEqual(s,200)
        s,_=self.request('GET','/me',auth=self.student);self.assertEqual(s,401)
    def test_completion_is_idempotent_and_reflections_are_private(self):
        self.approve_tutor();_,r=self.booking();bid=r['sessions'][-1]['id'];self.request('POST','/bookings/'+bid+'/accept',{},self.tutor)
        with server.conn() as c:c.execute('UPDATE bookings SET start=? WHERE id=?',(server.stamp(server.now()-timedelta(hours=1)),bid))
        s,r=self.request('POST','/bookings/'+bid+'/complete',{'reflection':'Artık daha iyi anlıyorum.','feedback':'Faydalıydı'},self.student);self.assertEqual(s,200,r);completed=r['sessions'][-1]['completedAt']
        s,r=self.request('POST','/bookings/'+bid+'/complete',{'reflection':'Güncellendi','feedback':'Faydalıydı'},self.student);self.assertEqual(s,200);self.assertEqual(r['sessions'][-1]['completedAt'],completed)
        _,r=self.request('GET','/me',auth=self.tutor);self.assertEqual(r['sessions'][-1]['reflection'],'')

if __name__=='__main__':unittest.main(verbosity=2)
