import base64, unittest
from runtime_config import native_issuer,resolve

def key(host): return 'pk_test_'+base64.b64encode((host+'$').encode()).decode().rstrip('=')
class RuntimeConfigTests(unittest.TestCase):
    def test_fresh_extraction_derives_issuer(self): self.assertEqual(resolve(key('example.clerk.accounts.dev'),''),'https://example.clerk.accounts.dev')
    def test_matching_config(self): self.assertEqual(resolve(key('example.clerk.accounts.dev'),'https://example.clerk.accounts.dev/'),'https://example.clerk.accounts.dev')
    def test_mismatch_rejected(self):
        with self.assertRaises(ValueError):resolve(key('example.clerk.accounts.dev'),'https://other.clerk.accounts.dev')
    def test_missing_native_key_rejected(self):
        with self.assertRaises(ValueError):resolve('','https://example.clerk.accounts.dev')
    def test_invalid_key_rejected(self):
        for value in ['sk_test_secret','pk_test_bad','pk_test_'+base64.b64encode(b'https://evil/path$').decode().rstrip('=')]:
            with self.assertRaises(ValueError):native_issuer(value)
    def test_unconfigured_local_mode(self):self.assertEqual(resolve('',''),'')
if __name__=='__main__':unittest.main(verbosity=2)
