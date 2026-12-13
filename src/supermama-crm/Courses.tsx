import { useRef, useState, type FormEvent } from 'react';
import { ArrowDown, ArrowUp, Plus, Trash2, Upload } from 'lucide-react';
import { fileExt, uploadToSignedUrl, VIDEO_TYPES, videoDuration } from './upload';
import { azn, dt, I18nField, ImagePicker, useCrm, useCrmFunction, useCrmQuery, useCrmRefresh, useCrmRpc, useNotice, type I18n } from './shared';

interface CrmLesson { id: string; title: I18n; body: I18n; position: number; duration_sec: number | null; is_free_preview: boolean; has_video: boolean; video_size: number | null; video_mime: string | null }
interface CrmCourse {
  id: string; title: I18n; body: I18n; cover_url: string | null; price_azn: number; compare_at_azn: number | null; expert_id: string | null;
  status: 'draft' | 'published' | 'unpublished'; medical_reviewer: string | null; medical_reviewed_at: string | null; reviewed: boolean; buyers: number;
  lesson_list: CrmLesson[]; created_at: string;
}
interface TeamLite { experts: Array<{ id: string; name: string; is_active: boolean }> }

const STATUS_LABEL: Record<CrmCourse['status'], [string, string]> = { draft: ['Qaralama', ''], published: ['Dərc olunub', 'green'], unpublished: ['Dərcdən çıxarılıb', 'amber'] };
const MAX_VIDEO_BYTES = 4 * 1024 * 1024 * 1024;
const mb = (bytes: number | null) => (bytes ? `${(bytes / 1024 / 1024).toFixed(0)} MB` : '');
const mmss = (sec: number | null) => (sec ? `${Math.floor(sec / 60)}:${String(sec % 60).padStart(2, '0')}` : '');

export default function Courses() {
  const courses = useCrmQuery<CrmCourse[]>('supermama_crm_courses_v1');
  const team = useCrmQuery<TeamLite>('supermama_crm_team_v1');
  const [openId, setOpenId] = useState<string | null>(null);
  const [creating, setCreating] = useState(false);
  const open = courses.data?.find((c) => c.id === openId);
  return (
    <>
      <div className="crm-between" style={{ marginBottom: 12 }}>
        <p className="crm-muted" style={{ margin: 0 }}>Kursu dərc etmək üçün: bütün dərslərə video yüklənməli və Anacan tərəfindən tibbi rəy qeyd olunmalıdır. Qiymət: 14.99 ₼ [CONFIRMED].</p>
        <button className="crm-btn primary" onClick={() => { setCreating(true); setOpenId(null); }}><Plus size={15} />Yeni kurs</button>
      </div>
      {creating && <CourseForm team={team.data} onClose={(id) => { setCreating(false); if (id) setOpenId(id); }} />}
      {open ? <CourseEditor course={open} team={team.data} onBack={() => setOpenId(null)} /> : (
        <div className="crm-grid">
          {(courses.data ?? []).map((c) => (
            <button key={c.id} className="crm-card" style={{ textAlign: 'start', cursor: 'pointer' }} onClick={() => setOpenId(c.id)}>
              {c.cover_url && <img src={c.cover_url} alt="" style={{ width: '100%', aspectRatio: '16/9', objectFit: 'cover', borderRadius: 10, marginBottom: 8 }} />}
              <h2>{c.title.az}</h2>
              <div className="crm-row">
                <span className={`crm-tag ${STATUS_LABEL[c.status][1]}`}>{STATUS_LABEL[c.status][0]}</span>
                <span className={`crm-tag ${c.reviewed ? 'green' : 'amber'}`}>{c.reviewed ? 'Tibbi rəy var' : 'Tibbi rəy gözlənilir'}</span>
                <span className="crm-tag">{c.lesson_list.length} dərs</span>
                <span className="crm-tag blue">{azn(c.price_azn)}</span>
                <span className="crm-tag">{c.buyers} alıcı</span>
              </div>
            </button>
          ))}
          {courses.data && !courses.data.length && <p className="crm-muted">Hələ kurs yoxdur.</p>}
        </div>
      )}
    </>
  );
}

function CourseForm({ course, team, onClose }: { course?: CrmCourse; team?: TeamLite; onClose: (id?: string) => void }) {
  const { me } = useCrm();
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const canPrice = me.role === 'owner' || me.role === 'admin';
  const [title, setTitle] = useState<I18n>(course?.title ?? {});
  const [body, setBody] = useState<I18n>(course?.body ?? {});
  const [cover, setCover] = useState<string | null>(course?.cover_url ?? null);
  const [expert, setExpert] = useState(course?.expert_id ?? '');
  const [price, setPrice] = useState(course ? String(course.price_azn) : '14.99');
  const [compareAt, setCompareAt] = useState(course?.compare_at_azn != null ? String(course.compare_at_azn) : '');
  const submit = async (event: FormEvent) => {
    event.preventDefault();
    const payload: Record<string, unknown> = { id: course?.id, title, body, cover_url: cover ?? '', expert_id: expert };
    if (canPrice && course) Object.assign(payload, { price, compare_at: compareAt });
    try {
      const saved = await rpc<{ id: string }>('supermama_crm_course_save_v1', { p: payload });
      refresh(); notice.ok('Yadda saxlanıldı.');
      if (!course) onClose(saved.id);
    } catch (e) { notice.fail(e); }
  };
  return (
    <form className="crm-card" style={{ marginBottom: 14 }} onSubmit={(e) => void submit(e)}>
      <div className="crm-between"><h2>{course ? 'Kurs məlumatı' : 'Yeni kurs'}</h2>{!course && <button type="button" className="crm-btn" onClick={() => onClose()}>Bağla</button>}</div>
      {notice.view}
      <I18nField label="Ad" value={title} onChange={setTitle} max={120} />
      <I18nField label="Təsvir" value={body} onChange={setBody} max={4000} multiline />
      <p className="crm-muted">Tibbi iddia yazmayın (məs. “müalicə edir”, “zəmanət verir”). Süni qida reklamı olmasın.</p>
      <div className="crm-form">
        <label className="crm-field">Mütəxəssis
          <select className="crm-select" value={expert} onChange={(e) => setExpert(e.target.value)}>
            <option value="">—</option>{(team?.experts ?? []).map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
          </select>
        </label>
        {course && (
          <label className="crm-field">Qiymət (₼){!canPrice && ' · yalnız sahib dəyişir'}
            <input className="crm-input" type="number" min={0.5} max={1000} step="0.01" disabled={!canPrice} value={price} onChange={(e) => setPrice(e.target.value)} />
          </label>
        )}
        {course && canPrice && (
          <label className="crm-field">Köhnə qiymət (üstündən xətt)
            <input className="crm-input" type="number" min={0} step="0.01" value={compareAt} onChange={(e) => setCompareAt(e.target.value)} />
          </label>
        )}
      </div>
      {canPrice && course && <p className="crm-muted">Yeni qiymət tətbiqdə və saytda dərhal görünür. Ödəniş hər yerdə Epoint kartı ilədir.</p>}
      <ImagePicker kind="course" value={cover} onChange={setCover} label="Üz qabığı" />
      <button className="crm-btn primary" style={{ marginTop: 10 }} type="submit">Yadda saxla</button>
    </form>
  );
}

function CourseEditor({ course, team, onBack }: { course: CrmCourse; team?: TeamLite; onBack: () => void }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const [newLesson, setNewLesson] = useState('');
  const lessons = [...course.lesson_list].sort((a, b) => a.position - b.position);
  const run = async (fn: () => Promise<unknown>, ok?: string) => { try { await fn(); refresh(); if (ok) notice.ok(ok); } catch (e) { notice.fail(e); refresh(); } };
  const move = (index: number, delta: number) => {
    const ids = lessons.map((l) => l.id);
    const target = index + delta;
    if (target < 0 || target >= ids.length) return;
    [ids[index], ids[target]] = [ids[target], ids[index]];
    void run(() => rpc('supermama_crm_lessons_reorder_v1', { p_course: course.id, p_ids: ids }));
  };
  return (
    <>
      <div className="crm-row" style={{ marginBottom: 12 }}>
        <button className="crm-btn" onClick={onBack}>← Kurslar</button>
        <b style={{ fontSize: 17 }}>{course.title.az}</b>
        <span className={`crm-tag ${STATUS_LABEL[course.status][1]}`}>{STATUS_LABEL[course.status][0]}</span>
        <span style={{ marginInlineStart: 'auto' }} />
        {course.status === 'published'
          ? <button className="crm-btn" onClick={() => void run(() => rpc('supermama_crm_course_publish_v1', { p_course: course.id, p_publish: false }), 'Dərcdən çıxarıldı.')}>Dərcdən çıxar</button>
          : <button className="crm-btn primary" onClick={() => void run(() => rpc('supermama_crm_course_publish_v1', { p_course: course.id, p_publish: true }), 'Dərc olundu.')}>Dərc et</button>}
      </div>
      {notice.view}
      <div className="crm-card" style={{ marginBottom: 14 }}>
        <h2>Tibbi rəy</h2>
        {course.reviewed
          ? <p>Rəy verən: <b>{course.medical_reviewer}</b> · {dt(course.medical_reviewed_at, false)}</p>
          : <p className="crm-muted">Hələ qeyd olunmayıb. Rəyi Anacan administratoru qeyd edir ({'{{NEEDED: medical reviewer}}'}). Mətn və ya video dəyişsə, yenidən rəy tələb oluna bilər.</p>}
      </div>
      <CourseForm course={course} team={team} onClose={() => undefined} />
      <div className="crm-card">
        <h2>Dərslər <span className="crm-tag">{lessons.length}</span></h2>
        <div className="crm-list">
          {lessons.map((lesson, index) => (
            <LessonRow key={lesson.id} lesson={lesson} published={course.status === 'published'}
              onUp={index > 0 ? () => move(index, -1) : undefined} onDown={index < lessons.length - 1 ? () => move(index, 1) : undefined} />
          ))}
        </div>
        <form className="crm-row" style={{ marginTop: 10 }} onSubmit={(e) => {
          e.preventDefault();
          void run(async () => { await rpc('supermama_crm_lesson_save_v1', { p: { course_id: course.id, title: { az: newLesson } } }); setNewLesson(''); });
        }}>
          <input className="crm-input" style={{ maxWidth: 360 }} required maxLength={120} placeholder="Yeni dərsin adı" value={newLesson} onChange={(e) => setNewLesson(e.target.value)} />
          <button className="crm-btn primary" type="submit"><Plus size={15} />Dərs əlavə et</button>
        </form>
      </div>
    </>
  );
}

function LessonRow({ lesson, published, onUp, onDown }: { lesson: CrmLesson; published: boolean; onUp?: () => void; onDown?: () => void }) {
  const { apikey } = useCrm();
  const rpc = useCrmRpc();
  const call = useCrmFunction();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const [editing, setEditing] = useState(false);
  const [title, setTitle] = useState<I18n>(lesson.title);
  const [body, setBody] = useState<I18n>(lesson.body);
  const [progress, setProgress] = useState<number | null>(null);
  const abort = useRef<AbortController | null>(null);

  const save = async (patch: Partial<{ title: I18n; body: I18n; is_free_preview: boolean }>) => {
    try {
      await rpc('supermama_crm_lesson_save_v1', { p: { id: lesson.id, title, body, duration_sec: lesson.duration_sec ?? '', is_free_preview: lesson.is_free_preview, ...patch } });
      refresh(); setEditing(false);
    } catch (e) { notice.fail(e); }
  };
  const upload = async (file: File | undefined) => {
    if (!file) return;
    const ext = fileExt(file.name);
    const mime = VIDEO_TYPES[ext];
    if (!mime) { notice.error('Yalnız MP4, M4V, WEBM və ya MOV.'); return; }
    if (file.size > MAX_VIDEO_BYTES) { notice.error('Fayl 4 GB-dan böyükdür.'); return; }
    notice.clear(); setProgress(0);
    abort.current = new AbortController();
    try {
      const duration = await videoDuration(file);
      const target = await call<{ path: string; signed_url: string; mime: string }>({ action: 'video_upload_url', lesson_id: lesson.id, ext });
      await uploadToSignedUrl(target.signed_url, file, target.mime, { apikey, onProgress: setProgress, signal: abort.current.signal });
      await call({ action: 'video_attach', lesson_id: lesson.id, path: target.path, mime: target.mime, size: file.size, ...(duration ? { duration } : {}) });
      refresh(); notice.ok('Video yükləndi.');
    } catch (e) {
      if (!(e instanceof Error && e.message === 'UPLOAD_ABORTED')) notice.fail(e);
    } finally { setProgress(null); abort.current = null; }
  };
  const remove = async () => {
    if (!window.confirm('Dərs və onun videosu silinsin?')) return;
    try { await call({ action: 'lesson_delete', lesson_id: lesson.id }); refresh(); } catch (e) { notice.fail(e); }
  };
  return (
    <div className="crm-item" style={{ flexDirection: 'column', alignItems: 'stretch' }}>
      <div className="crm-row">
        <span className="crm-tag">{lesson.position}</span>
        <b style={{ flex: 1, minWidth: 160 }}>{lesson.title.az}</b>
        {lesson.has_video ? <span className="crm-tag green">video {mmss(lesson.duration_sec)} {mb(lesson.video_size)}</span> : <span className="crm-tag amber">video yoxdur</span>}
        <label className="crm-row crm-muted" style={{ gap: 4 }}>
          <input type="checkbox" checked={lesson.is_free_preview} onChange={(e) => void save({ is_free_preview: e.target.checked })} />Pulsuz baxış
        </label>
        <button className="crm-btn" aria-label="Yuxarı" disabled={!onUp} onClick={onUp}><ArrowUp size={14} /></button>
        <button className="crm-btn" aria-label="Aşağı" disabled={!onDown} onClick={onDown}><ArrowDown size={14} /></button>
        <label className="crm-btn" style={{ opacity: progress !== null ? 0.5 : 1 }}>
          <Upload size={14} />{lesson.has_video ? 'Videonu dəyiş' : 'Video yüklə'}
          <input type="file" hidden accept="video/mp4,video/webm,video/quicktime,video/x-m4v,.mp4,.m4v,.webm,.mov" disabled={progress !== null}
            onChange={(e) => { void upload(e.target.files?.[0]); e.target.value = ''; }} />
        </label>
        <button className="crm-btn" onClick={() => setEditing((v) => !v)}>Mətn</button>
        {!published && <button className="crm-btn danger" aria-label="Sil" onClick={() => void remove()}><Trash2 size={14} /></button>}
      </div>
      {progress !== null && (
        <div className="crm-row">
          <div className="crm-progress" style={{ flex: 1 }}><span style={{ width: `${Math.round(progress * 100)}%` }} /></div>
          <span className="crm-muted">{Math.round(progress * 100)}%</span>
          <button className="crm-btn" onClick={() => abort.current?.abort()}>Dayandır</button>
        </div>
      )}
      {notice.view}
      {editing && (
        <form onSubmit={(e) => { e.preventDefault(); void save({}); }}>
          <I18nField label="Ad" value={title} onChange={setTitle} max={120} />
          <I18nField label="Qısa təsvir" value={body} onChange={setBody} max={2000} multiline />
          <button className="crm-btn primary" type="submit">Yadda saxla</button>
        </form>
      )}
    </div>
  );
}
