"""Private-to-participants tutoring recaps with revisioned drafts and homework.

Drafts are visible only to the booked tutor. Students retain the last published
version while a tutor edits. Private reflections are never copied or shared.
"""
import json
import uuid


def schema(c):
    c.executescript('''
    CREATE TABLE IF NOT EXISTS lesson_recaps(
      booking_id TEXT PRIMARY KEY REFERENCES bookings(id) ON DELETE CASCADE,
      draft TEXT NOT NULL DEFAULT '{}',content TEXT NOT NULL DEFAULT '{}',
      revision INTEGER NOT NULL DEFAULT 0,published_revision INTEGER NOT NULL DEFAULT 0,
      updated TEXT NOT NULL,published TEXT,learner_note TEXT NOT NULL DEFAULT '',note_updated TEXT);
    CREATE TABLE IF NOT EXISTS recap_task_checks(
      booking_id TEXT NOT NULL REFERENCES lesson_recaps(booking_id) ON DELETE CASCADE,
      task_id TEXT NOT NULL,user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      done INTEGER NOT NULL DEFAULT 0,updated TEXT NOT NULL,
      PRIMARY KEY(booking_id,task_id,user_id));
    ''')


def handle(c, user, method, path, payload, api):
    parts = path.strip('/').split('/')
    if len(parts) < 3 or parts[0] != 'bookings' or parts[2] != 'recap': return None
    error, text = api['APIError'], api['text']
    booking = api['member_booking'](c, user, parts[1])
    tutor = user == booking['tutor_id']
    if booking['status'] != 'completed': raise error(409, 'Ders özeti tamamlanmış bir oturum için hazırlanır.')

    def read():
        row = c.execute('SELECT * FROM lesson_recaps WHERE booking_id=?', (booking['id'],)).fetchone()
        published = bool(row and row['published_revision'])
        content = json.loads(row['content']) if published else None
        checks = {r['task_id']: bool(r['done']) for r in c.execute(
            'SELECT task_id,done FROM recap_task_checks WHERE booking_id=? AND user_id=?',
            (booking['id'], booking['student_id']))} if row else {}
        if content:
            for task in content.get('tasks', []): task['done'] = checks.get(task['id'], False)
        return {'bookingID': booking['id'], 'canEdit': tutor, 'isPublished': published,
                'revision': row['revision'] if row and tutor else (row['published_revision'] if row else 0),
                'publishedRevision': row['published_revision'] if row else 0,
                'updatedAt': (row['updated'] if tutor else row['published']) if row and (tutor or published) else None,
                'publishedAt': row['published'] if published else None,
                'draft': json.loads(row['draft']) if row and tutor else None,
                'content': content, 'learnerNote': row['learner_note'] if published else ''}

    if method == 'GET' and len(parts) == 3: return read()
    def writable():
        fresh = api['member_booking'](c, user, booking['id'])
        if fresh['status'] != 'completed': raise error(409, 'Oturum durumu değişti.')
        if api['social'].blocked(c, booking['student_id'], booking['tutor_id']):
            raise error(403, 'Bu oturumda paylaşım kapalı.')
    writable()
    if method == 'PUT' and len(parts) == 3:
        if not tutor: raise error(403, 'Ders özetini yalnızca bu oturumun eğitmeni düzenleyebilir.')
        revision = payload.get('revision'); publish = payload.get('publish')
        if type(revision) is not int or revision < 0 or type(publish) is not bool:
            raise error(422, 'Özet sürümünü ve paylaşım seçimini kontrol et.')
        draft = payload.get('draft')
        if not isinstance(draft, dict): raise error(422, 'Ders özeti eksik.')
        summary = text(draft.get('summary', ''), 4000, publish)
        feedback = text(draft.get('feedback', ''), 2000, False)
        points = draft.get('takeaways', []); tasks = draft.get('tasks', [])
        if not isinstance(points, list) or len(points) > 8 or not isinstance(tasks, list) or len(tasks) > 8:
            raise error(422, 'En fazla sekiz kazanım ve sekiz çalışma adımı ekleyebilirsin.')
        points = [text(point, 400) for point in points]
        if publish and not points: raise error(422, 'Paylaşmadan önce en az bir öğrenme kazanımı ekle.')
        clean_tasks = []; ids = set()
        for task in tasks:
            if not isinstance(task, dict): raise error(422, 'Çalışma adımını kontrol et.')
            try: task_id = str(uuid.UUID(task.get('id', ''))).upper()
            except (ValueError, TypeError, AttributeError): raise error(422, 'Geçersiz çalışma adımı.')
            if task_id in ids: raise error(422, 'Aynı çalışma adımı iki kez eklenemez.')
            ids.add(task_id); clean_tasks.append({'id': task_id, 'title': text(task.get('title', ''), 300)})
        clean = json.dumps({'summary': summary, 'feedback': feedback, 'takeaways': points, 'tasks': clean_tasks}, ensure_ascii=False)
        c.execute('BEGIN IMMEDIATE')
        writable()
        existing = c.execute('SELECT revision FROM lesson_recaps WHERE booking_id=?', (booking['id'],)).fetchone()
        if (existing['revision'] if existing else 0) != revision:
            raise error(409, 'Özet başka bir yerde güncellendi. Güncel sürümü açıp değişikliklerini tekrar uygula.')
        changed = api['stamp'](); next_revision = revision + 1
        c.execute('INSERT INTO lesson_recaps(booking_id,draft,revision,updated) VALUES(?,?,?,?) '
                  'ON CONFLICT(booking_id) DO UPDATE SET draft=excluded.draft,revision=excluded.revision,updated=excluded.updated',
                  (booking['id'], clean, next_revision, changed))
        if publish:
            c.execute('UPDATE lesson_recaps SET content=?,published_revision=?,published=? WHERE booking_id=?',
                      (clean, next_revision, changed, booking['id']))
            for check in c.execute('SELECT task_id FROM recap_task_checks WHERE booking_id=?', (booking['id'],)).fetchall():
                if check['task_id'] not in ids:
                    c.execute('DELETE FROM recap_task_checks WHERE booking_id=? AND task_id=?', (booking['id'], check['task_id']))
        return read()
    if method == 'PATCH' and len(parts) == 5 and parts[3] == 'tasks':
        if tutor: raise error(403, 'Çalışma adımlarını öğrenci tamamlar.')
        if type(payload.get('done')) is not bool: raise error(422, 'Çalışma durumunu kontrol et.')
        c.execute('BEGIN IMMEDIATE')
        writable()
        row = c.execute('SELECT content,published_revision FROM lesson_recaps WHERE booking_id=?', (booking['id'],)).fetchone()
        if not row or not row['published_revision']: raise error(409, 'Eğitmenin henüz ders özetini paylaşmadı.')
        task = next((t for t in json.loads(row['content']).get('tasks', []) if t['id'] == parts[4].upper()), None)
        if not task: raise error(404, 'Çalışma adımı artık bu özette bulunmuyor.')
        c.execute('INSERT INTO recap_task_checks VALUES(?,?,?,?,?) ON CONFLICT(booking_id,task_id,user_id) '
                  'DO UPDATE SET done=excluded.done,updated=excluded.updated',
                  (booking['id'], task['id'], user, int(payload['done']), api['stamp']()))
        return read()
    if method == 'POST' and len(parts) == 4 and parts[3] == 'note':
        if tutor: raise error(403, 'Bu alan öğrencinin eğitmenine ilettiği not içindir.')
        note = text(payload.get('note', ''), 2000, False)
        c.execute('BEGIN IMMEDIATE')
        writable()
        row = c.execute('SELECT published_revision FROM lesson_recaps WHERE booking_id=?', (booking['id'],)).fetchone()
        if not row or not row['published_revision']: raise error(409, 'Özet paylaşıldığında bir not ekleyebilirsin.')
        c.execute('UPDATE lesson_recaps SET learner_note=?,note_updated=? WHERE booking_id=?',
                  (note, api['stamp'](), booking['id']))
        return read()
    raise error(404, 'Ders özeti işlemi bulunamadı.')
