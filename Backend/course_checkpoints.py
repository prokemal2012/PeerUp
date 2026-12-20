"""Optional unit practice from the course's already verified question bank.

Scores are owner-scoped, bounded, durable and independent of lesson/certificate
credit. Reopening or retrying a checkpoint never fabricates a completed lesson.
"""
import hashlib,json,math

def schema(c):
 c.executescript('''CREATE TABLE IF NOT EXISTS course_checkpoint_results(
 course_id TEXT NOT NULL REFERENCES learning_courses(id) ON DELETE CASCADE,
 unit_id TEXT NOT NULL,kind TEXT NOT NULL,user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 score INTEGER NOT NULL,total INTEGER NOT NULL,completed TEXT NOT NULL,
 PRIMARY KEY(course_id,unit_id,kind));''')

def units(row,data):
 return data.get('units') or [{'id':row['id']+'-first','title':data['title'],'startIndex':0,'lessonCount':len(data['lessons'])}]

def states(c,row,data,passed):
 saved={(r['unit_id'],r['kind']):r for r in c.execute('SELECT * FROM course_checkpoint_results WHERE course_id=? AND user_id=?',(row['id'],row['user_id']))}
 result=[]
 for unit in units(row,data):
  lessons=data['lessons'][unit['startIndex']:unit['startIndex']+unit['lessonCount']]
  half=max(1,math.ceil(len(lessons)/2))
  for kind,title,required in [('review','Hatırlama molası',lessons[:half]),('mastery','Ustalık sınaması',lessons),('treasure','Bilgi sandığı',lessons),('finish','Bölüm finali',lessons)]:
   unlocked=bool(required) and all(l['id'] in passed for l in required)
   old=saved.get((unit['id'],kind));done=bool(old and old['total']>0 and old['score']==old['total']) if kind in ('review','mastery') else (kind=='finish' and unlocked)
   result.append({'id':unit['id']+':'+kind,'unitID':unit['id'],'kind':kind,'title':title,'locked':not unlocked,'completed':done,'score':old['score'] if old else 0,'total':old['total'] if old else 0})
 return result

def questions_for(row,data,unit,kind):
 lessons=data['lessons'][unit['startIndex']:unit['startIndex']+unit['lessonCount']]
 if kind=='review':lessons=lessons[:max(1,math.ceil(len(lessons)/2))]
 questions=[];seen=set()
 # Interleave concepts rather than simply replay a whole lesson in order.
 for offset in ([0,-1] if kind=='review' else [-1,1,0]):
  for lesson in lessons:
   bank=lesson.get('questions') or []
   if not bank:continue
   q=bank[offset % len(bank)];key=json.dumps([q['prompt'],q['options']],ensure_ascii=False)
   if key in seen:continue
   seen.add(key);q=dict(q);q['options']=list(q['options'])
   seed=hashlib.sha256((row['id']+unit['id']+kind+key).encode()).digest()
   shift=seed[0]%len(q['options']);q['options']=q['options'][shift:]+q['options'][:shift];q['correct']=(q['correct']-shift)%len(q['options'])
   questions.append(q)
 return questions[:6 if kind=='review' else 12]

def handle(c,row,course,method,parts,p):
 import learning
 if len(parts) not in (5,6) or parts[2]!='checkpoints':return None
 unit_id,kind=parts[3:5]
 data=json.loads(row['payload']);unit=next((u for u in units(row,data) if u['id']==unit_id),None)
 state=next((s for s in course['checkpoints'] if s['unitID']==unit_id and s['kind']==kind),None)
 if not unit or not state:learning.err(404,'Bu yol noktası bulunamadı.')
 if state['locked']:learning.err(409,'Bu özel seviyeyi açmak için önce ilgili dersleri tamamla.')
 if len(parts)==6 and (parts[5]!='submit' or method!='POST'):learning.err(404,'İşlem bulunamadı.')
 if len(parts)==5 and method!='GET':learning.err(404,'İşlem bulunamadı.')
 lessons=data['lessons'][unit['startIndex']:unit['startIndex']+unit['lessonCount']]
 if kind in ('treasure','finish'):
  if method!='GET':learning.err(422,'Bu yol noktası bir test değil.')
  points=[]
  for lesson in lessons:
   recap=(lesson.get('teaching') or {}).get('recap') or [lesson['goal']]
   for point in recap:
    if point and point not in points:points.append(point)
  return {'checkpoint':state,'unitTitle':unit['title'],'points':points[:18],'lessons':[{'id':l['id'],'title':l['title'],'goal':l['goal']} for l in lessons],'completedLessons':len(lessons),'minutes':sum(l['minutes'] for l in lessons),'course':course}
 questions=questions_for(row,data,unit,kind)
 if not questions:learning.err(409,'Derslerin kontrol soruları henüz hazır değil. Önce dersleri yeniden aç.')
 revision=hashlib.sha256(json.dumps(questions,ensure_ascii=False,sort_keys=True).encode()).hexdigest()
 if method=='GET':return {'checkpoint':state,'unitTitle':unit['title'],'revision':revision,'questions':[{'prompt':q['prompt'],'options':q['options']} for q in questions]}
 if p.get('revision')!=revision:learning.err(409,'Bu test güncellendi. Yol noktasını yeniden açıp tekrar dene.')
 answers=p.get('answers')
 if not isinstance(answers,list) or len(answers)!=len(questions) or any(type(a) is not int or not 0<=a<len(q['options']) for a,q in zip(answers,questions)):learning.err(422,'Her soru için bir yanıt seç.')
 score=sum(a==q['correct'] for a,q in zip(answers,questions))
 c.execute('''INSERT INTO course_checkpoint_results VALUES(?,?,?,?,?,?,?)
 ON CONFLICT(course_id,unit_id,kind) DO UPDATE SET score=excluded.score,total=excluded.total,completed=excluded.completed
 WHERE excluded.score*course_checkpoint_results.total>course_checkpoint_results.score*excluded.total''',
 (row['id'],unit_id,kind,row['user_id'],score,len(questions),learning.stamp()))
 return {'score':score,'total':len(questions),'passed':score==len(questions),'answers':answers,'questions':questions,'course':learning.course_data(c,row)}
