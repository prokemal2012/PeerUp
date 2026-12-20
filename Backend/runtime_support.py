"""Bounded caches and aggregate diagnostics. Never record account IDs or tokens."""
from collections import OrderedDict
import threading
import time


class BoundedCache:
    def __init__(self,entries=256,bytes_limit=2_000_000,ttl=30):
        self.entries=entries;self.bytes_limit=bytes_limit;self.ttl=ttl
        self.lock=threading.Lock();self.values=OrderedDict();self.size=0
        self.hits=0;self.misses=0
    def get(self,key):
        with self.lock:
            item=self.values.pop(key,None)
            if item:
                value,expires,weight=item
                if expires>time.monotonic():
                    self.values[key]=item;self.hits+=1;return value
                self.size-=weight
            self.misses+=1;return None
    def put(self,key,value,weight=1,ttl=None):
        if weight>self.bytes_limit:return
        with self.lock:
            prior=self.values.pop(key,None)
            if prior:self.size-=prior[2]
            self.values[key]=(value,time.monotonic()+(self.ttl if ttl is None else ttl),weight);self.size+=weight
            while len(self.values)>self.entries or self.size>self.bytes_limit:
                _,item=self.values.popitem(last=False);self.size-=item[2]
    def stats(self):
        with self.lock:return dict(entries=len(self.values),bytes=self.size,hits=self.hits,misses=self.misses)


media_cache=BoundedCache(entries=8,bytes_limit=2_000_000,ttl=300)


class RequestMetrics:
    def __init__(self):self.lock=threading.Lock();self.routes={};self.started=time.monotonic()
    def record(self,family,status,milliseconds,size):
        with self.lock:
            key=family+':'+str(status//100)+'xx'
            row=self.routes.setdefault(key,dict(requests=0,totalMs=0,maxMs=0,responseBytes=0))
            row['requests']+=1;row['totalMs']+=milliseconds;row['maxMs']=max(row['maxMs'],milliseconds);row['responseBytes']+=size
    def snapshot(self):
        with self.lock:
            return {'uptimeSeconds':round(time.monotonic()-self.started),'routes':{
                key:dict(requests=r['requests'],meanMs=round(r['totalMs']/r['requests'],2),maxMs=round(r['maxMs'],2),responseBytes=r['responseBytes']) for key,r in self.routes.items()}}


metrics=RequestMetrics()
