import unittest
from cloud_start import options
class CloudStartTests(unittest.TestCase):
    def test_generic_host_requires_durable_storage(self):
        env={'CLERK_ISSUER_URL':'https://example.clerk.accounts.dev'}
        with self.assertRaises(ValueError):options(env)
        self.assertEqual(str(options(dict(env,PEERUP_PERSISTENT_STORAGE='1'))[1]),'/data/peerup.sqlite')
        self.assertEqual(options(dict(env,DATABASE_URL='postgresql://fixture@localhost/test'))[1],'postgresql://fixture@localhost/test')
    def test_valid_cloud(self):
        port,db=options({'CLERK_ISSUER_URL':'https://example.clerk.accounts.dev','PORT':'8080','RAILWAY_ENVIRONMENT_ID':'fixture','RAILWAY_VOLUME_MOUNT_PATH':'/data'})
        self.assertEqual(port,8080);self.assertEqual(str(db),'/data/peerup.sqlite')
    def test_local_auth_refused(self):
        with self.assertRaises(ValueError):options({})
    def test_ephemeral_storage_refused(self):
        with self.assertRaises(ValueError):options({'CLERK_ISSUER_URL':'https://example.clerk.accounts.dev','RAILWAY_ENVIRONMENT_ID':'fixture'})
    def test_outside_volume_refused(self):
        with self.assertRaises(ValueError):options({'CLERK_ISSUER_URL':'https://example.clerk.accounts.dev','PEERUP_DB_PATH':'/tmp/db.sqlite'})
    def test_bad_origin_refused(self):
        with self.assertRaises(ValueError):options({'CLERK_ISSUER_URL':'https://u:p@host/path'})
    def test_bad_port_refused(self):
        with self.assertRaises(ValueError):options({'CLERK_ISSUER_URL':'https://example.clerk.accounts.dev','PORT':'99999'})
    def test_cloud_run_requires_postgres_and_disallows_local_or_emulator_auth(self):
        env={'CLERK_ISSUER_URL':'https://example.clerk.accounts.dev','K_SERVICE':'peerup-api','PORT':'8080','DATABASE_URL':'postgresql://fixture@localhost/fixture'}
        self.assertEqual(options(env),(8080,env['DATABASE_URL']))
        for extra in [{'DATABASE_URL':''},{'PEERUP_ALLOW_LOCAL_TEST_AUTH':'1'},{'FIREBASE_AUTH_EMULATOR_HOST':'localhost:9099'}]:
            with self.assertRaises(ValueError):options(dict(env,**extra))
if __name__=='__main__':unittest.main()
