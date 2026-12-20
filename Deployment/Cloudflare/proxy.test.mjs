import test from 'node:test';
import assert from 'node:assert/strict';
import worker from './proxy.mjs';
const env = {UPSTREAM_ORIGIN: 'https://fixture.trycloudflare.com'};

test('streams authenticated mutations once and retains the API result', async () => {
  const original = globalThis.fetch;
  let calls = 0;
  globalThis.fetch = async (url, init) => {
    calls++;
    assert.equal(url.href, 'https://fixture.trycloudflare.com/conversations?after=12');
    assert.equal(init.headers.get('authorization'), 'Bearer fixture');
    assert.equal(init.headers.get('idempotency-key'), 'message-1');
    assert.equal(init.headers.get('x-forwarded-host'), null);
    assert.equal(init.redirect, 'manual');
    assert.equal(init.cache, 'no-store');
    assert.equal(await new Response(init.body).text(), '{"body":"hello"}');
    return Response.json({id: 123}, {status: 201});
  };
  try {
    const result = await worker.fetch(new Request('https://peerup.example/conversations?after=12', {
      method: 'POST', headers: {Authorization: 'Bearer fixture', 'Idempotency-Key': 'message-1',
        'X-Forwarded-Host': 'evil.example'}, body: '{"body":"hello"}',
    }), env);
    assert.equal(result.status, 201);
    assert.deepEqual(await result.json(), {id: 123});
    assert.equal(result.headers.get('cache-control'), 'no-store');
    assert.equal(calls, 1);
  } finally { globalThis.fetch = original; }
});

test('upstream is fixed; neither configuration nor URL can create an open proxy', async () => {
  const original = globalThis.fetch;
  let target;
  globalThis.fetch = async url => { target = url; return new Response('ok'); };
  try {
    for (const bad of ['https://evil.example', 'http://fixture.trycloudflare.com',
      'https://user:pass@fixture.trycloudflare.com', env.UPSTREAM_ORIGIN + '/path']) {
      assert.equal((await worker.fetch(new Request('https://peerup.example/'), {UPSTREAM_ORIGIN: bad})).status, 503);
      assert.equal(target, undefined);
    }
    await worker.fetch(new Request('https://peerup.example//evil.example/path'), env);
    assert.equal(target.origin, env.UPSTREAM_ORIGIN);
    assert.equal(target.pathname, '//evil.example/path');
  } finally { globalThis.fetch = original; }
});

test('does not leak JWTs through upstream redirects and handles an offline Mac', async () => {
  const original = globalThis.fetch;
  let calls = 0;
  try {
    globalThis.fetch = async () => { calls++; return Response.redirect('https://evil.example', 302); };
    assert.equal((await worker.fetch(new Request('https://peerup.example/me'), env)).status, 503);
    assert.equal(calls, 1);
    globalThis.fetch = async () => { throw new Error('private connection details'); };
    const offline = await worker.fetch(new Request('https://peerup.example/me'), env);
    assert.equal(offline.status, 503);
    assert.equal(offline.headers.get('retry-after'), '15');
    assert.doesNotMatch(await offline.text(), /private connection/);
  } finally { globalThis.fetch = original; }
});

test('keeps backend authentication failures and conditional responses intact', async () => {
  const original = globalThis.fetch;
  try {
    globalThis.fetch = async () => new Response(null, {status: 401});
    assert.equal((await worker.fetch(new Request('https://peerup.example/me'), env)).status, 401);
    globalThis.fetch = async () => new Response(null, {status: 304, headers: {ETag: 'fixture'}});
    const result = await worker.fetch(new Request('https://peerup.example/uploads/a'), env);
    assert.equal(result.status, 304);
    assert.equal(result.headers.get('etag'), 'fixture');
  } finally { globalThis.fetch = original; }
});
