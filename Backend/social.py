"""Persistent profiles, social graph, earned badges, private DMs, media and call invitations."""
import base64, json, secrets, struct, re, hashlib
from collections import Counter,defaultdict
from runtime_support import media_cache
from urllib.parse import urlparse
from datetime import timedelta
A={}
def setup(api): A.update(api)
def schema(c):
    c.executescript('''
    CREATE TABLE IF NOT EXISTS social_profiles(user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,payload TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS follows(user_id TEXT REFERENCES users(id) ON DELETE CASCADE,peer_id TEXT REFERENCES users(id) ON DELETE CASCADE,created TEXT NOT NULL,PRIMARY KEY(user_id,peer_id));
    CREATE TABLE IF NOT EXISTS earned_badges(user_id TEXT REFERENCES users(id) ON DELETE CASCADE,badge TEXT NOT NULL,earned TEXT NOT NULL,PRIMARY KEY(user_id,badge));
    CREATE TABLE IF NOT EXISTS media(id TEXT PRIMARY KEY,owner TEXT REFERENCES users(id) ON DELETE CASCADE,kind TEXT NOT NULL,mime TEXT NOT NULL,bytes BLOB NOT NULL,created TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS conversations(id TEXT PRIMARY KEY,a TEXT REFERENCES users(id) ON DELETE CASCADE,b TEXT REFERENCES users(id) ON DELETE CASCADE,initiator TEXT NOT NULL,status TEXT NOT NULL,created TEXT NOT NULL,UNIQUE(a,b));
    CREATE TABLE IF NOT EXISTS direct_messages(id TEXT PRIMARY KEY,conversation_id TEXT REFERENCES conversations(id) ON DELETE CASCADE,sender TEXT REFERENCES users(id) ON DELETE CASCADE,kind TEXT NOT NULL,text TEXT NOT NULL,media_id TEXT REFERENCES media(id) ON DELETE SET NULL,created TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS calls(id TEXT PRIMARY KEY,conversation_id TEXT REFERENCES conversations(id) ON DELETE CASCADE,caller TEXT REFERENCES users(id) ON DELETE CASCADE,kind TEXT NOT NULL,status TEXT NOT NULL,secret TEXT NOT NULL,created TEXT NOT NULL,ended TEXT);
    CREATE INDEX IF NOT EXISTS dm_time ON direct_messages(conversation_id,created);
    CREATE TABLE IF NOT EXISTS dm_receipts(conversation_id TEXT REFERENCES conversations(id) ON DELETE CASCADE,sender TEXT REFERENCES users(id) ON DELETE CASCADE,client_id TEXT NOT NULL,message_id TEXT UNIQUE REFERENCES direct_messages(id) ON DELETE CASCADE,request_hash TEXT NOT NULL,PRIMARY KEY(conversation_id,sender,client_id));
    ''')
def err(status,message): raise A['APIError'](status,message)
def txt(v,n=500,required=False): return A['text'](v,n,required)
def stamp(): return A['stamp']()
def exists(c,user):
    r=c.execute('SELECT * FROM users WHERE id=?',(user,)).fetchone()
    if not r: err(404,'Profil bulunamadı.')
    return r
def blocked(c,a,b): return c.execute('SELECT 1 FROM blocks WHERE (user_id=? AND peer_id=?) OR (user_id=? AND peer_id=?)',(a,b,b,a)).fetchone() is not None
def social(c,user):
    r=c.execute('SELECT payload FROM social_profiles WHERE user_id=?',(user,)).fetchone()
    return social_value(r[0] if r else None)
def social_value(payload):
    default={'headline':'','bio':'','pronouns':'','avatarID':None,'coverID':None,'bannerID':'sky','blocks':[],'discoverable':True,'leaderboardOptIn':False,'openDMs':False,'featuredBadges':[]}
    if payload: default.update(json.loads(payload))
    return default
def completed_units(c,user):
    count=0
    for course in c.execute('SELECT id,payload FROM learning_courses WHERE user_id=?',(user,)):
        data=json.loads(course['payload']);lessons=data['lessons']
        passed={r[0] for r in c.execute('SELECT lesson_id FROM course_results WHERE course_id=? AND score=total',(course['id'],))}
        units=data.get('units') or [{'startIndex':0,'lessonCount':len(lessons)}]
        count+=sum(bool(lessons[u['startIndex']:u['startIndex']+u['lessonCount']]) and all(l['id'] in passed for l in lessons[u['startIndex']:u['startIndex']+u['lessonCount']]) for u in units)
    return count
def badge_progress(c,user):
    sessions=c.execute("SELECT * FROM bookings WHERE status='completed' AND (student_id=? OR tutor_id=?)",(user,user)).fetchall()
    plan=c.execute('SELECT payload FROM plans WHERE user_id=?',(user,)).fetchone()
    profile=social(c,user)
    approved=c.execute("SELECT 1 FROM applications WHERE user_id=? AND status='approved'",(user,)).fetchone()
    goal=c.execute('SELECT target FROM goals WHERE user_id=?',(user,)).fetchone();target=goal[0] if goal else 2
    # Fixed Istanbul week boundary; no dependence on the host timezone.
    local=A['now']().astimezone(A['timezone'](timedelta(hours=3)))
    week=(local-timedelta(days=local.weekday())).replace(hour=0,minute=0,second=0,microsecond=0)
    weekly=sum(1 for s in sessions if s['completed'] and A['dt'](s['completed'])>=week)
    return [('spark',sum(1 for s in json.loads(plan[0])['steps'] if s['done']) if plan else 0,1),('bridge',len(sessions),1),('constellation',len(sessions),5),('beacon',int(bool(approved)),1),('mentor',sum(1 for s in sessions if s['tutor_id']==user),1),('explorer',len(set(s['subject'] for s in sessions)),3),('rhythm',weekly,target),('hello',int(bool(profile['bio'] and profile['avatarID'])),1),('first-flight',c.execute('SELECT COUNT(*) FROM course_results WHERE user_id=? AND score=total',(user,)).fetchone()[0],1),('pathfinder',completed_units(c,user),1)]
def achievements(c,user):
    values=badge_progress(c,user)
    for key,value,target in values:
        if value>=target: c.execute('INSERT OR IGNORE INTO earned_badges VALUES(?,?,?)',(user,key,stamp()))
    earned={r['badge']:r['earned'] for r in c.execute('SELECT * FROM earned_badges WHERE user_id=?',(user,))}
    return [{'id':k,'progress':min(v,t),'target':t,'earnedAt':earned.get(k)} for k,v,t in values]
def profile_learning(c,user):
    # Only aggregate activity is public. Course goals, answers and private notes stay private.
    rows=[]
    for table in ('quiz_results','written_results','course_results'):
        rows.extend(dict(r,required=100 if table=='course_results' else 80) for r in c.execute(f'SELECT score,total,completed FROM {table} WHERE user_id=?',(user,)).fetchall())
    passed=[r for r in rows if r['total']>0 and r['score']*100>=r['total']*r['required']]
    zone=A['timezone'](timedelta(hours=3));today=A['now']().astimezone(zone).date()
    days=[A['dt'](r['completed']).astimezone(zone).date() for r in passed]
    week=[{'day':str(today-timedelta(days=6-i)),'count':days.count(today-timedelta(days=6-i))} for i in range(7)]
    complete=completed_units(c,user)
    return {'completedLessons':len(passed),'completedCourses':complete,'activeDays':len(set(days)),'weekly':week}
def public_profile(c,user,viewer):
    u=exists(c,user);p=json.loads(u['profile']);s=social(c,user)
    if viewer!=user and (not s['discoverable'] or blocked(c,user,viewer)): err(404,'Profil bulunamadı.')
    approved=A['application'](c,user);availability=approved if approved and approved['status']=='approved' else p
    subjects=availability.get('subjects') or list(dict.fromkeys(p['offers']+p['needs'])) or A['SUBJECTS']
    all_badges=achievements(c,user)
    badges=all_badges if viewer==user else [a for a in all_badges if a['earnedAt']]
    return {'id':user,'name':p['name'],'username':p.get('username',''),'grade':p['grade'],'needs':p['needs'],'offers':p['offers'],'role':u['role'],'profile':s,'achievements':badges,'joinedAt':u['created'],'learning':profile_learning(c,user),'followers':c.execute('SELECT COUNT(*) FROM follows WHERE peer_id=?',(user,)).fetchone()[0],'following':c.execute('SELECT COUNT(*) FROM follows WHERE user_id=?',(user,)).fetchone()[0],'isFollowing':bool(c.execute('SELECT 1 FROM follows WHERE user_id=? AND peer_id=?',(viewer,user)).fetchone()),'isSample':bool(c.execute('SELECT 1 FROM sample_users WHERE user_id=?',(user,)).fetchone()),'bookingSubjects':subjects,'days':availability['days'],'start':availability['start'],'end':availability['end'],'format':availability['format'],'completedSessions':c.execute("SELECT COUNT(*) FROM bookings WHERE status='completed' AND (student_id=? OR tutor_id=?)",(user,user)).fetchone()[0]}

def public_profiles(c,ids,viewer):
    """Batch the full existing profile contract, without one query per person.

    Privacy and following state are evaluated afresh for this viewer. We do not
    cache complete profile responses across users or after privacy changes.
    """
    ids=list(dict.fromkeys(ids))[:200]
    if not ids:return []
    hidden={r[0] for r in c.execute('SELECT peer_id FROM blocks WHERE user_id=? UNION SELECT user_id FROM blocks WHERE peer_id=?',(viewer,viewer))}
    marks=','.join('?' for _ in ids)
    users={r['id']:dict(r,social=social_value(r['social_payload'])) for r in c.execute(
        'SELECT u.*,s.payload AS social_payload FROM users u LEFT JOIN social_profiles s ON s.user_id=u.id WHERE u.id IN ('+marks+')',ids)}
    ids=[uid for uid in ids if uid in users and (uid==viewer or (uid not in hidden and users[uid]['social']['discoverable']))]
    if not ids:return []
    marks=','.join('?' for _ in ids)
    def selected(table,columns='*',key='user_id'):
        return c.execute('SELECT '+columns+' FROM '+table+' WHERE '+key+' IN ('+marks+')',ids)
    apps={r['user_id']:r for r in selected('applications')}
    plans={r['user_id']:json.loads(r['payload']) for r in selected('plans')}
    goals={r['user_id']:r['target'] for r in selected('goals')}
    samples={r['user_id'] for r in selected('sample_users')}
    earned=defaultdict(dict)
    for r in selected('earned_badges'):earned[r['user_id']][r['badge']]=r['earned']
    bookings=defaultdict(list)
    for r in c.execute("SELECT student_id,tutor_id,subject,completed FROM bookings WHERE status='completed' AND (student_id IN ("+marks+') OR tutor_id IN ('+marks+'))',ids+ids):
        for uid in {r['student_id'],r['tutor_id']}:
            if uid in users:bookings[uid].append(r)
    followers={r['peer_id']:r['n'] for r in c.execute('SELECT peer_id,COUNT(*) AS n FROM follows WHERE peer_id IN ('+marks+') GROUP BY peer_id',ids)}
    following={r['user_id']:r['n'] for r in c.execute('SELECT user_id,COUNT(*) AS n FROM follows WHERE user_id IN ('+marks+') GROUP BY user_id',ids)}
    followed={r[0] for r in c.execute('SELECT peer_id FROM follows WHERE user_id=?',(viewer,))}
    events=defaultdict(list);passed_lessons=Counter();passed_by_course=defaultdict(set)
    for table in ('quiz_results','written_results','course_results'):
        columns='user_id,score,total,completed'+(',course_id,lesson_id' if table=='course_results' else '')
        for r in selected(table,columns):
            if r['total']>0 and r['score']*100>=r['total']*(100 if table=='course_results' else 80):
                events[r['user_id']].append(A['dt'](r['completed']))
            if table=='course_results' and r['score']==r['total']:
                passed_lessons[r['user_id']]+=1;passed_by_course[r['course_id']].add(r['lesson_id'])
    units=Counter()
    for r in selected('learning_courses','id,user_id,payload'):
        data=json.loads(r['payload']);lessons=data['lessons']
        for unit in data.get('units') or [{'startIndex':0,'lessonCount':len(lessons)}]:
            segment=lessons[unit['startIndex']:unit['startIndex']+unit['lessonCount']]
            if segment and all(l['id'] in passed_by_course[r['id']] for l in segment):units[r['user_id']]+=1
    zone=A['timezone'](timedelta(hours=3));local=A['now']().astimezone(zone);today=local.date()
    week=(local-timedelta(days=local.weekday())).replace(hour=0,minute=0,second=0,microsecond=0)
    # These seven date keys are identical for every profile in this response.
    week_days=[today-timedelta(days=6-i) for i in range(7)]
    week_labels=[day.isoformat() for day in week_days]
    result=[]
    for uid in ids:
        u=users[uid];p=json.loads(u['profile']);s=u['social'];sessions=bookings[uid];a=apps.get(uid)
        available=json.loads(a['payload']) if a and a['status']=='approved' else p
        plan=plans.get(uid);target=goals.get(uid,2)
        values=[('spark',sum(bool(x['done']) for x in plan['steps']) if plan else 0,1),
                ('bridge',len(sessions),1),('constellation',len(sessions),5),
                ('beacon',int(bool(a and a['status']=='approved')),1),
                ('mentor',sum(b['tutor_id']==uid for b in sessions),1),
                ('explorer',len({b['subject'] for b in sessions}),3),
                ('rhythm',sum(bool(b['completed']) and A['dt'](b['completed'])>=week for b in sessions),target),
                ('hello',int(bool(s['bio'] and s['avatarID'])),1),
                ('first-flight',passed_lessons[uid],1),('pathfinder',units[uid],1)]
        for key,value,goal in values:
            if value>=goal and key not in earned[uid]:
                c.execute('INSERT OR IGNORE INTO earned_badges VALUES(?,?,?)',(uid,key,stamp()))
                earned[uid][key]=c.execute('SELECT earned FROM earned_badges WHERE user_id=? AND badge=?',(uid,key)).fetchone()[0]
        badges=[{'id':k,'progress':min(v,t),'target':t,'earnedAt':earned[uid].get(k)} for k,v,t in values if uid==viewer or k in earned[uid]]
        days=Counter(event.astimezone(zone).date() for event in events[uid])
        activity={'completedLessons':len(events[uid]),'completedCourses':units[uid],'activeDays':len(days),
                  'weekly':[{'day':label,'count':days[day]} for day,label in zip(week_days,week_labels)]}
        result.append({'id':uid,'name':p['name'],'username':p.get('username',''),'grade':p['grade'],
                       'needs':p['needs'],'offers':p['offers'],'role':u['role'],'profile':s,'achievements':badges,
                       'joinedAt':u['created'],'learning':activity,'followers':followers.get(uid,0),
                       'following':following.get(uid,0),'isFollowing':uid in followed,'isSample':uid in samples,
                       'bookingSubjects':available.get('subjects') or list(dict.fromkeys(p['offers']+p['needs'])) or A['SUBJECTS'],
                       'days':available['days'],'start':available['start'],'end':available['end'],'format':available['format'],
                       'completedSessions':len(sessions)})
    return result

def inbox(c,user):
    # An indexed top-message lookup per conversation stays inside one SQL query.
    rows=c.execute('''SELECT d.*,u.profile AS peer_profile,s.payload AS social_payload,
      m.id AS message_id,m.kind AS message_kind,m.text AS message_text,m.sender AS message_sender,
      m.media_id,m.created AS message_created,r.client_id,
      CASE WHEN EXISTS(SELECT 1 FROM direct_messages older WHERE older.conversation_id=d.id
        AND (older.created<m.created OR (older.created=m.created AND older.rowid<m.rowid))) THEN 1 ELSE 0 END AS has_earlier
      FROM conversations d JOIN users u ON u.id=CASE WHEN d.a=? THEN d.b ELSE d.a END
      LEFT JOIN social_profiles s ON s.user_id=u.id
      LEFT JOIN direct_messages m ON m.id=(SELECT id FROM direct_messages latest WHERE latest.conversation_id=d.id ORDER BY created DESC,rowid DESC LIMIT 1)
      LEFT JOIN dm_receipts r ON r.message_id=m.id
      WHERE (d.a=? OR d.b=?) AND NOT EXISTS(SELECT 1 FROM blocks b WHERE
        (b.user_id=d.a AND b.peer_id=d.b) OR (b.user_id=d.b AND b.peer_id=d.a))
      ORDER BY COALESCE(m.created,d.created) DESC,d.rowid DESC''',(user,user,user)).fetchall()
    calls=defaultdict(list)
    # Join the owner filter rather than loading unrelated users' calls.
    for r in c.execute("SELECT c.* FROM calls c JOIN conversations d ON d.id=c.conversation_id WHERE (d.a=? OR d.b=?) AND c.status IN ('ringing','accepted') ORDER BY c.created DESC,c.rowid DESC",(user,user)):
        if len(calls[r['conversation_id']])<20:
            calls[r['conversation_id']].append({'id':r['id'],'conversationID':r['conversation_id'],'kind':r['kind'],'status':r['status'],'isCaller':r['caller']==user,'createdAt':r['created'],'secret':r['secret'] if r['status']=='accepted' else None})
    out=[]
    for r in rows:
        messages=[]
        if r['message_id']:messages=[{'id':r['message_id'],'kind':r['message_kind'],'text':r['message_text'],'mediaID':r['media_id'],'date':r['message_created'],'isMine':r['message_sender']==user,'clientID':r['client_id']}]
        out.append({'id':r['id'],'peerID':r['b'] if r['a']==user else r['a'],'peerName':json.loads(r['peer_profile'])['name'],
                    'avatarID':social_value(r['social_payload'])['avatarID'],'status':r['status'],'isInitiator':r['initiator']==user,
                    'messages':messages,'calls':calls[r['id']],'isSummary':True,'hasEarlier':bool(r['has_earlier'])})
    return out
def owned_media(c,user,mid,kind=None):
    r=c.execute('SELECT * FROM media WHERE id=? AND owner=?',(mid,user)).fetchone()
    if not r or (kind and r['kind']!=kind): err(422,'Kendi yüklediğin uygun bir dosyayı seç.')
    return r
def valid_url(value):
    v=txt(value,1000,True);u=urlparse(v)
    if u.scheme!='https' or not u.hostname or u.username or u.password: err(422,'https ile başlayan bir bağlantı kullan.')
    return v
def edit(c,user,p):
    s=social(c,user)
    banner=p.get('bannerID',s.get('bannerID','sky'))
    if banner is not None and banner not in ('sky', 'coast', 'dawn', 'ink', 'christmas', 'halloween', 'summer', 'winter', 'spring', 'math', 'science', 'english', 'music', 'space', 'pip-sky', 'pip-autumn', 'pip-night', 'pip-spring', 'pip-garden', 'pip-coast', 'pip-istanbul', 'pip-winter', 'pip-lanterns', 'pip-forest', 'pip-study', 'pip-holiday', 'pip-paris', 'pip-mountain', 'pip-space', 'pip-victory', 'pip-rest', 'pip-lake', 'pip-dream', 'pip-graduation'): err(422,'Geçerli bir kapak tasarımı seç.')
    s['bannerID']=banner
    for k,n in [('headline',100),('bio',2000),('pronouns',40)]: s[k]=txt(p.get(k,''),n)
    for k in ['discoverable','leaderboardOptIn','openDMs']:
        if type(p.get(k)) is not bool: err(422,'Gizlilik tercihlerini seç.')
        s[k]=p[k]
    for k in ['avatarID','coverID']:
        mid=p.get(k)
        if mid: owned_media(c,user,mid,'image')
        s[k]=mid or None
    blocks=p.get('blocks',[])
    if not isinstance(blocks,list) or len(blocks)>12: err(422,'En fazla 12 profil bloğu ekleyebilirsin.')
    s['blocks']=[]
    for b in blocks:
        if not isinstance(b,dict) or b.get('kind') not in ('text','link','image','embed'): err(422,'Geçerli bir içerik bloğu seç.')
        item={'id':txt(b.get('id'),80,True),'kind':b['kind'],'title':txt(b.get('title',''),100),'content':txt(b.get('content',''),3000)}
        if item['kind'] in ('link','embed'): item['content']=valid_url(item['content'])
        if item['kind']=='image': owned_media(c,user,item['content'],'image')
        if any(x['id']==item['id'] for x in s['blocks']): err(422,'Blok kimlikleri benzersiz olmalı.')
        s['blocks'].append(item)
    earned={a['id'] for a in achievements(c,user) if a['earnedAt']}
    featured=p.get('featuredBadges',[])
    if not isinstance(featured,list) or len(featured)>4 or any(x not in earned for x in featured): err(422,'En fazla dört kazanılmış rozeti öne çıkar.')
    s['featuredBadges']=list(dict.fromkeys(featured))
    c.execute('INSERT OR REPLACE INTO social_profiles VALUES(?,?)',(user,json.dumps(s)))
    return public_profile(c,user,user)
def jpeg_size(b):
    if not b.startswith(b'\xff\xd8'): err(422,'JPEG fotoğraf yükle.')
    i=2
    while i<len(b)-9:
        if b[i]!=255: i+=1;continue
        marker=b[i+1];i+=2
        if marker in (0xd8,0xd9,0x00,0xff): continue
        length=int.from_bytes(b[i:i+2],'big')
        if length<2: break
        if marker in (0xc0,0xc1,0xc2):
            h=int.from_bytes(b[i+3:i+5],'big');w=int.from_bytes(b[i+5:i+7],'big')
            if not (1<=h<=2048 and 1<=w<=2048): err(422,'Fotoğraf en fazla 2048 piksel olabilir.')
            return
        i+=length
    err(422,'Fotoğraf dosyası okunamadı.')
def conversation(c,user,cid):
    r=c.execute('SELECT * FROM conversations WHERE id=? AND (a=? OR b=?)',(cid,user,user)).fetchone()
    if not r: err(404,'Sohbet bulunamadı.')
    other=r['b'] if user==r['a'] else r['a']
    if blocked(c,user,other): err(403,'Bu kişiyle iletişim kapalı.')
    return r,other
def dm_data(c,user,row,summary=False,before=None):
    other=row['b'] if user==row['a'] else row['a'];u=exists(c,other);s=social(c,other)
    limit=1 if summary else 200
    parameters=[row['id']];where='m.conversation_id=?'
    if before:
        anchor=c.execute('SELECT rowid,created FROM direct_messages WHERE id=? AND conversation_id=?',(before,row['id'])).fetchone()
        if not anchor:err(404,'Mesaj bulunamadı.')
        where+=' AND (m.created<? OR (m.created=? AND m.rowid<?))';parameters.extend([anchor['created'],anchor['created'],anchor['rowid']])
    rows=c.execute('SELECT m.*,r.client_id FROM direct_messages m LEFT JOIN dm_receipts r ON r.message_id=m.id WHERE '+where+' ORDER BY m.created DESC,m.rowid DESC LIMIT ?',parameters+[limit+1]).fetchall()
    messages=[{'id':m['id'],'kind':m['kind'],'text':m['text'],'mediaID':m['media_id'],'date':m['created'],'isMine':m['sender']==user,'clientID':m['client_id']} for m in rows[:limit]][::-1]
    call_filter=" AND status IN ('ringing','accepted')" if summary else ''
    calls=[{'id':r['id'],'conversationID':r['conversation_id'],'kind':r['kind'],'status':r['status'],'isCaller':r['caller']==user,'createdAt':r['created'],'secret':r['secret'] if r['status']=='accepted' else None} for r in c.execute('SELECT * FROM calls WHERE conversation_id=?'+call_filter+' ORDER BY created DESC,rowid DESC LIMIT 20',(row['id'],))]
    return {'id':row['id'],'peerID':other,'peerName':json.loads(u['profile'])['name'],'avatarID':s['avatarID'],'status':row['status'],'isInitiator':row['initiator']==user,'messages':messages,'calls':calls,'isSummary':summary,'hasEarlier':len(rows)>limit}
def handle(c,user,method,path,p,api):
    if path.startswith(('/conversations','/calls')):
        c.execute("UPDATE calls SET status='ended',ended=? WHERE (status='ringing' AND created<?) OR (status='accepted' AND created<?)",(stamp(),A['stamp'](A['now']()-timedelta(minutes=2)),A['stamp'](A['now']()-timedelta(hours=2))))
    parts=path.strip('/').split('/')
    if path=='/me/social' and method in ('GET','PATCH'):
        return public_profile(c,user,user) if method=='GET' else edit(c,user,p)
    if path=='/me/achievements' and method=='GET': return achievements(c,user)
    if parts[0]=='profiles' and len(parts)==2 and method=='GET': return public_profile(c,parts[1],user)
    if path=='/people' and method=='GET':
        return public_profiles(c,[r['id'] for r in c.execute('SELECT id FROM users WHERE id!=? ORDER BY created DESC LIMIT 200',(user,))],user)
    if len(parts)==2 and parts[0]=='follow' and method in ('POST','DELETE'):
        peer=parts[1];public_profile(c,peer,user)
        if peer==user: err(422,'Kendini takip edemezsin.')
        if method=='POST': c.execute('INSERT OR IGNORE INTO follows VALUES(?,?,?)',(user,peer,stamp()))
        else:c.execute('DELETE FROM follows WHERE user_id=? AND peer_id=?',(user,peer))
        return public_profile(c,peer,user)
    if len(parts)==3 and parts[0]=='profiles' and parts[2] in ('followers','following') and method=='GET':
        public_profile(c,parts[1],user);key='peer_id' if parts[2]=='followers' else 'user_id';value='user_id' if parts[2]=='followers' else 'peer_id'
        return public_profiles(c,[r[0] for r in c.execute(f'SELECT {value} FROM follows WHERE {key}=? LIMIT 200',(parts[1],))],user)
    if path=='/leaderboard' and method=='GET':
        local=A['now']().astimezone(A['timezone'](timedelta(hours=3)));week=(local-timedelta(days=local.weekday())).replace(hour=0,minute=0,second=0,microsecond=0)
        rows=[]
        counts={r['id']:r['n'] for r in c.execute("SELECT id,COUNT(*) AS n FROM (SELECT student_id AS id FROM bookings WHERE status='completed' AND completed>=? UNION ALL SELECT tutor_id AS id FROM bookings WHERE status='completed' AND completed>=?) b GROUP BY id",(A['stamp'](week),A['stamp'](week)))}
        for u in c.execute('SELECT u.id,u.profile,s.payload FROM users u LEFT JOIN social_profiles s ON s.user_id=u.id WHERE NOT EXISTS(SELECT 1 FROM blocks b WHERE (b.user_id=? AND b.peer_id=u.id) OR (b.peer_id=? AND b.user_id=u.id))',(user,user)):
            s=social_value(u['payload'])
            if not (s['leaderboardOptIn'] and s['discoverable']):continue
            count=counts.get(u['id'],0)
            rows.append({'id':u['id'],'name':json.loads(u['profile'])['name'],'avatarID':s['avatarID'],'points':min(count,10)*100,'completedSessions':count})
        return sorted(rows,key=lambda x:(-x['points'],x['name'].casefold(),x['id']))[:100]
    if path=='/media' and method=='POST':
        kind=p.get('kind');mime=p.get('mime')
        try:b=base64.b64decode(p.get('data',''),validate=True)
        except Exception:err(422,'Dosya okunamadı.')
        if not b or len(b)>1000000:err(422,'Dosya en fazla 1 MB olabilir.')
        if kind=='image' and mime=='image/jpeg':jpeg_size(b)
        elif kind=='voice' and mime=='audio/mp4':
            if len(b)<16 or b[4:8]!=b'ftyp':err(422,'M4A ses dosyası yükle.')
        else:err(422,'JPEG fotoğraf veya M4A ses kaydı seç.')
        if c.execute('SELECT COUNT(*) FROM media WHERE owner=?',(user,)).fetchone()[0]>=100:err(422,'Hesabın için dosya sınırına ulaştın.')
        mid=A['ident']();c.execute('INSERT INTO media VALUES(?,?,?,?,?,?)',(mid,user,kind,mime,b,stamp()));return {'id':mid}
    if len(parts)==2 and parts[0]=='media' and method=='GET':
        row=c.execute('SELECT id,owner,mime FROM media WHERE id=?',(parts[1],)).fetchone()
        if not row:err(404,'Dosya bulunamadı.')
        permitted=row['owner']==user
        if not permitted and not blocked(c,user,row['owner']):
            s=social(c,row['owner']);permitted=s['discoverable'] and (row['id'] in (s['avatarID'],s['coverID']) or any(b['kind']=='image' and b['content']==row['id'] for b in s['blocks']))
            if not permitted:permitted=bool(c.execute('SELECT 1 FROM direct_messages m JOIN conversations d ON d.id=m.conversation_id WHERE m.media_id=? AND (d.a=? OR d.b=?)',(row['id'],user,user)).fetchone())
        if not permitted:err(404,'Dosya bulunamadı.')
        # Authorize from current records before touching a cached private asset.
        cache_key=(A['DB'],row['id'])
        encoded=media_cache.get(cache_key)
        if encoded is None:
            data=c.execute('SELECT bytes FROM media WHERE id=?',(row['id'],)).fetchone()
            if not data:err(404,'Dosya bulunamadı.')
            encoded=base64.b64encode(data[0]).decode();media_cache.put(cache_key,encoded,weight=len(encoded))
        return {'id':row['id'],'mime':row['mime'],'data':encoded}
    if path=='/conversations' and method=='GET':
        return inbox(c,user)
    if path=='/conversations' and method=='POST':
        peer=txt(p.get('peerID'),100,True);public_profile(c,peer,user)
        sample=bool(c.execute('SELECT 1 FROM sample_users WHERE user_id=?',(peer,)).fetchone())
        if peer==user:err(422,'Başka bir kişi seç.')
        a,b=sorted([user,peer]);row=c.execute('SELECT * FROM conversations WHERE a=? AND b=?',(a,b)).fetchone()
        if not row:
            count=c.execute('SELECT COUNT(*) FROM conversations WHERE initiator=? AND created>?',(user,A['stamp'](A['now']()-timedelta(days=1)))).fetchone()[0]
            if count>=20:err(429,'Bugün yeterince yeni sohbet açtın. Yarın tekrar dene.')
            mutual=bool(c.execute('SELECT 1 FROM follows WHERE user_id=? AND peer_id=?',(user,peer)).fetchone() and c.execute('SELECT 1 FROM follows WHERE user_id=? AND peer_id=?',(peer,user)).fetchone())
            cid=A['ident']();state='accepted' if sample or mutual or social(c,peer)['openDMs'] else 'pending'
            c.execute('INSERT OR IGNORE INTO conversations VALUES(?,?,?,?,?,?)',(cid,a,b,user,state,stamp()));row=c.execute('SELECT * FROM conversations WHERE a=? AND b=?',(a,b)).fetchone()
            if sample:c.execute('INSERT INTO direct_messages VALUES(?,?,?,?,?,?,?)',(A['ident'](),cid,peer,'text','Merhaba! Bu bir örnek sohbet. Mesajlarını gönderebilir ve rezervasyon akışını deneyebilirsin; burada gerçek bir kişi yanıt vermiyor.',None,stamp()))
        return dm_data(c,user,row)
    if len(parts)>=2 and parts[0]=='conversations':
        row,peer=conversation(c,user,parts[1])
        if method=='GET' and len(parts)==2:return dm_data(c,user,row)
        if method=='GET' and len(parts)==4 and parts[2]=='before':return dm_data(c,user,row,before=parts[3])
        if method=='POST' and len(parts)==3:
            c.execute('BEGIN IMMEDIATE');row,peer=conversation(c,user,parts[1])
            action=parts[2]
            if action in ('accept','decline'):
                if row['initiator']==user or row['status']!='pending':err(409,'Bu isteğe yanıt verilemiyor.')
                c.execute('UPDATE conversations SET status=? WHERE id=?',('accepted' if action=='accept' else 'declined',row['id']))
            elif action=='messages':
                if row['status']=='declined':err(403,'Sohbet isteği reddedildi.')
                kind=p.get('kind','text');content=txt(p.get('text',''),2000,kind=='text');mid=p.get('mediaID')
                if kind not in ('text','image','voice'):err(422,'Geçerli bir mesaj seç.')
                if kind=='text':mid=None
                client=p.get('clientID')
                digest=hashlib.sha256(json.dumps({'kind':kind,'text':content,'mediaID':mid},sort_keys=True).encode()).hexdigest()
                if client is not None:
                    if not isinstance(client,str) or not re.fullmatch(r'[A-Za-z0-9_-]{8,80}',client):err(422,'Geçerli bir mesaj kimliği gerekiyor.')
                    prior=c.execute('SELECT * FROM dm_receipts WHERE conversation_id=? AND sender=? AND client_id=?',(row['id'],user,client)).fetchone()
                    if prior:
                        if prior['request_hash']!=digest:err(409,'Bu mesaj kimliği farklı bir içerikte kullanılmış.')
                        return dm_data(c,user,row)
                if row['status']=='pending' and (row['initiator']!=user or c.execute('SELECT 1 FROM direct_messages WHERE conversation_id=?',(row['id'],)).fetchone()):err(403,'Sohbet kabul edilene kadar yeni mesaj gönderemezsin.')
                if kind!='text':
                    if row['status']!='accepted':err(403,'Önce sohbet isteğinin kabul edilmesini bekle.')
                    owned_media(c,user,mid,'image' if kind=='image' else 'voice')
                message_id=A['ident']()
                c.execute('INSERT INTO direct_messages VALUES(?,?,?,?,?,?,?)',(message_id,row['id'],user,kind,content,mid,stamp()))
                if client is not None:c.execute('INSERT INTO dm_receipts VALUES(?,?,?,?,?)',(row['id'],user,client,message_id,digest))
            elif action=='call':
                if row['status']!='accepted':err(403,'Aramak için sohbet kabul edilmeli.')
                kind=p.get('kind')
                if kind not in ('voice','video'):err(422,'Arama türünü seç.')
                if c.execute("SELECT 1 FROM calls WHERE conversation_id=? AND status IN ('ringing','accepted')",(row['id'],)).fetchone():err(409,'Bu sohbette bir arama zaten var.')
                c.execute('INSERT INTO calls VALUES(?,?,?,?,?,?,?,NULL)',(A['ident'](),row['id'],user,kind,'ringing',secrets.token_urlsafe(32),stamp()))
            else:err(404,'İşlem bulunamadı.')
            return dm_data(c,user,c.execute('SELECT * FROM conversations WHERE id=?',(row['id'],)).fetchone())
    if len(parts)==3 and parts[0]=='calls' and method=='POST':
        call=c.execute('SELECT * FROM calls WHERE id=?',(parts[1],)).fetchone()
        if not call:err(404,'Arama bulunamadı.')
        row,peer=conversation(c,user,call['conversation_id']);action=parts[2]
        if action=='accept':
            if call['caller']==user or call['status']!='ringing':err(409,'Bu arama kabul edilemiyor.')
            c.execute("UPDATE calls SET status='accepted' WHERE id=?",(call['id'],))
        elif action=='end':c.execute("UPDATE calls SET status='ended',ended=? WHERE id=?",(stamp(),call['id']))
        else:err(404,'İşlem bulunamadı.')
        return dm_data(c,user,row)
    return None
