import io
import json
import unittest
from unittest.mock import patch, Mock
import urllib.error

import start_public_access as access


class PublicAccessTests(unittest.TestCase):
    issuer='https://fixture.clerk.accounts.dev'
    origin='https://fixture-public.trycloudflare.com'
    def response(self,value):return io.BytesIO(json.dumps(value).encode())
    def test_health_requires_clerk_and_the_native_issuer(self):
        good={'status':'ok','service':'PeerUp API','auth':'clerk','clerkIssuer':self.issuer}
        for bad in [dict(good,auth='local'),dict(good,clerkIssuer='https://other.example'),dict(good,service='Other')]:
            with patch.object(access.urllib.request,'urlopen',return_value=self.response(bad)),self.assertRaises(ValueError):access.health(self.origin,self.issuer)
        with patch.object(access.urllib.request,'urlopen',return_value=self.response(good)):self.assertEqual(access.health(self.origin,self.issuer),good)
    def test_only_a_verified_tunnel_and_same_backend_can_be_used(self):
        for origin in ['http://fixture-public.trycloudflare.com','https://user:password@fixture-public.trycloudflare.com','https://public.example','https://fixture-public.trycloudflare.com/path']:
            with self.assertRaises(ValueError):access.verify_public(origin,self.issuer,{'apiFingerprint':'one'})
        with patch.object(access,'health',return_value={'apiFingerprint':'different'}),self.assertRaises(ValueError):access.verify_public(self.origin,self.issuer,{'apiFingerprint':'one'})
    def test_public_verification_requires_database_and_anonymous_rejection(self):
        local={'apiFingerprint':'same'}
        unauthorized=urllib.error.HTTPError(self.origin+'/me',401,'Unauthorized',{},None)
        with patch.object(access,'health',return_value=local),patch.object(access.urllib.request,'urlopen',side_effect=[self.response({'status':'ready'}),unauthorized]):
            access.verify_public(self.origin,self.issuer,local)
        with patch.object(access,'health',return_value=local),patch.object(access.urllib.request,'urlopen',side_effect=[self.response({'status':'ready'}),self.response({'userID':'unexpected'})]),self.assertRaises(ValueError):
            access.verify_public(self.origin,self.issuer,local)
        with patch.object(access,'health',return_value=local),patch.object(access.urllib.request,'urlopen',return_value=self.response({'status':'not-ready'})),self.assertRaises(ValueError):
            access.verify_public(self.origin,self.issuer,local)

    def test_expired_tunnel_is_detected_even_when_process_is_alive(self):
        tunnel=Mock();tunnel.poll.return_value=None
        with patch.object(access.time,'sleep'),patch.object(access,'health',side_effect=OSError('temporary')):
            with self.assertRaises(access.TunnelUnavailable):access.monitor(tunnel,self.origin,self.issuer,{'apiFingerprint':'same'},interval=0)

    def test_transient_errors_recover_and_explicit_stop_does_not_restart(self):
        tunnel=Mock();tunnel.poll.side_effect=[None,None,None,None,None,None,0]
        with patch.object(access.time,'sleep'),patch.object(access,'health',side_effect=[OSError('temporary'),{'apiFingerprint':'same'},{'apiFingerprint':'same'}]) as health:
            access.monitor(tunnel,self.origin,self.issuer,{'apiFingerprint':'same'},interval=0)
            self.assertEqual(health.call_count,3)
        tunnel.poll.side_effect=None;tunnel.poll.return_value=0
        with patch.object(access,'health') as health:
            access.monitor(tunnel,self.origin,self.issuer,{'apiFingerprint':'same'},interval=0)
            health.assert_not_called()


if __name__=='__main__':unittest.main()
