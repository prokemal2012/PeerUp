import os,time,tempfile,unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
import jwt
from cryptography.hazmat.primitives.asymmetric import rsa
import server,clerk_auth

class ClerkTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();server.init_db(Path(self.temp.name)/'clerk.sqlite')
        self.env=patch.dict(os.environ,{'CLERK_ISSUER_URL':'https://fixture.clerk.accounts.dev','CLERK_AUTHORIZED_PARTIES':'https://peerup.test'});self.env.start()
        self.key=rsa.generate_private_key(public_exponent=65537,key_size=2048)
        self.client=patch.object(clerk_auth,'_client',SimpleNamespace(get_signing_key_from_jwt=lambda token:SimpleNamespace(key=self.key.public_key())));self.client.start()
        self.profile={'name':'Native student','realName':'Private Legal Name','age':16,'username':'native_student','grade':11,'needs':['Matematik'],'offers':[],'topic':'Functions','days':['Pzt'],'start':'16:00','end':'18:00','format':'Çevrim içi'}
    def tearDown(self):self.client.stop();self.env.stop();self.temp.cleanup()
    def token(self,**changes):
        claims={'iss':'https://fixture.clerk.accounts.dev','sub':'user_fixture','sid':'sess_fixture','iat':int(time.time()),'nbf':int(time.time())-1,'exp':int(time.time())+60};claims.update(changes)
        return jwt.encode(claims,self.key,algorithm='RS256',headers={'kid':'test-key'})
    def route(self,method,path,p=None,token=None):return server.route(method,path,p or {},{'Authorization':'Bearer '+(token or self.token())})
    def test_valid_signature_and_claims(self):self.assertEqual(clerk_auth.verify(self.token())['sub'],'user_fixture')
    def test_cached_claims_are_isolated_and_policy_changes_revalidate(self):
        token=self.token(azp='https://peerup.test')
        first=clerk_auth.verify(token);first['sub']='user_changed'
        self.assertEqual(clerk_auth.verify(token)['sub'],'user_fixture')
        with patch.dict(os.environ,{'CLERK_AUTHORIZED_PARTIES':'https://other.test'}):
            with self.assertRaises(Exception):clerk_auth.verify(token)
    def test_expired_token_is_not_accepted_from_cache(self):
        token=self.token();clerk_auth.verify(token)
        with patch.object(clerk_auth.time,'time',return_value=time.time()+120),self.assertRaises(Exception):clerk_auth.verify(token)
    def test_reject_invalid_claims(self):
        for change in [{'iss':'https://attacker.invalid'},{'exp':int(time.time())-60},{'nbf':int(time.time())+60},{'azp':'https://attacker.invalid'},{'sts':'pending'},{'sub':'not-a-user'},{'sid':'not-a-session'}]:
            with self.subTest(change=change),self.assertRaises(Exception):clerk_auth.verify(self.token(**change))
    def test_reject_invalid_signature_algorithm(self):
        other=rsa.generate_private_key(public_exponent=65537,key_size=2048)
        with self.assertRaises(Exception):clerk_auth.verify(jwt.encode(jwt.decode(self.token(),options={'verify_signature':False}),other,algorithm='RS256'))
        with self.assertRaises(Exception):clerk_auth.verify(jwt.encode({'sub':'user_fixture'},'fixture-test-secret',algorithm='HS256'))
    def test_bootstrap_identity_and_authorization(self):
        with self.assertRaises(server.APIError) as e:self.route('GET','/me')
        self.assertEqual(e.exception.status,409)
        payload={'profile':self.profile,'acceptedTerms':True,'role':'admin','userID':'attacker'}
        first=self.route('POST','/auth/clerk',payload);second=self.route('POST','/auth/clerk',payload)
        self.assertEqual(first['userID'],second['userID']);self.assertEqual(first['role'],'student')
        self.assertEqual(self.route('GET','/me')['userID'],first['userID'])
        with self.assertRaises(server.APIError) as e:self.route('GET','/admin/applications')
        self.assertEqual(e.exception.status,403)
    def test_deleted_identity_cannot_reenroll_and_delete_is_retryable(self):
        self.route('POST','/auth/clerk',{'profile':self.profile,'acceptedTerms':True})
        self.assertTrue(self.route('DELETE','/me')['ok']);self.assertTrue(self.route('DELETE','/me')['ok'])
        with self.assertRaises(server.APIError) as e:self.route('POST','/auth/clerk',{'profile':self.profile,'acceptedTerms':True})
        self.assertEqual(e.exception.status,410)
    def test_disable_local_auth_and_require_terms(self):
        with self.assertRaises(server.APIError) as e:self.route('POST','/auth/login',{'email':'test@test.invalid','password':'test'})
        self.assertEqual(e.exception.status,410)
        with self.assertRaises(server.APIError) as e:self.route('POST','/auth/clerk',{'profile':self.profile})
        self.assertEqual(e.exception.status,422)

    def test_enrollment_preserves_public_handle_and_private_identity(self):
        profile=dict(self.profile,username='New_Student')
        data=self.route('POST','/auth/clerk',{'profile':profile,'acceptedTerms':True})
        self.assertEqual(data['profile']['username'],'new_student')
        self.assertEqual(data['profile']['realName'],'Private Legal Name');self.assertEqual(data['profile']['age'],16)
        public=self.route('GET','/profiles/'+data['userID'])
        self.assertEqual(public['username'],'new_student');self.assertNotIn('realName',public);self.assertNotIn('age',public)
    def test_username_check_requires_clerk_and_handles_case_insensitive_conflict(self):
        self.assertEqual(self.route('POST','/auth/username-check',{'username':'New_Student'}),{'available':True})
        first=self.route('POST','/auth/clerk',{'profile':self.profile,'acceptedTerms':True})
        self.assertTrue(self.route('POST','/auth/username-check',{'username':'NATIVE_STUDENT'})['available'])
        other=self.token(sub='user_other')
        self.assertFalse(self.route('POST','/auth/username-check',{'username':'NATIVE_STUDENT'},other)['available'])
        with self.assertRaises(server.APIError) as e:self.route('POST','/auth/clerk',{'profile':self.profile,'acceptedTerms':True},other)
        self.assertEqual(e.exception.status,409)
        # A failed reservation must roll back the identity and user, allowing retry.
        with self.assertRaises(server.APIError) as e:self.route('GET','/me',token=other)
        self.assertEqual(e.exception.status,409)
        second=self.route('POST','/auth/clerk',{'profile':dict(self.profile,username='other_student'),'acceptedTerms':True},other)
        self.assertNotEqual(first['userID'],second['userID'])
        with self.assertRaises(server.APIError) as e:self.route('POST','/auth/username-check',{'username':'free_name'},'invalid')
        self.assertEqual(e.exception.status,401)
    def test_enrollment_requires_full_name_age_and_valid_public_handle(self):
        for key,value in [('realName',''),('realName','Single'),('realName','First 123'),('age',None),('age',12),('age',True),('username',''),('username','no spaces'),('username','ab')]:
            with self.subTest(key=key,value=value),self.assertRaises(server.APIError) as e:
                self.route('POST','/auth/clerk',{'profile':dict(self.profile,**{key:value}),'acceptedTerms':True})
            self.assertEqual(e.exception.status,422)
    def test_missing_clerk_configuration_fails_closed(self):
        with patch.dict(os.environ,{'CLERK_ISSUER_URL':'','PEERUP_ALLOW_LOCAL_TEST_AUTH':''}):
            for endpoint in ['/auth/login','/auth/register']:
                with self.assertRaises(server.APIError) as e:self.route('POST',endpoint,{'email':'test@example.com','password':'example'})
                self.assertEqual(e.exception.status,410)
            with self.assertRaises(server.APIError) as e:self.route('GET','/me')
            self.assertEqual(e.exception.status,503)

if __name__=='__main__':unittest.main(verbosity=2)
