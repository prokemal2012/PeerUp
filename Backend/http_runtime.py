"""ASGI transport for Uvicorn. Bounded work offload keeps slow I/O off its loop.

The existing authenticated domain router is shared with compatibility tests.
No response cache can bypass account, block, or media authorization checks.
"""
import asyncio
from concurrent.futures import ThreadPoolExecutor
import gzip
import json
import logging
import os
import sqlite3
import time
import uuid

import database
from runtime_support import metrics

MAX_BODY=1_500_000
log=logging.getLogger('peerup.http')
FAMILIES={'health','ready','auth','me','admin','profiles','people','conversations','calls','media',
          'bookings','tutors','tutor-application','learning','ai','plans','offers','blocks','follow',
          'leaderboard','focus-sessions','quizzes','written-quizzes','lessons','certificates'}

def family(path):
    first=path.strip('/').split('/')[0]
    return '/'+first if first in FAMILIES else '/other'

def allows_gzip(value):
    for item in value.lower().split(','):
        parts=item.strip().split(';')
        if parts[0] not in ('gzip','*'):continue
        try:return all(float(v.strip()[2:])>0 for v in parts[1:] if v.strip().startswith('q='))
        except ValueError:return False
    return False

def encode(status,value,request_id,accept_encoding=''):
    body=json.dumps(value,ensure_ascii=False,separators=(',',':')).encode()
    headers=[(b'content-type',b'application/json; charset=utf-8'),(b'cache-control',b'no-store'),
             (b'x-content-type-options',b'nosniff'),(b'x-request-id',request_id.encode()),(b'vary',b'Accept-Encoding')]
    if len(body)>=1024 and allows_gzip(accept_encoding):
        body=gzip.compress(body,compresslevel=1,mtime=0);headers.append((b'content-encoding',b'gzip'))
    if status in (429,503):headers.append((b'retry-after',b'2' if status==503 else b'60'))
    if status in (400,408,413):headers.append((b'connection',b'close'))
    headers.append((b'content-length',str(len(body)).encode()))
    return status,headers,body

def dispatch(api,method,path,raw,headers,client_ip,host):
    started=time.perf_counter();request_id=uuid.uuid4().hex
    try:
        api.allow_request(headers,client_ip,path)
        if method not in ('GET','POST','PUT','PATCH','DELETE'):raise api.APIError(405,'Bu yöntem desteklenmiyor.')
        if headers.get('Content-Encoding','identity').lower()!='identity':raise api.APIError(415,'İstek kodlaması desteklenmiyor.')
        if len(raw)>MAX_BODY:raise api.APIError(413,'İstek çok büyük.')
        if method=='POST' and path=='/webhooks/clerk/email':
            value=api.verification.webhook(raw,headers)
        else:
            payload=json.loads(raw) if raw else {}
            if not isinstance(payload,dict):raise api.APIError(422,'Geçerli veri gönder.')
            value=api.route(method,path,payload,headers)
            if path=='/health':value['listenHost']=host
        status=200
    except api.APIError as e:status=e.status;value={'error':e.message}
    except (json.JSONDecodeError,UnicodeDecodeError,ValueError):status=400;value={'error':'Geçersiz istek.'}
    except database.PoolBusy:status=503;value={'error':'Sunucu şu an yoğun. Biraz sonra tekrar dene.'}
    except sqlite3.OperationalError as e:
        status=503 if 'locked' in str(e).lower() or 'busy' in str(e).lower() else 500
        value={'error':'Veritabanı işlemi tamamlanamadı. Biraz sonra tekrar dene.'}
    except Exception as e:
        # No payloads, tokens, email addresses, database URLs or provider errors.
        log.error('request_failed request_id=%s type=%s',request_id,type(e).__name__)
        status=500;value={'error':'Sunucu işlemi tamamlayamadı. Tekrar dene.'}
    response=encode(status,value,request_id,headers.get('Accept-Encoding',''))
    elapsed=(time.perf_counter()-started)*1000
    metrics.record(family(path),status,elapsed,len(response[2]))
    if status>=500 or elapsed>500 or os.environ.get('PEERUP_LOG_REQUESTS')=='1':
        log.info(json.dumps(dict(event='request',requestID=request_id,method=method,route=family(path),
                                 status=status,durationMs=round(elapsed,2),bytes=len(response[2]))))
    return response

class Application:
    def __init__(self,api,host='127.0.0.1',workers=None,pending=None):
        self.api=api;self.host=host;self.busy=0;self.stopping=False
        default_workers='8' if database.is_postgres(getattr(api,'DB','')) else '2'
        workers=workers or int(os.environ.get('PEERUP_HTTP_WORKERS',default_workers))
        if not 1<=workers<=32:raise ValueError('PEERUP_HTTP_WORKERS must be 1–32')
        self.capacity=pending if pending is not None else int(os.environ.get('PEERUP_PENDING_REQUESTS','16'))
        if not 1<=self.capacity<=128:raise ValueError('PEERUP_PENDING_REQUESTS must be 1–128')
        self.executor=ThreadPoolExecutor(max_workers=workers,thread_name_prefix='peerup-http')
    async def reply(self,send,response):
        status,headers,body=response
        await send({'type':'http.response.start','status':status,'headers':headers})
        await send({'type':'http.response.body','body':body})
    async def __call__(self,scope,receive,send):
        if scope['type']=='lifespan':
            while True:
                event=await receive()
                if event['type']=='lifespan.startup':
                    self.api.learning.start_workers()
                    await send({'type':'lifespan.startup.complete'})
                elif event['type']=='lifespan.shutdown':
                    self.stopping=True
                    await asyncio.to_thread(self.api.learning.stop_workers)
                    self.executor.shutdown(wait=True,cancel_futures=True)
                    database.close_pools()
                    await send({'type':'lifespan.shutdown.complete'});return
        if scope['type']!='http':return
        if scope['method']=='GET' and scope.get('path')=='/health':
            value=self.api.health();value['listenHost']=self.host
            await self.reply(send,encode(200,value,uuid.uuid4().hex));return
        if self.stopping or self.busy>=self.capacity:
            await self.reply(send,encode(503,{'error':'Sunucu şu an yoğun. Biraz sonra tekrar dene.'},uuid.uuid4().hex));return
        self.busy+=1;future=None
        try:
            raw=bytearray()
            # Header canonicalization matches the native/legacy API contract.
            headers={k.decode('latin1').title():v.decode('latin1') for k,v in scope.get('headers',[])}
            try:
                length=int(headers.get('Content-Length','0'))
                if length<0:raise ValueError()
            except ValueError:
                await self.reply(send,encode(400,{'error':'Geçersiz istek.'},uuid.uuid4().hex));return
            if length>MAX_BODY:
                await self.reply(send,encode(413,{'error':'İstek çok büyük.'},uuid.uuid4().hex));return
            try:
                async with asyncio.timeout(10):
                    while True:
                        event=await receive()
                        if event['type']=='http.disconnect':return
                        raw.extend(event.get('body',b''))
                        if len(raw)>MAX_BODY:
                            await self.reply(send,encode(413,{'error':'İstek çok büyük.'},uuid.uuid4().hex));return
                        if not event.get('more_body',False):break
            except TimeoutError:
                await self.reply(send,encode(408,{'error':'İstek zamanında tamamlanmadı.'},uuid.uuid4().hex));return
            path=scope.get('path','/')
            # A cheap liveness probe remains responsive even with all DB leases busy.
            if scope['method']=='GET' and path=='/health':
                response=dispatch(self.api,'GET',path,b'',headers,(scope.get('client') or ('unknown',0))[0],self.host)
            else:
                loop=asyncio.get_running_loop()
                future=loop.run_in_executor(self.executor,dispatch,self.api,scope['method'],path,bytes(raw),headers,
                                            (scope.get('client') or ('unknown',0))[0],self.host)
                response=await asyncio.shield(future)
            await self.reply(send,response)
        finally:
            # Cancelling a disconnected client must not free admission while its
            # database mutation is still executing in a worker thread.
            if future is not None and not future.done():future.add_done_callback(lambda _:self.release())
            else:self.release()
    def release(self):self.busy-=1
