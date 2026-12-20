#!/usr/bin/env python3
"""PeerUp API: Clerk accounts, SQLite/PostgreSQL, private learning and provider verification."""
from contextlib import contextmanager
import social
import clerk_auth
import learning
import educators
import recaps
import database
import verification
import argparse, base64, getpass, hashlib, hmac, json, os, re, secrets, sqlite3, sys, threading, time, uuid
from collections import deque
import http_runtime
from runtime_support import media_cache,metrics
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse, parse_qs

SOURCE_FILES=('server.py','social.py','learning.py','clerk_auth.py','educators.py','recaps.py','database.py','verification.py','http_runtime.py','runtime_support.py','job_queue.py','ai_transport.py','course_checkpoints.py')
API_FINGERPRINT=hashlib.sha256(b''.join(Path(__file__).with_name(n).read_bytes() for n in SOURCE_FILES)).hexdigest()

UTC = timezone.utc
SUBJECTS = ['Matematik','Fizik','Kimya','Biyoloji','Türkçe','Edebiyat','Tarih','Coğrafya','İngilizce','Fransızca','Bilgisayar','Felsefe']
DAYS = ['Pzt','Sal','Çar','Per','Cum','Cmt','Paz']
DB = None
RATE = {}
RATE_LOCK = threading.Lock()

def now(): return datetime.now(UTC)
def stamp(d=None): return (d or now()).astimezone(UTC).isoformat(timespec='seconds').replace('+00:00','Z')
def dt(s):
    try:
        value = datetime.fromisoformat(str(s).replace('Z','+00:00'))
        if value.tzinfo is None: raise ValueError()
        return value.astimezone(UTC)
    except (ValueError, TypeError): raise APIError(422, 'Geçerli bir tarih ve saat seç.')
def ident(): return str(uuid.uuid4()).upper()
def digest(s): return hashlib.sha256(s.encode()).hexdigest()
def password_hash(p):
    salt = secrets.token_bytes(16)
    return base64.b64encode(salt).decode()+':'+base64.b64encode(hashlib.pbkdf2_hmac('sha256', p.encode(), salt, 310000)).decode()
def password_ok(p, stored):
    if ':' not in stored: return False
    salt, expected = stored.split(':')
    candidate = hashlib.pbkdf2_hmac('sha256', p.encode(), base64.b64decode(salt), 310000)
    return hmac.compare_digest(candidate, base64.b64decode(expected))
@contextmanager
def conn():
    with database.connect(DB) as c:yield c

def init_db(path):
    global DB
    learning.stop_workers()
    database.close_pools()
    DB = str(path)
    learning.setup(globals())
    social.setup(globals())
    if not database.is_postgres(DB):Path(DB).parent.mkdir(parents=True, exist_ok=True)
    with conn() as c:
        c.execute('PRAGMA journal_mode=WAL')
        c.executescript('''
        CREATE TABLE IF NOT EXISTS users(id TEXT PRIMARY KEY,email TEXT UNIQUE NOT NULL,password TEXT NOT NULL,role TEXT NOT NULL DEFAULT 'student',profile TEXT NOT NULL,created TEXT NOT NULL,terms TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS tokens(hash TEXT PRIMARY KEY,user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,expires REAL NOT NULL);
        CREATE TABLE IF NOT EXISTS applications(id TEXT PRIMARY KEY,user_id TEXT UNIQUE NOT NULL REFERENCES users(id) ON DELETE CASCADE,payload TEXT NOT NULL,status TEXT NOT NULL DEFAULT 'pending',review_note TEXT NOT NULL DEFAULT '',created TEXT NOT NULL,reviewed TEXT);
        CREATE TABLE IF NOT EXISTS bookings(id TEXT PRIMARY KEY,student_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,tutor_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,subject TEXT NOT NULL,topic TEXT NOT NULL,start TEXT NOT NULL,duration INTEGER NOT NULL,format TEXT NOT NULL,status TEXT NOT NULL,created TEXT NOT NULL,completed TEXT);
        CREATE TABLE IF NOT EXISTS booking_keys(user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,key TEXT NOT NULL,booking_id TEXT NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,PRIMARY KEY(user_id,key));
        CREATE TABLE IF NOT EXISTS reflections(booking_id TEXT NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,notes TEXT NOT NULL DEFAULT '',reflection TEXT NOT NULL DEFAULT '',feedback TEXT NOT NULL DEFAULT '',PRIMARY KEY(booking_id,user_id));
        CREATE TABLE IF NOT EXISTS messages(id TEXT PRIMARY KEY,booking_id TEXT NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,sender_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,text TEXT NOT NULL,created TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS plans(user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,payload TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS offers(id TEXT PRIMARY KEY,user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,payload TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS goals(user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,target INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS reports(id TEXT PRIMARY KEY,reporter_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,peer_id TEXT REFERENCES users(id) ON DELETE CASCADE,reason TEXT NOT NULL,detail TEXT NOT NULL,status TEXT NOT NULL DEFAULT 'open',created TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS blocks(user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,peer_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,PRIMARY KEY(user_id,peer_id));
        CREATE INDEX IF NOT EXISTS booking_time ON bookings(start,status);
        CREATE INDEX IF NOT EXISTS message_booking ON messages(booking_id,created);
        ''')
        c.execute("CREATE TABLE IF NOT EXISTS deleted_clerk_accounts(subject TEXT PRIMARY KEY)")
        c.execute("CREATE TABLE IF NOT EXISTS handles(user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,username TEXT UNIQUE COLLATE NOCASE NOT NULL)")
        c.execute('CREATE UNIQUE INDEX IF NOT EXISTS handles_lower ON handles(lower(username))')
        social.schema(c)
        learning.schema(c)
        educators.schema(c)
        verification.schema(c)
        recaps.schema(c)
        c.execute("CREATE TABLE IF NOT EXISTS clerk_identities(subject TEXT PRIMARY KEY,user_id TEXT UNIQUE NOT NULL REFERENCES users(id) ON DELETE CASCADE)")
        c.executescript('''
        CREATE INDEX IF NOT EXISTS bookings_student_start ON bookings(student_id,start);
        CREATE INDEX IF NOT EXISTS bookings_tutor_start ON bookings(tutor_id,start);
        CREATE INDEX IF NOT EXISTS applications_status_user ON applications(status,user_id);
        CREATE INDEX IF NOT EXISTS blocks_peer_user ON blocks(peer_id,user_id);
        CREATE INDEX IF NOT EXISTS follows_peer_user ON follows(peer_id,user_id);
        CREATE INDEX IF NOT EXISTS conversations_a ON conversations(a);
        CREATE INDEX IF NOT EXISTS conversations_b ON conversations(b);
        CREATE INDEX IF NOT EXISTS conversations_initiator_created ON conversations(initiator,created);
        CREATE INDEX IF NOT EXISTS calls_conversation_created ON calls(conversation_id,created);
        CREATE INDEX IF NOT EXISTS calls_status_created ON calls(status,created);
        CREATE INDEX IF NOT EXISTS ratings_tutor_created ON tutor_ratings(tutor_id,created);
        CREATE INDEX IF NOT EXISTS media_owner ON media(owner);
        CREATE INDEX IF NOT EXISTS dm_media ON direct_messages(media_id,conversation_id);
        CREATE INDEX IF NOT EXISTS course_results_owner ON course_results(user_id,completed);
        CREATE INDEX IF NOT EXISTS certificates_owner ON certificates(user_id);
        CREATE INDEX IF NOT EXISTS offers_owner ON offers(user_id);
        ''')
        if database.is_postgres(DB):
            c.execute('CREATE INDEX IF NOT EXISTS dm_stable_order ON direct_messages(conversation_id,created,rowid)')

class APIError(Exception):
    def __init__(self, status, message): self.status=status; self.message=message

def text(value, maximum=300, required=True):
    if not isinstance(value,str) or len(value)>maximum or (required and not value.strip()): raise APIError(422,'Lütfen gerekli alanları geçerli bilgilerle tamamla.')
    return value.strip()
def valid_profile(p):
    if not isinstance(p,dict): raise APIError(422,'Profil bilgileri eksik.')
    p = dict(p); p['name']=text(p.get('name'),30)
    if type(p.get('grade')) is not int or p['grade'] not in range(9,13): raise APIError(422,'Sınıf düzeyi 9–12 olmalı.')
    for k in ('needs','offers'):
        if not isinstance(p.get(k),list) or any(s not in SUBJECTS for s in p[k]): raise APIError(422,'Geçerli dersler seç.')
        p[k]=list(dict.fromkeys(p[k]))
    if not p['needs'] and not p['offers']: raise APIError(422,'En az bir ders seç.')
    p['topic']=text(p.get('topic',''),100,False)
    if not isinstance(p.get('days'),list) or not p['days'] or any(d not in DAYS for d in p['days']): raise APIError(422,'Uygun günleri seç.')
    for k in ('start','end'):
        if not re.fullmatch(r'(?:[01]\d|2[0-3]):[0-5]\d',str(p.get(k,''))): raise APIError(422,'Saat biçimi HH:mm olmalı.')
    if p['start']>=p['end']: raise APIError(422,'Bitiş saati başlangıçtan sonra olmalı.')
    if p.get('format') not in ('Çevrim içi','Okulda','Her ikisi de'): raise APIError(422,'Öğrenme biçimini seç.')
    p['realName']=text(p.get('realName',''),80,False)
    p['username']=text(p.get('username',''),24,False).lower()
    if p['username'] and not re.fullmatch(r'[a-z][a-z0-9_]{2,23}',p['username']): raise APIError(422,'Kullanıcı adı 3–24 karakter olmalı; harfle başlasın, yalnızca a–z, rakam ve alt çizgi içersin.')
    p['age']=p.get('age')
    if p['age'] is not None and (type(p['age']) is not int or not 13<=p['age']<=99): raise APIError(422,'Yaş 13–99 arasında olmalı.')
    p['learningStyle']=p.get('learningStyle','Birlikte çözerek')
    if p['learningStyle'] not in ['Görerek','Dinleyerek','Birlikte çözerek','Anlatarak']: raise APIError(422,'Öğrenme tercihini seç.')
    p['preferredMinutes']=p.get('preferredMinutes',30);p['preferredGoal']=p.get('preferredGoal',2)
    if type(p['preferredMinutes']) is not int or p['preferredMinutes'] not in (30,45,60) or type(p['preferredGoal']) is not int or not 1<=p['preferredGoal']<=10: raise APIError(422,'Çalışma süreni ve haftalık hedefini kontrol et.')
    return {k:p[k] for k in ('name','realName','username','age','learningStyle','preferredMinutes','preferredGoal','grade','needs','offers','topic','days','start','end','format')}

def reserve_handle(c,user,profile):
    value=profile.get('username','')
    if not value: c.execute('DELETE FROM handles WHERE user_id=?',(user,));return
    try: c.execute('INSERT INTO handles VALUES(?,?) ON CONFLICT(user_id) DO UPDATE SET username=excluded.username',(user,value))
    except sqlite3.IntegrityError: raise APIError(409,'Bu kullanıcı adı alınmış. Başka bir tane deneyelim.')

def enrollment_profile(payload):
    profile=valid_profile(payload)
    if not profile['username']: raise APIError(422,'Profilin için bir kullanıcı adı seç.')
    if len(profile['realName'].split())<2 or any(not any(ch.isalpha() for ch in part) or any(ch.isdigit() for ch in part) for part in profile['realName'].split()):
        raise APIError(422,'Resmî adını ve soyadını eksiksiz yaz.')
    if profile['age'] is None: raise APIError(422,'Yaşını belirt. PeerUp 13 yaş ve üzeri için uygundur.')
    return profile

def create_user(c,email,password,profile,role='student'):
    email=text(email,254).lower()
    if not re.fullmatch(r'[^\s@]+@[^\s@]+\.[^\s@]+',email): raise APIError(422,'Geçerli bir e-posta adresi gir.')
    if not isinstance(password,str) or len(password)<10 or len(password)>128: raise APIError(422,'Parola en az 10 karakter olmalı.')
    user=ident()
    profile=valid_profile(profile)
    if not c.in_transaction: c.execute('BEGIN IMMEDIATE')
    try: c.execute('INSERT INTO users VALUES(?,?,?,?,?,?,?)',(user,email,password_hash(password),role,json.dumps(profile),stamp(),'peerup-local-v1'))
    except sqlite3.IntegrityError: raise APIError(409,'Bu e-posta ile bir hesap zaten var.')
    reserve_handle(c,user,profile);c.execute('INSERT INTO goals VALUES(?,?)',(user,profile['preferredGoal']))
    return user

def issue_token(c,user):
    token=secrets.token_urlsafe(40)
    c.execute('INSERT INTO tokens VALUES(?,?,?)',(digest(token),user,time.time()+30*86400))
    c.execute('DELETE FROM tokens WHERE expires<?',(time.time(),))
    return token

def application(c,user):
    row=c.execute('SELECT * FROM applications WHERE user_id=?',(user,)).fetchone()
    if not row: return None
    p=json.loads(row['payload']);p.update(id=row['id'],status=row['status'],reviewNote=row['review_note'],createdAt=row['created'])
    return p

def peer_list(c,user):
    out=[]
    rows=c.execute("""SELECT a.*,u.profile,s.payload AS social_payload,r.average,r.rating_count,
        CASE WHEN sample.user_id IS NULL THEN 0 ELSE 1 END AS is_sample
        FROM applications a JOIN users u ON u.id=a.user_id
        LEFT JOIN social_profiles s ON s.user_id=a.user_id
        LEFT JOIN (SELECT tutor_id,AVG(stars) AS average,COUNT(*) AS rating_count FROM tutor_ratings GROUP BY tutor_id) r ON r.tutor_id=a.user_id
        LEFT JOIN sample_users sample ON sample.user_id=a.user_id
        WHERE a.status='approved' AND a.user_id!=? AND NOT EXISTS
        (SELECT 1 FROM blocks b WHERE (b.user_id=? AND b.peer_id=a.user_id) OR (b.peer_id=? AND b.user_id=a.user_id))""",(user,user,user))
    for r in rows:
        a=json.loads(r['payload']);p=json.loads(r['profile'])
        s=social.social_value(r['social_payload'])
        if not s['discoverable']: continue
        out.append({'id':r['user_id'],'name':p['name'],'subject':a['subjects'][0],'subjects':a['subjects'],'topic':a['headline'],'needs':'','grade':p['grade'],'days':a['days'],'time':a['start']+'–'+a['end'],'emoji':'👤','colorIndex':len(out)%3,'bio':a['bio'],'format':a['format'],'experience':a['experience'],'reviewed':True,'reviewSource':a.get('reviewSource','coordinator'),'avatarID':s['avatarID'],'rating':round(float(r['average']),1) if r['average'] else None,'ratingCount':r['rating_count'] or 0,'isSample':bool(r['is_sample'])})
    return out

def member_booking(c,user,bid):
    row=c.execute('SELECT * FROM bookings WHERE id=?',(bid,)).fetchone()
    if not row or user not in (row['student_id'],row['tutor_id']): raise APIError(404,'Oturum bulunamadı.')
    return row

def sessions(c,user):
    out=[]
    rows=c.execute('''SELECT b.*,u.profile AS peer_profile,r.notes,r.reflection,r.feedback FROM bookings b
        JOIN users u ON u.id=CASE WHEN b.student_id=? THEN b.tutor_id ELSE b.student_id END
        LEFT JOIN reflections r ON r.booking_id=b.id AND r.user_id=?
        WHERE b.student_id=? OR b.tutor_id=? ORDER BY b.start''',(user,user,user,user)).fetchall()
    messages={}
    for m in c.execute('''SELECT m.*,u.profile FROM messages m JOIN users u ON u.id=m.sender_id
        JOIN bookings b ON b.id=m.booking_id WHERE b.student_id=? OR b.tutor_id=?
        ORDER BY m.created,m.rowid''',(user,user)):
        messages.setdefault(m['booking_id'],[]).append({'id':m['id'],'senderName':json.loads(m['profile'])['name'],'text':m['text'],'date':m['created'],'isMine':m['sender_id']==user})
    for r in rows:
        other=r['tutor_id'] if user==r['student_id'] else r['student_id']
        p=json.loads(r['peer_profile'])
        status={'pending':'Davet' if user==r['tutor_id'] else 'Yanıt bekleniyor','confirmed':'Planlandı','completed':'Tamamlandı','cancelled':'İptal edildi','declined':'Reddedildi'}[r['status']]
        d={'id':r['id'],'peerName':p['name'],'peerID':other,'isTutor':user==r['tutor_id'],'subject':r['subject'],'topic':r['topic'],'date':r['start'],'duration':r['duration'],'format':r['format'],'status':status,'notes':r['notes'] or '', 'reflection':r['reflection'] or '', 'feedback':r['feedback'] or '', 'messages':messages.get(r['id'],[])}
        if r['completed']: d['completedAt']=r['completed']
        out.append(d)
    return out

def snapshot(c,user):
    u=c.execute('SELECT * FROM users WHERE id=?',(user,)).fetchone()
    goal=c.execute('SELECT target FROM goals WHERE user_id=?',(user,)).fetchone()
    plan=c.execute('SELECT payload FROM plans WHERE user_id=?',(user,)).fetchone()
    offers=[json.loads(r[0]) for r in c.execute('SELECT payload FROM offers WHERE user_id=?',(user,))]
    return {'onboarded':True,'profile':json.loads(u['profile']),'weeklyGoal':goal[0] if goal else 2,'sessions':sessions(c,user),'plan':json.loads(plan[0]) if plan else None,'offers':offers,'reports':[], 'blockedPeers':[r[0] for r in c.execute('SELECT peer_id FROM blocks WHERE user_id=?',(user,))],'userID':user,'role':u['role'],'email':u['email'],'tutorApplication':application(c,user)}

def accept_conflicts(c,row):
    begin=dt(row['start']);end=begin+timedelta(minutes=row['duration'])
    for b in c.execute("SELECT * FROM bookings WHERE status='confirmed' AND id!=? AND (student_id IN (?,?) OR tutor_id IN (?,?))",(row['id'],row['student_id'],row['tutor_id'],row['student_id'],row['tutor_id'])):
        if begin < dt(b['start'])+timedelta(minutes=b['duration']) and end>dt(b['start']): raise APIError(409,'Bu zaman aralığında başka bir onaylı oturum var.')

def health():
    return {'status':'ok','service':'PeerUp API','auth':'clerk' if clerk_auth.enabled() else 'local','clerkIssuer':clerk_auth.issuer() or None,'apiVersion':'pip-interactions-2','apiFingerprint':API_FINGERPRINT,'aiModel':os.environ.get('OPENROUTER_MODEL','nvidia/nemotron-3.5-super-vl:free'),'aiConfigured':bool(os.environ.get('OPENROUTER_API_KEY')),'phoneConfigured':verification.phone_enabled(),'emailDeliveryConfigured':all(os.environ.get(k) for k in ('RESEND_API_KEY','RESEND_FROM_EMAIL','CLERK_WEBHOOK_SECRET')),'storage':'postgresql' if database.is_postgres(DB) else 'sqlite'}

def allow_request(headers,address,path):
    token=headers.get('Authorization','')
    category='auth' if path.startswith('/auth/') else 'api'
    actor=digest(token)[:32] if token.startswith('Bearer ') and len(token)<=16400 else address
    key=(actor,category);current=time.monotonic();limit=20 if category=='auth' else 180
    with RATE_LOCK:
        if len(RATE)>1024:
            for old in list(RATE):
                if not RATE[old] or RATE[old][-1]<=current-60:del RATE[old]
        if key not in RATE and len(RATE)>=4096:raise APIError(429,'Sunucu yoğun. Bir dakika sonra tekrar dene.')
        for bucket,maximum in ((('instance','all'),3000),(key,limit)):
            values=RATE.setdefault(bucket,deque())
            while values and values[0]<=current-60:values.popleft()
            if len(values)>=maximum:raise APIError(429,'Çok fazla istek. Bir dakika sonra tekrar dene.')
        RATE[('instance','all')].append(current);RATE[key].append(current)

def route(method,path,payload,headers):
    if method=='GET' and path=='/health':return health()
    parts=path.strip('/').split('/')
    with conn() as c:
        if method=='GET' and path=='/ready':
            c.execute('SELECT id FROM users LIMIT 1').fetchone();return {'status':'ready'}
        if method=='GET' and len(parts)==3 and parts[:2]==['certificates','verify']:
            r=c.execute('SELECT id,name,lessons,issued FROM certificates WHERE token=?',(parts[2],)).fetchone()
            if not r:raise APIError(404,'Belge bulunamadı veya silinmiş.')
            return dict(r,kind='PeerUp practice participation',accredited=False,criteria='20 unique AI practice quizzes passed at 80% or above')
        if method=='POST' and path in ('/auth/register','/auth/login'):
            if clerk_auth.enabled() or os.environ.get('PEERUP_ALLOW_LOCAL_TEST_AUTH')!='1': raise APIError(410,'Giriş işlemini Clerk ile tamamla.')
            if path.endswith('register'):
                if payload.get('acceptedTerms') is not True: raise APIError(422,'Kullanım açıklamasını kabul et.')
                user=create_user(c,payload.get('email'),payload.get('password'),payload.get('profile'))
            else:
                email=text(payload.get('email'),254).lower();password=text(payload.get('password'),128)
                u=c.execute('SELECT * FROM users WHERE email=?',(email,)).fetchone()
                if not u or not password_ok(password,u['password']): raise APIError(401,'E-posta veya parola hatalı.')
                user=u['id']
            return {'token':issue_token(c,user),'data':snapshot(c,user)}
        token=headers.get('Authorization','').removeprefix('Bearer ')
        if clerk_auth.enabled():
            try: claims=clerk_auth.verify(token)
            except ImportError: raise APIError(503,'Clerk bağımlılıkları eksik. Start Backend.command ile başlat.')
            except Exception as error:
                if error.__class__.__name__=='PyJWKClientConnectionError': raise APIError(503,'Clerk doğrulamasına ulaşılamadı. Biraz sonra tekrar dene.')
                raise APIError(401,'Clerk oturumu doğrulanamadı. Tekrar giriş yap.')
            subject=claims['sub']
            auth=c.execute('SELECT user_id FROM clerk_identities WHERE subject=?',(subject,)).fetchone()
            removed=c.execute('SELECT 1 FROM deleted_clerk_accounts WHERE subject=?',(subject,)).fetchone()
            if removed:
                if method=='DELETE' and path=='/me': return {'ok':True}
                raise APIError(410,'PeerUp kayıtların silindi. Clerk hesabını silme adımını tamamla.')
            if method=='POST' and path=='/auth/username-check':
                value=text(payload.get('username'),24).lower()
                if not re.fullmatch(r'[a-z][a-z0-9_]{2,23}',value): raise APIError(422,'Kullanıcı adı 3–24 karakter olmalı; harfle başlasın, yalnızca a–z, rakam ve alt çizgi içersin.')
                owner=c.execute('SELECT user_id FROM handles WHERE lower(username)=?',(value,)).fetchone()
                return {'available':owner is None or (auth is not None and owner[0]==auth[0])}
            if method=='POST' and path=='/auth/clerk':
                if not auth:
                    if payload.get('acceptedTerms') is not True: raise APIError(422,'Kullanım açıklamasını kabul et.')
                    profile=enrollment_profile(payload.get('profile'));user=ident()
                    c.execute('BEGIN IMMEDIATE')
                    auth=c.execute('SELECT user_id FROM clerk_identities WHERE subject=?',(subject,)).fetchone()
                    if not auth:
                        c.execute('INSERT INTO users VALUES(?,?,?,?,?,?,?)',(user,subject+'@identity.peerup.invalid','clerk-managed','student',json.dumps(profile),stamp(),'peerup-clerk-v1'))
                        c.execute('INSERT INTO clerk_identities VALUES(?,?)',(subject,user));reserve_handle(c,user,profile);c.execute('INSERT INTO goals VALUES(?,?)',(user,profile['preferredGoal']))
                    else: user=auth[0]
                else: user=auth[0]
                return snapshot(c,user)
            if not auth: raise APIError(409,'Öğrenme profilini tamamla.')
        else:
            if os.environ.get('PEERUP_ALLOW_LOCAL_TEST_AUTH')!='1': raise APIError(503,'Sunucuda Clerk yapılandırması eksik. Yerel parola girişi kapalı.')
            if path=='/auth/clerk': raise APIError(503,'Sunucuda CLERK_ISSUER_URL yapılandırılmalı.')
            auth=c.execute('SELECT user_id FROM tokens WHERE hash=? AND expires>?',(digest(token),time.time())).fetchone()
        if not auth: raise APIError(401,'Oturumun sona erdi. Tekrar giriş yap.')
        user=auth[0];u=c.execute('SELECT * FROM users WHERE id=?',(user,)).fetchone()
        if path.startswith('/admin/') and u['role']!='admin': raise APIError(403,'Bu işlem için koordinatör yetkisi gerekir.')
        if method=='GET' and path=='/admin/diagnostics':
            import resource
            peak=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
            return dict(metrics.snapshot(),peakResidentBytes=peak if sys.platform=='darwin' else peak*1024,database=database.stats(DB),mediaCache=media_cache.stats(),authCache=clerk_auth._verified.stats(),jobs={r['status']:r['n'] for r in c.execute('SELECT status,COUNT(*) AS n FROM ai_jobs GROUP BY status')})
        response=verification.handle(c,user,method,path,payload)
        if response is not None:return response
        response=learning.handle(c,user,method,path,payload)
        if response is not None:return response
        response=recaps.handle(c,user,method,path,payload,globals())
        if response is not None:return response
        response=social.handle(c,user,method,path,payload,globals())
        if response is not None: return response
        if method=='POST' and path=='/auth/logout': c.execute('DELETE FROM tokens WHERE hash=?',(digest(token),));return {'ok':True}
        if method=='GET' and path=='/me': return snapshot(c,user)
        if method=='PATCH' and path=='/me/profile':
            p=valid_profile(payload);c.execute('BEGIN IMMEDIATE');reserve_handle(c,user,p);c.execute('UPDATE users SET profile=? WHERE id=?',(json.dumps(p),user));c.execute('INSERT INTO goals VALUES(?,?) ON CONFLICT(user_id) DO UPDATE SET target=excluded.target',(user,p['preferredGoal']))
            ar=c.execute("SELECT payload FROM applications WHERE user_id=? AND status='approved'",(user,)).fetchone()
            if ar:
                ap=json.loads(ar[0]);ap.update({k:p[k] for k in ('days','start','end','format')});c.execute('UPDATE applications SET payload=? WHERE user_id=?',(json.dumps(ap),user))
            return snapshot(c,user)
        if method=='PUT' and path=='/me/goal':
            goal=payload.get('target')
            if type(goal) is not int or not 1<=goal<=10: raise APIError(422,'1–10 arasında bir hedef seç.')
            c.execute('BEGIN IMMEDIATE');c.execute('INSERT OR REPLACE INTO goals VALUES(?,?)',(user,goal));p=json.loads(u['profile']);p['preferredGoal']=goal;c.execute('UPDATE users SET profile=? WHERE id=?',(json.dumps(p),user));return snapshot(c,user)
        if method=='GET' and path=='/tutors': return peer_list(c,user)
        if method=='POST' and path=='/tutor-application':
            a={k:payload.get(k) for k in ('subjects','headline','bio','experience','days','start','end','format')}
            if not isinstance(a['subjects'],list) or not a['subjects'] or any(s not in SUBJECTS for s in a['subjects']): raise APIError(422,'En az bir geçerli ders seç.')
            a['headline']=text(a['headline'],80);a['bio']=text(a['bio'],1500);a['experience']=text(a['experience'],500)
            base=json.loads(u['profile']);base.update(offers=a['subjects'],days=a['days'],start=a['start'],end=a['end'],format=a['format']);valid_profile(base)
            c.execute('BEGIN IMMEDIATE')
            existing=c.execute('SELECT id,status FROM applications WHERE user_id=?',(user,)).fetchone()
            if existing and existing['status'] in ('pending','approved'): raise APIError(409,'İncelenen veya onaylı bir başvurun zaten var.')
            if payload.get('assessmentID') is not None:a=educators.attach_evidence(c,user,a,payload)
            c.execute('INSERT INTO applications(id,user_id,payload,status,created) VALUES(?,?,?,?,?) ON CONFLICT(user_id) DO UPDATE SET payload=excluded.payload,status=excluded.status,review_note=\'\',created=excluded.created,reviewed=NULL',(ident(),user,json.dumps(a),'pending',stamp()))
            return snapshot(c,user)
        if method=='GET' and path=='/admin/applications':
            out=[]
            for a in c.execute('SELECT a.user_id,u.profile,u.email FROM applications a JOIN users u ON u.id=a.user_id ORDER BY a.created'):
                v=application(c,a['user_id']);v.update(userID=a['user_id'],name=json.loads(a['profile'])['name'],email=a['email']);out.append(v)
            return out
        if method=='POST' and len(parts)==3 and parts[0:2]==['admin','applications']:
            state=payload.get('status')
            if state not in ('approved','rejected'): raise APIError(422,'Geçerli inceleme kararı seç.')
            a=c.execute('SELECT * FROM applications WHERE id=?',(parts[2],)).fetchone()
            if not a: raise APIError(404,'Başvuru bulunamadı.')
            ap=json.loads(a['payload']);ap['reviewSource']='coordinator'
            if ap.get('aiReview',{}).get('status')=='reviewing':ap['aiReview']={'status':'superseded','summary':'Koordinatör başvurunu inceleyip karar verdi.'}
            c.execute('UPDATE applications SET status=?,review_note=?,reviewed=?,payload=? WHERE id=?',(state,text(payload.get('reviewNote',''),500,False),stamp(),json.dumps(ap),a['id']))
            if state=='approved': c.execute("UPDATE users SET role='tutor' WHERE id=? AND role!='admin'",(a['user_id'],))
            elif a['status']=='approved': c.execute("UPDATE users SET role='student' WHERE id=? AND role!='admin'",(a['user_id'],))
            return {'ok':True}
        if method=='POST' and path=='/bookings':
            key=text(headers.get('Idempotency-Key',''),100)
            c.execute('BEGIN IMMEDIATE')
            old=c.execute('SELECT booking_id FROM booking_keys WHERE user_id=? AND key=?',(user,key)).fetchone()
            if old: c.execute('COMMIT');return snapshot(c,user)
            tutor=payload.get('tutorID');a=c.execute("SELECT payload FROM applications WHERE user_id=? AND status='approved'",(tutor,)).fetchone()
            sample=bool(c.execute('SELECT 1 FROM sample_users WHERE user_id=?',(tutor,)).fetchone())
            peer=c.execute('SELECT profile FROM users WHERE id=?',(tutor,)).fetchone()
            if not peer or tutor==user: raise APIError(422,'Başka bir kişi seç.')
            if social.blocked(c,user,tutor):raise APIError(403,'Bu kişiyle rezervasyon oluşturulamıyor.')
            social.public_profile(c,tutor,user)
            profile=json.loads(peer[0])
            a=json.loads(a[0]) if a else dict(profile,subjects=list(dict.fromkeys(profile.get('offers',[])+profile.get('needs',[]))) or SUBJECTS)
            if c.execute('SELECT 1 FROM blocks WHERE (user_id=? AND peer_id=?) OR (user_id=? AND peer_id=?)',(user,tutor,tutor,user)).fetchone(): raise APIError(403,'Bu kişiyle rezervasyon oluşturulamıyor.')
            subject=payload.get('subject')
            if subject not in a['subjects']: raise APIError(422,'Eğitmenin destek verdiği bir ders seç.')
            start=dt(payload.get('date'));duration=payload.get('duration');format=payload.get('format')
            if start<=now() or start>now()+timedelta(days=90) or type(duration) is not int or duration not in (30,45,60): raise APIError(422,'Önümüzdeki 90 günde geçerli bir zaman ve süre seç.')
            if format not in ('Çevrim içi','Okulda') or a['format'] not in (format,'Her ikisi de'): raise APIError(422,'Eğitmenin desteklediği öğrenme biçimini seç.')
            # Local pilot uses Europe/Istanbul (UTC+3), independent of server timezone.
            local=start.astimezone(timezone(timedelta(hours=3)));finish=local+timedelta(minutes=duration)
            if DAYS[local.weekday()] not in a['days'] or local.strftime('%H:%M')<a['start'] or finish.date()!=local.date() or finish.strftime('%H:%M')>a['end']: raise APIError(409,'Bu zaman eğitmenin uygun saatlerinin dışında.')
            bid=ident();row={'id':bid,'start':stamp(start),'duration':duration,'student_id':user,'tutor_id':tutor};accept_conflicts(c,row)
            topic=text(payload.get('topic'),100)
            c.execute('INSERT INTO bookings VALUES(?,?,?,?,?,?,?,?,?,?,?)',(bid,user,tutor,subject,topic,stamp(start),duration,format,'confirmed' if sample else 'pending',stamp(),None))
            c.execute('INSERT INTO booking_keys VALUES(?,?,?)',(user,key,bid));c.execute('COMMIT');return snapshot(c,user)
        if len(parts)>=2 and parts[0]=='bookings':
            b=member_booking(c,user,parts[1])
            if method=='POST' and len(parts)==3:
                action=parts[2]
                if action in ('accept','decline'):
                    if user!=b['tutor_id'] or b['status']!='pending': raise APIError(409,'Bu davete yanıt verilemiyor.')
                    c.execute('BEGIN IMMEDIATE');b=member_booking(c,user,parts[1])
                    if b['status']!='pending': raise APIError(409,'Davet zaten yanıtlandı.')
                    if action=='accept':
                        if dt(b['start'])<=now(): raise APIError(409,'Oturum zamanı geçmiş. Yeni bir rezervasyon oluştur.')
                        accept_conflicts(c,b)
                    c.execute('UPDATE bookings SET status=? WHERE id=?',('confirmed' if action=='accept' else 'declined',b['id']));c.execute('COMMIT')
                elif action=='cancel':
                    if b['status'] not in ('pending','confirmed'): raise APIError(409,'Bu oturum iptal edilemiyor.')
                    c.execute("UPDATE bookings SET status='cancelled' WHERE id=?",(b['id'],))
                elif action=='complete':
                    if b['status'] not in ('confirmed','completed'): raise APIError(409,'Onaylı bir oturumu tamamlayabilirsin.')
                    if dt(b['start'])+timedelta(minutes=b['duration'])>now(): raise APIError(409,'Oturumun planlanan bitişinden sonra tamamlayabilirsin.')
                    reflection=text(payload.get('reflection',''),2000,False);feedback=text(payload.get('feedback','Faydalıydı'),100)
                    c.execute('INSERT INTO reflections(booking_id,user_id,reflection,feedback) VALUES(?,?,?,?) ON CONFLICT(booking_id,user_id) DO UPDATE SET reflection=excluded.reflection,feedback=excluded.feedback',(b['id'],user,reflection,feedback))
                    c.execute("UPDATE bookings SET status='completed',completed=COALESCE(completed,?) WHERE id=?",(stamp(),b['id']))
                elif action=='notes':
                    notes=text(payload.get('notes',''),5000,False)
                    c.execute('INSERT INTO reflections(booking_id,user_id,notes) VALUES(?,?,?) ON CONFLICT(booking_id,user_id) DO UPDATE SET notes=excluded.notes',(b['id'],user,notes))
                elif action=='messages':
                    if b['status'] not in ('pending','confirmed','completed'): raise APIError(409,'Bu oturumda mesajlaşma kapalı.')
                    if c.execute('SELECT 1 FROM blocks WHERE (user_id=? AND peer_id=?) OR (user_id=? AND peer_id=?)',(b['student_id'],b['tutor_id'],b['tutor_id'],b['student_id'])).fetchone(): raise APIError(403,'Bu kişiyle mesajlaşma kapalı.')
                    c.execute('INSERT INTO messages VALUES(?,?,?,?,?)',(ident(),b['id'],user,text(payload.get('text'),2000),stamp()))
                else: raise APIError(404,'İşlem bulunamadı.')
                return snapshot(c,user)
        if method=='POST' and path=='/offers':
            subject=payload.get('subject')
            if subject not in SUBJECTS: raise APIError(422,'Geçerli bir ders seç.')
            p={'id':ident(),'subject':subject,'topic':text(payload.get('topic'),100),'detail':text(payload.get('detail',''),1500,False)}
            c.execute('INSERT INTO offers VALUES(?,?,?)',(p['id'],user,json.dumps(p)));return snapshot(c,user)
        if method=='DELETE' and len(parts)==2 and parts[0]=='offers': c.execute('DELETE FROM offers WHERE id=? AND user_id=?',(parts[1],user));return snapshot(c,user)
        if method=='POST' and path=='/plans':
            subject=payload.get('subject');topic=text(payload.get('topic'),100);minutes=payload.get('duration');goal=text(payload.get('goal'),100)
            if subject not in SUBJECTS or minutes not in (30,45,60): raise APIError(422,'Geçerli bir ders ve süre seç.')
            remain=minutes-10
            steps=[('Bildiklerini hatırla',topic+' hakkında üç şey yaz.',5),('Bir örneği incele','Her adımın nedenini kendine sor.',(remain+1)//2),('Çöz ve bir arkadaşına anlat','Benzer bir örneği kendi başına dene.',remain//2),('Sonraki adımı belirle','Zorlandığın noktayı yaz.',5)]
            p={'subject':subject,'topic':topic,'goal':goal,'steps':[{'id':ident(),'title':t,'detail':d,'minutes':m,'done':False} for t,d,m in steps]}
            c.execute('INSERT OR REPLACE INTO plans VALUES(?,?)',(user,json.dumps(p)));return snapshot(c,user)
        if method=='PATCH' and len(parts)==3 and parts[0:2]==['plans','steps']:
            row=c.execute('SELECT payload FROM plans WHERE user_id=?',(user,)).fetchone()
            if not row: raise APIError(404,'Plan bulunamadı.')
            p=json.loads(row[0]);step=next((x for x in p['steps'] if x['id']==parts[2]),None)
            if not step or type(payload.get('done')) is not bool: raise APIError(422,'Geçerli bir plan adımı seç.')
            step['done']=payload['done'];c.execute('UPDATE plans SET payload=? WHERE user_id=?',(json.dumps(p),user));return snapshot(c,user)
        if method=='POST' and path=='/reports':
            peer=payload.get('peerID')
            if not c.execute('SELECT 1 FROM users WHERE id=?',(peer,)).fetchone(): raise APIError(404,'Kişi bulunamadı.')
            c.execute('INSERT INTO reports(id,reporter_id,peer_id,reason,detail,created) VALUES(?,?,?,?,?,?)',(ident(),user,peer,text(payload.get('reason'),100),text(payload.get('detail',''),2000,False),stamp()));return {'ok':True}
        if method=='GET' and path=='/admin/reports': return [dict(r) for r in c.execute('SELECT * FROM reports ORDER BY created DESC')]
        if method=='POST' and len(parts)==3 and parts[:2]==['admin','reports']:
            if payload.get('status') not in ('open','resolved'): raise APIError(422,'Geçerli bir durum seç.')
            c.execute('UPDATE reports SET status=? WHERE id=?',(payload['status'],parts[2]));return {'ok':True}
        if method in ('POST','DELETE') and len(parts)==2 and parts[0]=='blocks':
            peer=parts[1]
            if peer==user or not c.execute('SELECT 1 FROM users WHERE id=?',(peer,)).fetchone(): raise APIError(422,'Geçerli bir kişi seç.')
            if method=='POST':
                c.execute('INSERT OR IGNORE INTO blocks VALUES(?,?)',(user,peer));c.execute('DELETE FROM follows WHERE (user_id=? AND peer_id=?) OR (user_id=? AND peer_id=?)',(user,peer,peer,user));c.execute("UPDATE calls SET status='ended',ended=? WHERE conversation_id IN (SELECT id FROM conversations WHERE (a=? AND b=?) OR (a=? AND b=?))",(stamp(),user,peer,peer,user))
            else: c.execute('DELETE FROM blocks WHERE user_id=? AND peer_id=?',(user,peer))
            return snapshot(c,user)
        if method=='GET' and path=='/me/export':
            d=snapshot(c,user);d['verification']=dict(c.execute('SELECT phone,verified_at FROM verified_phones WHERE user_id=?',(user,)).fetchone() or {});d['socialProfile']=social.public_profile(c,user,user);d['conversations']=[social.dm_data(c,user,r) for r in c.execute('SELECT * FROM conversations WHERE a=? OR b=?',(user,user))];
            for conversation in d['conversations']:
                for call in conversation['calls']: call['secret']=None
            d['lessonRecaps']=[recaps.handle(c,user,'GET','/bookings/'+r['booking_id']+'/recap',{},globals()) for r in c.execute("SELECT r.booking_id FROM lesson_recaps r JOIN bookings b ON b.id=r.booking_id WHERE b.status='completed' AND (b.student_id=? OR b.tutor_id=?)",(user,user)).fetchall()]
            d['reports']=[dict(r) for r in c.execute('SELECT * FROM reports WHERE reporter_id=?',(user,))];d['focusSessions']=[dict(r) for r in c.execute('SELECT * FROM focus_sessions WHERE user_id=?',(user,))];d['learningBookmarks']=[dict(r) for r in c.execute('SELECT * FROM learning_bookmarks WHERE user_id=?',(user,))];d['courses']=[learning.course_data(c,r) for r in c.execute('SELECT * FROM learning_courses WHERE user_id=?',(user,))];d['courseContents']=[dict(r) for r in c.execute('SELECT * FROM learning_courses WHERE user_id=?',(user,))];d['courseResults']=[dict(r) for r in c.execute('SELECT * FROM course_results WHERE user_id=?',(user,))];d['courseCheckpointResults']=[dict(r) for r in c.execute('SELECT * FROM course_checkpoint_results WHERE user_id=?',(user,))];d['coursePracticeChecks']=[dict(r) for r in c.execute('SELECT * FROM course_practice_checks WHERE user_id=?',(user,))];d['educatorAssessments']=[dict(educators.clean_assessment(r),createdAt=r['created'],state=r['state'],submission=json.loads(r['submission']) if r['submission'] else None) for r in c.execute('SELECT * FROM educator_assessments WHERE user_id=?',(user,))];d['learning']=learning.summary(c,user);d['learningItems']=[learning.item(r,reveal=True) for r in c.execute('SELECT * FROM learning_items WHERE user_id=? ORDER BY created',(user,))];d['quizResults']=[dict(r) for r in c.execute('SELECT * FROM quiz_results WHERE user_id=?',(user,))];d['aiJobs']=[dict(r) for r in c.execute('SELECT * FROM ai_jobs WHERE user_id=?',(user,))];d['writtenResults']=[dict(r) for r in c.execute('SELECT * FROM written_results WHERE user_id=?',(user,))];d['pipMessages']=[dict(r) for r in c.execute('SELECT turn,question,answer,created FROM pip_messages WHERE user_id=? ORDER BY turn',(user,))];d['lessonMessages']=[dict(r) for r in c.execute('SELECT m.* FROM lesson_messages m JOIN learning_items i ON i.id=m.lesson_id WHERE i.user_id=?',(user,))];d['ratings']=[dict(r) for r in c.execute('SELECT * FROM tutor_ratings WHERE student_id=?',(user,))];return d
        if method=='DELETE' and path=='/me':
            c.execute('BEGIN IMMEDIATE')
            if clerk_auth.enabled(): c.execute('INSERT OR IGNORE INTO deleted_clerk_accounts VALUES(?)',(claims['sub'],))
            verification.schedule_deletion(c,user);c.execute('DELETE FROM users WHERE id=?',(user,));c.execute('COMMIT');return {'ok':True}
        raise APIError(404,'İşlem bulunamadı.')

social.setup(globals())
learning.setup(globals())
verification.setup(globals())

class Handler(BaseHTTPRequestHandler):
    server_version='PeerUp/1.0'
    def log_message(self,*args): pass
    def respond(self,status,p):
        b=json.dumps(p,ensure_ascii=False).encode();self.send_response(status);self.send_header('Content-Type','application/json; charset=utf-8');self.send_header('Cache-Control','no-store');self.send_header('X-Content-Type-Options','nosniff');self.send_header('Content-Length',str(len(b)));self.end_headers();self.wfile.write(b)
    def handle_api(self):
        path=urlparse(self.path).path
        try:
            allow_request(self.headers,self.client_address[0],path)
            length=int(self.headers.get('Content-Length',0))
            if length<0 or length>1500000: raise APIError(413,'İstek çok büyük.')
            raw=self.rfile.read(length) if length else b''
            if self.command=='POST' and path=='/webhooks/clerk/email':
                self.respond(200,verification.webhook(raw,self.headers));return
            p=json.loads(raw) if raw else {}
            if not isinstance(p,dict): raise APIError(422,'Geçerli veri gönder.')
            result=route(self.command,path,p,self.headers)
            if self.command=='GET' and path=='/health': result['listenHost']=self.server.server_address[0]
            self.respond(200,result)
        except APIError as e: self.respond(e.status,{'error':e.message})
        except (json.JSONDecodeError,ValueError): self.respond(400,{'error':'Geçersiz istek.'})
        except Exception as e:
            print('Server error:',type(e).__name__,file=sys.stderr);self.respond(500,{'error':'Sunucu işlemi tamamlayamadı. Tekrar dene.'})
    do_GET=handle_api;do_POST=handle_api;do_PATCH=handle_api;do_PUT=handle_api;do_DELETE=handle_api

def main():
    p=argparse.ArgumentParser();p.add_argument('--db',default=os.environ.get('DATABASE_URL') or str(Path(__file__).parent/'data/peerup.sqlite'));p.add_argument('--host',default='127.0.0.1');p.add_argument('--port',type=int,default=8787);p.add_argument('--create-admin',action='store_true');p.add_argument('--promote-clerk-user');args=p.parse_args();init_db(args.db)
    if args.promote_clerk_user:
        with conn() as c:
            row=c.execute('SELECT user_id FROM clerk_identities WHERE subject=?',(args.promote_clerk_user,)).fetchone()
            if not row: raise SystemExit('No enrolled PeerUp account for that Clerk user. Complete onboarding first.')
            c.execute("UPDATE users SET role='admin' WHERE id=?",(row[0],))
        print('Existing Clerk user granted local coordinator access.');return
    if args.create_admin:
        email=input('Coordinator email: ').strip();password=getpass.getpass('Password (10+ characters): ')
        profile={'name':'Koordinatör','grade':12,'needs':['Matematik'],'offers':[],'topic':'','days':['Pzt'],'start':'09:00','end':'18:00','format':'Her ikisi de'}
        with conn() as c: create_user(c,email,password,profile,role='admin')
        print('Coordinator account created. Sign in through the iOS app.');return

    verification.deletion_worker()
    import uvicorn
    app=http_runtime.Application(sys.modules[__name__],args.host)
    print(f'PeerUp API ready on http://{args.host}:{args.port}',flush=True)
    uvicorn.run(app,host=args.host,port=args.port,workers=1,loop='auto',http='auto',
                proxy_headers=False,server_header=False,access_log=False,backlog=128,
                limit_concurrency=64,timeout_keep_alive=5,timeout_graceful_shutdown=25)
if __name__=='__main__': main()
