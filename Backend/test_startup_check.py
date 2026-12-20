"""Exercise the actual launcher probe against temporary HTTP fixtures."""
import ast
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import subprocess
import sys
import threading
import unittest


class StartupCheckTests(unittest.TestCase):
    def test_current_server_is_reused_and_stale_or_unrelated_servers_are_rejected(self):
        root = Path(__file__).resolve().parent
        tree = ast.parse((root / 'server.py').read_text())
        files = next(ast.literal_eval(n.value) for n in tree.body if isinstance(n, ast.Assign)
                     and any(isinstance(t, ast.Name) and t.id == 'SOURCE_FILES' for t in n.targets))
        fingerprint = hashlib.sha256(b''.join((root / name).read_bytes() for name in files)).hexdigest()
        response = {'status': 'ok', 'service': 'PeerUp API', 'apiVersion': 'pip-interactions-2',
                    'apiFingerprint': fingerprint, 'auth': 'clerk', 'clerkIssuer': 'https://fixture.clerk.test',
                    'aiModel': 'nvidia/nemotron-3.5-super-vl:free', 'aiConfigured': False,
                    'phoneConfigured': False, 'listenHost': '127.0.0.1'}

        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                payload = json.dumps(response).encode()
                self.send_response(200); self.end_headers(); self.wfile.write(payload)
            def log_message(self, *args): pass

        http = ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        thread = threading.Thread(target=http.serve_forever, daemon=True); thread.start()
        env = {k: v for k, v in os.environ.items() if not k.startswith(('CLERK_', 'OPENROUTER_', 'FIREBASE_', 'PEERUP_'))}
        env['CLERK_ISSUER_URL'] = response['clerkIssuer']
        def check():
            return subprocess.run([sys.executable, str(root / 'check_server.py'), str(http.server_port)],
                                  env=env, capture_output=True, timeout=5).returncode
        try:
            self.assertEqual(check(), 0, 'A launcher must reuse the current server, including recap code')
            response['apiFingerprint'] = 'stale'
            self.assertEqual(check(), 2)
            response['service'] = 'Unrelated fixture'
            self.assertEqual(check(), 1)
        finally:
            http.shutdown(); http.server_close(); thread.join(timeout=2)


if __name__ == '__main__': unittest.main()
