import io
import json
import unittest
from unittest.mock import Mock, patch
import urllib.error

import stable_access as stable


class StableAccessTests(unittest.TestCase):
    config = {'accountID': 'a' * 32, 'worker': 'peerup-api-12345678', 'subdomain': 'fixture',
              'origin': 'https://peerup-api-12345678.fixture.workers.dev'}

    def test_rejects_tampered_stable_routes(self):
        for changes in [{'origin': 'https://evil.example'}, {'worker': 'other-project'},
                        {'accountID': '../another'}, {'subdomain': 'user:pass@evil.example'}]:
            with self.assertRaises(ValueError): stable.validate_config(dict(self.config, **changes))

    def test_does_not_overwrite_an_unrelated_worker(self):
        api = Mock()
        api.request.side_effect = [[{'id': self.config['worker']}], {'bindings': []}]
        with self.assertRaisesRegex(RuntimeError, 'another project'):
            stable.publish(api, self.config, 'https://fixture.trycloudflare.com')
        self.assertEqual(len(api.request.call_args_list), 2)
        self.assertTrue(all(call.args[0] for call in api.request.call_args_list))
        self.assertTrue(all(len(call.args) == 1 for call in api.request.call_args_list))

    def test_no_cloud_mutation_for_untrusted_upstream(self):
        api = Mock()
        with self.assertRaises(ValueError): stable.publish(api, self.config, 'https://evil.example')
        api.request.assert_not_called()

    def test_requires_readiness_and_all_private_routes_to_reject_anonymous_access(self):
        origin = self.config['origin']; local = {'apiFingerprint': 'fixture'}
        def response(value): return io.BytesIO(json.dumps(value).encode())
        unauthorized = urllib.error.HTTPError(origin + '/me', 401, 'Unauthorized', {}, None)
        with patch('start_public_access.health', return_value=local), patch.object(stable.urllib.request, 'urlopen',
                side_effect=[response({'status': 'ready'})] + [unauthorized] * 4):
            stable.verify(origin, 'https://fixture.clerk.accounts.dev', local)
        with patch('start_public_access.health', return_value=local), patch.object(stable.urllib.request, 'urlopen',
                side_effect=[response({'status': 'ready'}), unauthorized, response({'users': []})]), self.assertRaises(ValueError):
            stable.verify(origin, 'https://fixture.clerk.accounts.dev', local)


if __name__ == '__main__': unittest.main()
