"""Provider-backed verification. Clerk owns email codes; Firebase proves phone possession."""
import hashlib,hmac,json,os,re,time,urllib.request,urllib.error,threading
A={};_firebase=None;_lock=threading.Lock()
def setup(api):A.update(api)
def err(code,message):raise A['APIError'](code,message)
def schema(c):
 c.executescript('''CREATE TABLE IF NOT EXISTS verified_phones(user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,firebase_uid TEXT UNIQUE NOT NULL,phone TEXT UNIQUE NOT NULL,verified_at TEXT NOT NULL);
 CREATE TABLE IF NOT EXISTS email_deliveries(event_id TEXT PRIMARY KEY,payload_hash TEXT NOT NULL,state TEXT NOT NULL,provider_id TEXT,updated REAL NOT NULL);
 CREATE TABLE IF NOT EXISTS firebase_deletions(firebase_uid TEXT PRIMARY KEY,created REAL NOT NULL);
 CREATE TABLE IF NOT EXISTS verification_attempts(user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,created REAL NOT NULL);
 CREATE INDEX IF NOT EXISTS verification_attempt_time ON verification_attempts(user_id,created);''')

def phone_enabled():return os.environ.get('FIREBASE_PHONE_ENABLED')=='1' and bool(os.environ.get('FIREBASE_PROJECT_ID'))
def verify_firebase_token(token):
 global _firebase
 if not phone_enabled():err(503,'Telefon doğrulama henüz yapılandırılmadı.')
 try:from firebase_admin import auth,initialize_app
 except ImportError:err(503,'Telefon doğrulama paketi kurulu değil. requirements-verification.txt dosyasını yükle.')
 from google.auth.exceptions import DefaultCredentialsError
 with _lock:
  if _firebase is None:_firebase=initialize_app(options={'projectId':os.environ['FIREBASE_PROJECT_ID']},name='peerup-verification')
 try:claims=auth.verify_id_token(token,app=_firebase,check_revoked=True,clock_skew_seconds=5)
 except (auth.CertificateFetchError,DefaultCredentialsError):err(503,'Telefon doğrulama hizmetine ulaşılamadı. Daha sonra tekrar dene.')
 except Exception:err(401,'SMS doğrulaması geçersiz veya süresi dolmuş. Yeni bir kod iste.')
 # Admin SDK checks signature, issuer, audience, expiry and revocation. A new
 # phone sign-in is mandatory; a previously cached/custom token is insufficient.
 if not isinstance(claims.get('firebase'),dict) or claims['firebase'].get('sign_in_provider')!='phone' or not isinstance(claims.get('auth_time'),(int,float)) or not -5<=time.time()-claims['auth_time']<=600:
  err(401,'Telefon numaranı yeni bir SMS koduyla doğrula.')
 phone=claims.get('phone_number','');uid=claims.get('uid') or claims.get('sub')
 if not isinstance(uid,str) or not uid or not re.fullmatch(r'\+[1-9][0-9]{7,14}',phone):err(401,'Telefon doğrulaması tamamlanamadı.')
 return uid,phone

def status(c,user):
 row=c.execute('SELECT phone,verified_at FROM verified_phones WHERE user_id=?',(user,)).fetchone()
 return {'phoneAvailable':phone_enabled(),'phoneVerified':bool(row),'phoneMasked':('•••• '+row['phone'][-4:]) if row else None,'phoneVerifiedAt':row['verified_at'] if row else None}

def handle(c,user,method,path,p):
 if path=='/me/verification' and method=='GET':return status(c,user)
 if path=='/me/verification/phone' and method=='POST':
  if not phone_enabled():err(503,'Telefon doğrulama kullanılmıyor. E-posta adresini Clerk ile doğrulayabilirsin.')
  if p.get('consent') is not True:err(422,'SMS doğrulama ve Google ile numara paylaşımı açıklamasını kabul et.')
  token=A['text'](p.get('idToken'),16000)
  c.execute('BEGIN IMMEDIATE');cutoff=time.time()-3600
  c.execute('DELETE FROM verification_attempts WHERE created<?',(cutoff,))
  if c.execute('SELECT COUNT(*) FROM verification_attempts WHERE user_id=? AND created>?',(user,cutoff)).fetchone()[0]>=10:err(429,'Çok fazla doğrulama denemesi. Bir saat sonra tekrar dene.')
  c.execute('INSERT INTO verification_attempts VALUES(?,?)',(user,time.time()));c.commit()
  uid,phone=verify_firebase_token(token)
  c.execute('BEGIN IMMEDIATE')
  other=c.execute('SELECT user_id FROM verified_phones WHERE firebase_uid=? OR phone=?',(uid,phone)).fetchone()
  if other and other[0]!=user:err(409,'Bu numara başka bir hesaba bağlı. Destek ile iletişime geç.')
  previous=c.execute('SELECT firebase_uid FROM verified_phones WHERE user_id=?',(user,)).fetchone()
  if previous and previous[0]!=uid:c.execute('INSERT INTO firebase_deletions VALUES(?,?) ON CONFLICT(firebase_uid) DO NOTHING',(previous[0],time.time()))
  c.execute('INSERT INTO verified_phones VALUES(?,?,?,?) ON CONFLICT(user_id) DO UPDATE SET firebase_uid=excluded.firebase_uid,phone=excluded.phone,verified_at=excluded.verified_at',(user,uid,phone,A['stamp']()))
  return status(c,user)
 return None

def send_email(event_id,data):
 key=os.environ.get('RESEND_API_KEY','');sender=os.environ.get('RESEND_FROM_EMAIL','')
 if not key or not sender:err(503,'E-posta sağlayıcısı henüz yapılandırılmadı.')
 recipient=data.get('to_email_address');subject=data.get('subject');html=data.get('body')
 if not isinstance(recipient,str) or len(recipient)>254 or not re.fullmatch(r'[^\s@]+@[^\s@]+\.[^\s@]+',recipient):err(422,'Doğrulama e-postasının alıcısı geçersiz.')
 if not isinstance(subject,str) or not 1<=len(subject)<=300 or not isinstance(html,str) or not 1<=len(html)<=150000:err(422,'Doğrulama e-postası tamamlanamadı.')
 payload=json.dumps({'from':sender,'to':[recipient],'subject':subject,'html':html}).encode()
 request=urllib.request.Request('https://api.resend.com/emails',data=payload,headers={'Authorization':'Bearer '+key,'Content-Type':'application/json','Idempotency-Key':'clerk-email/'+event_id},method='POST')
 try:
  with urllib.request.urlopen(request,timeout=12) as reply:result=json.load(reply)
 except (urllib.error.URLError,TimeoutError):err(503,'E-posta gönderilemedi. Sağlayıcı yeniden deneyecek.')
 if not isinstance(result,dict) or not isinstance(result.get('id'),str):err(503,'E-posta sağlayıcısı geçerli bir alındı döndürmedi.')
 return result['id']

def webhook(raw,headers):
 secret=os.environ.get('CLERK_WEBHOOK_SECRET','')
 if not secret:err(503,'E-posta webhook imzası yapılandırılmadı.')
 try:from svix.webhooks import Webhook
 except ImportError:err(503,'E-posta webhook paketi kurulu değil. requirements-verification.txt dosyasını yükle.')
 try:event=Webhook(secret).verify(raw,dict((k.lower(),v) for k,v in headers.items()))
 except Exception:err(401,'Webhook imzası doğrulanamadı.')
 event_id=headers.get('svix-id') or headers.get('Svix-Id')
 if not isinstance(event_id,str) or not re.fullmatch(r'[A-Za-z0-9_-]{1,160}',event_id):err(400,'Webhook kimliği geçersiz.')
 instance=os.environ.get('CLERK_INSTANCE_ID')
 if instance and event.get('instance_id')!=instance:err(401,'Webhook ortamı eşleşmedi.')
 if event.get('type')!='email.created':return {'ok':True,'ignored':True}
 data=event.get('data')
 if not isinstance(data,dict):err(422,'E-posta olayı geçersiz.')
 if data.get('delivered_by_clerk') is not False:return {'ok':True,'ignored':True}
 timestamp=event.get('timestamp')
 if not isinstance(timestamp,(int,float)) or not -60<=time.time()-timestamp/1000<=600:return {'ok':True,'expired':True}
 digest=hashlib.sha256(raw).hexdigest()
 with A['conn']() as c:
  c.execute('BEGIN IMMEDIATE')
  previous=c.execute('SELECT payload_hash,state FROM email_deliveries WHERE event_id=?',(event_id,)).fetchone()
  if previous and not hmac.compare_digest(previous['payload_hash'],digest):err(409,'Webhook içeriği değişmiş.')
  if previous and previous['state']=='sent':return {'ok':True,'duplicate':True}
  c.execute("INSERT INTO email_deliveries VALUES(?,?,'pending',NULL,?) ON CONFLICT(event_id) DO NOTHING",(event_id,digest,time.time()));c.commit()
  provider_id=send_email(event_id,data)
  c.execute("UPDATE email_deliveries SET state='sent',provider_id=?,updated=? WHERE event_id=?",(provider_id,time.time(),event_id))
  c.execute("DELETE FROM email_deliveries WHERE updated<?",(time.time()-30*86400,))
 return {'ok':True}


def schedule_deletion(c,user):
 row=c.execute('SELECT firebase_uid FROM verified_phones WHERE user_id=?',(user,)).fetchone()
 if row:c.execute('INSERT INTO firebase_deletions VALUES(?,?) ON CONFLICT(firebase_uid) DO NOTHING',(row[0],time.time()))

def deletion_worker():
 """Durable deletion outbox. Retried after provider failure; contains no phone."""
 if not phone_enabled():return
 def run():
  global _firebase
  while True:
   if phone_enabled():
    try:
     from firebase_admin import auth,initialize_app
     with _lock:
      if _firebase is None:_firebase=initialize_app(options={'projectId':os.environ['FIREBASE_PROJECT_ID']},name='peerup-verification')
     with A['conn']() as c:
      rows=c.execute('SELECT firebase_uid FROM firebase_deletions LIMIT 20').fetchall()
      for row in rows:
       # Never remove an identity linked again while an old outbox entry waits.
       if c.execute('SELECT 1 FROM verified_phones WHERE firebase_uid=?',(row[0],)).fetchone():continue
       try:auth.delete_user(row[0],app=_firebase)
       except auth.UserNotFoundError:pass
       except Exception:continue
       c.execute('DELETE FROM firebase_deletions WHERE firebase_uid=?',(row[0],))
    except Exception:pass
   time.sleep(30)
 threading.Thread(target=run,daemon=True,name='firebase-deletions').start()
