"""Add clearly marked interactive example people; no usable login credentials."""
import argparse,json,secrets
from pathlib import Path
import server

def seed(path):
 server.init_db(path)
 with server.conn() as c:
  for i,(name,subject,headline) in enumerate([('Ada · Örnek','Matematik','Zor soruları küçük adımlara bölelim'),('Deniz · Örnek','Fizik','Formülleri günlük hayatta keşfedelim'),('Ece · Örnek','İngilizce','Konuşarak birlikte pratik yapalım')]):
   uid='sample-'+str(i+1)
   if c.execute('SELECT 1 FROM users WHERE id=?',(uid,)).fetchone():
    row=c.execute('SELECT payload FROM applications WHERE user_id=?',(uid,)).fetchone()
    if row:
     app=json.loads(row[0]);app['bio']='Sohbet ve rezervasyon akışını deneyebileceğin örnek profil. Gerçek bir kişi yanıt vermez; test rezervasyonu otomatik onaylanır.';c.execute('UPDATE applications SET payload=? WHERE user_id=?',(json.dumps(app),uid))
    continue
   profile={'name':name,'grade':11,'needs':['Tarih'],'offers':[subject],'topic':headline,'days':server.DAYS,'start':'15:00','end':'19:00','format':'Çevrim içi'}
   profile=server.valid_profile(profile)
   c.execute('INSERT INTO users VALUES(?,?,?,?,?,?,?)',(uid,uid+'@example.invalid',server.password_hash(secrets.token_urlsafe(48)),'tutor',json.dumps(profile),server.stamp(),'sample-only'))
   c.execute('INSERT INTO sample_users VALUES(?)',(uid,))
   app={'subjects':[subject],'headline':headline,'bio':'Bu profil, PeerUp arayüzünü keşfetmen için oluşturulmuş bir örnektir. Sohbet ve test rezervasyonu kullanılabilir; gerçek bir kişi yanıt vermez.','experience':'Örnek akran öğrenme profili','days':server.DAYS,'start':'15:00','end':'19:00','format':'Çevrim içi'}
   c.execute('INSERT INTO applications VALUES(?,?,?,?,?,?,?)',(server.ident(),uid,json.dumps(app),'approved','Sample account',server.stamp(),server.stamp()))
 print('Three interactive sample people are available. Test bookings auto-confirm; chats are labeled as samples. No login credentials or certificates were created.')
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--db',default=str(Path(__file__).parent/'data/peerup.sqlite'));seed(p.parse_args().db)
