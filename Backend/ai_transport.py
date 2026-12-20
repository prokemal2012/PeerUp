"""Reusable HTTPS connections, bounded AI concurrency and outage circuit breaker."""
import json
import threading
import time


class ProviderFailure(Exception):
    def __init__(self,status):self.status=status


class ProviderTransport:
    def __init__(self,client=None,concurrency=2,cooldown=30):
        import httpx
        self.client=client or httpx.Client(
            limits=httpx.Limits(max_connections=concurrency,max_keepalive_connections=concurrency,keepalive_expiry=60),
            timeout=httpx.Timeout(connect=5,read=90,write=10,pool=2),follow_redirects=False)
        self.slots=threading.BoundedSemaphore(concurrency)
        self.lock=threading.Lock();self.failures=0;self.open_until=0;self.probing=False;self.cooldown=cooldown

    def request(self,body,key):
        import httpx
        if not self.slots.acquire(timeout=2):raise ProviderFailure(503)
        deadline=time.monotonic()+180
        try:
            for attempt in range(2):
                with self.lock:
                    if time.monotonic()<self.open_until or self.probing:raise ProviderFailure(503)
                    if self.failures>=3:self.probing=True
                failed=False
                try:
                    remaining=deadline-time.monotonic()
                    if remaining<=0:raise ProviderFailure(504)
                    timeout=httpx.Timeout(connect=min(5,remaining),read=min(90,remaining),write=min(10,remaining),pool=min(2,remaining))
                    with self.client.stream('POST','https://openrouter.ai/api/v1/chat/completions',json=body,timeout=timeout,
                         headers={'Authorization':'Bearer '+key,'Content-Type':'application/json','X-OpenRouter-Title':'PeerUp Learning'}) as response:
                        if response.status_code!=200:raise ProviderFailure(response.status_code)
                        data=bytearray()
                        for chunk in response.iter_bytes():
                            if time.monotonic()>deadline:raise ProviderFailure(504)
                            data.extend(chunk)
                            if len(data)>200000:raise ProviderFailure(502)
                        value=json.loads(data)
                    if isinstance(value,dict) and isinstance(value.get('error'),dict):
                        code=value['error'].get('code');raise ProviderFailure(code if type(code) is int and 400<=code<=599 else 502)
                    with self.lock:self.failures=0;self.open_until=0
                    return value
                except httpx.TimeoutException:failure=ProviderFailure(504)
                except httpx.RequestError:failure=ProviderFailure(503)
                except (json.JSONDecodeError,UnicodeDecodeError):failure=ProviderFailure(502)
                except ProviderFailure as error:failure=error
                finally:
                    with self.lock:self.probing=False
                failed=failure.status in (408,500,502,503,504)
                if failed:
                    with self.lock:
                        self.failures+=1
                        if self.failures>=3:self.open_until=time.monotonic()+self.cooldown
                # Only the provider's read-only generation is retried. Account,
                # booking and message writes are never repeated here. Quota or
                # credential errors surface immediately, without a retry loop.
                if attempt==0 and failed and time.monotonic()+0.25<deadline:
                    time.sleep(0.25);continue
                raise failure
        finally:self.slots.release()

    def close(self):self.client.close()


_transport=None
_lock=threading.Lock()

def request(body,key):
    global _transport
    with _lock:
        if _transport is None:_transport=ProviderTransport()
        client=_transport
    return client.request(body,key)

def close():
    global _transport
    with _lock:
        if _transport:_transport.close();_transport=None
