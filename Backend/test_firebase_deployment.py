"""Dry-run deployment: Clerk email needs no custom delivery secrets or source data."""
import json
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch


class FirebaseDeploymentTests(unittest.TestCase):
    def test_clerk_delivery_and_allowlisted_upload(self):
        source = Path(__file__).resolve().parents[1] / 'Deployment/Firebase/deploy.py'
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / 'PeerUp-Native'
            folder = root / 'Deployment/Firebase'
            backend = root / 'Backend'
            folder.mkdir(parents=True)
            backend.mkdir()
            script = folder / 'deploy.py'
            shutil.copyfile(source, script)
            (folder / 'config.json').write_text(json.dumps({
                'projectID': 'peerup-fixture', 'region': 'europe-west1',
                'service': 'peerup-api', 'sqlInstance': 'peerup-db',
                'clerkIssuer': 'https://fixture.clerk.accounts.dev',
            }))
            firebase = folder / '.tools/node_modules/.bin/firebase'
            firebase.parent.mkdir(parents=True)
            firebase.touch()
            names = {'server.py', 'social.py', 'clerk_auth.py', 'learning.py',
                     'educators.py', 'verification.py', 'database.py',
                     'cloud_start.py', 'http_runtime.py', 'runtime_support.py', 'job_queue.py', 'ai_transport.py', 'requirements.txt', 'requirements.lock.txt', 'Dockerfile'}
            for name in names | {'.env.local', 'peerup.sqlite', 'private-upload.jpg'}:
                (backend / name).write_text('fixture only')
            calls = []

            def run(args, **kwargs):
                calls.append(args)
                if args[:3] == ['gcloud', 'run', 'deploy']:
                    staging = Path(args[args.index('--source') + 1])
                    self.assertEqual({p.name for p in staging.iterdir()}, names)
                    env = json.loads(Path(args[args.index('--env-vars-file') + 1]).read_text())
                    self.assertEqual(env['CLERK_ISSUER_URL'], 'https://fixture.clerk.accounts.dev')
                    self.assertNotIn('RESEND_FROM_EMAIL', env)
                    self.assertEqual(env['FIREBASE_PHONE_ENABLED'], '0')
                    self.assertEqual(args[args.index('--set-secrets') + 1],
                                     'DATABASE_URL=peerup-database-url:latest,OPENROUTER_API_KEY=peerup-openrouter-api-key:latest')
                return subprocess.CompletedProcess(args, 0)

            with patch('subprocess.run', side_effect=run), patch('shutil.which', return_value=None):
                runpy.run_path(str(script), run_name='__main__')
            self.assertEqual([c[3] for c in calls if c[:3] == ['gcloud', 'secrets', 'describe']],
                             ['peerup-database-url', 'peerup-openrouter-api-key'])
            self.assertEqual(Path(calls[-1][0]).resolve(), firebase.resolve())


if __name__ == '__main__':
    unittest.main()
