"""Clerk session JWT verification. Only trust the explicitly configured HTTPS issuer."""
import copy, hashlib, math, os, threading, time
from runtime_support import BoundedCache
from urllib.parse import urlparse

_client = None
_client_host = None
_lock = threading.Lock()
_key_lock = threading.Lock()
_verified=BoundedCache(entries=512,bytes_limit=1_000_000,ttl=20)

def issuer(): return os.environ.get('CLERK_ISSUER_URL','').rstrip('/')
def enabled(): return bool(issuer())
def verify(token):
    global _client,_client_host
    import jwt
    host=issuer();url=urlparse(host)
    if url.scheme!='https' or not url.hostname or url.path or url.query or url.fragment:
        raise ValueError('CLERK_ISSUER_URL must be an HTTPS origin')
    if len(token)>16384: raise ValueError('Token too large')
    with _lock:
        if _client is None or (_client_host!=host and isinstance(_client,jwt.PyJWKClient)):
            _client=jwt.PyJWKClient(host+'/.well-known/jwks.json',cache_keys=True,lifespan=300,timeout=5)
        _client_host=host
        client=_client
    policy=os.environ.get('CLERK_AUTHORIZED_PARTIES','')
    cache_key=(host,policy,id(client),hashlib.sha256(token.encode()).digest())
    cached=_verified.get(cache_key)
    if cached and cached['exp']>time.time():return copy.deepcopy(cached)
    # Serialize JWKS refreshes to avoid a cold-start fetch stampede.
    with _key_lock:key=client.get_signing_key_from_jwt(token).key
    claims=jwt.decode(token,key,algorithms=['RS256'],issuer=host,options={'require':['exp','nbf','iat','sub','sid','iss'],'verify_aud':False},leeway=5)
    if any(type(claims[k]) not in (int,float) or not math.isfinite(claims[k]) for k in ('exp','nbf','iat')):
        raise ValueError('Invalid session timestamps')
    if claims['exp']<=time.time()-5:raise ValueError('Session expired')
    if not isinstance(claims['sub'],str) or not claims['sub'].startswith('user_') or not isinstance(claims['sid'],str) or not claims['sid'].startswith('sess_') or claims.get('sts')=='pending':
        raise ValueError('Not an active user session')
    parties={p.strip() for p in policy.split(',') if p.strip()}
    if claims.get('azp') and claims['azp'] not in parties: raise ValueError('Unauthorized party')
    ttl=min(20,float(claims['exp'])-time.time())
    if ttl>0:_verified.put(cache_key,copy.deepcopy(claims),weight=len(token)+512,ttl=ttl)
    return claims
