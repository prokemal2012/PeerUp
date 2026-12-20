// A stable public address for the existing Clerk-protected PeerUp API.
// No credentials, application data, caching, analytics or payload logging here.
const tunnelOrigin = /^https:\/\/[a-z0-9-]+\.trycloudflare\.com$/;
const hopHeaders = ['connection', 'keep-alive', 'proxy-authenticate',
  'proxy-authorization', 'te', 'trailer', 'transfer-encoding', 'upgrade'];

function cleanHeaders(source) {
  const headers = new Headers(source);
  for (const name of (headers.get('connection') || '').split(',')) {
    if (name.trim()) headers.delete(name.trim());
  }
  for (const name of hopHeaders) headers.delete(name);
  return headers;
}

function unavailable() {
  return Response.json({error: 'PeerUp sunucusuna şu anda ulaşılamıyor. Lütfen tekrar dene.'}, {
    status: 503, headers: {'Cache-Control': 'no-store', 'Retry-After': '15'},
  });
}

export default {
  async fetch(request, env) {
    if (!tunnelOrigin.test(env.UPSTREAM_ORIGIN || '')) return unavailable();
    if (!['GET', 'HEAD', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'].includes(request.method)) {
      return new Response(null, {status: 405});
    }
    const incoming = new URL(request.url);
    const target = new URL(env.UPSTREAM_ORIGIN);
    // Assign fields separately so //evil.example/path can never change the host.
    target.pathname = incoming.pathname;
    target.search = incoming.search;
    const headers = cleanHeaders(request.headers);
    for (const name of ['host', 'forwarded', 'x-forwarded-host', 'x-forwarded-for',
      'x-real-ip', 'x-forwarded-proto']) headers.delete(name);
    headers.set('Cache-Control', 'no-store');
    try {
      // Never retry a booking/message mutation or follow redirects with a JWT.
      const response = await fetch(target, {
        method: request.method, headers,
        body: ['GET', 'HEAD'].includes(request.method) ? undefined : request.body,
        redirect: 'manual', cache: 'no-store', signal: request.signal,
        duplex: 'half',
      });
      if (response.status >= 300 && response.status < 400 && response.status !== 304) {
        await response.body?.cancel();
        return unavailable();
      }
      const resultHeaders = cleanHeaders(response.headers);
      resultHeaders.set('Cache-Control', 'no-store');
      resultHeaders.set('X-Content-Type-Options', 'nosniff');
      return new Response(response.body, {
        status: response.status, statusText: response.statusText, headers: resultHeaders,
      });
    } catch { return unavailable(); }
  },
};
