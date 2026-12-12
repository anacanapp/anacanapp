import { useState, type FormEvent } from 'react';
import { Plus } from 'lucide-react';
import type { CrmSection } from './access';
import { azn, dt, I18nField, ImagePicker, isManager, useCrm, useCrmQuery, useCrmRefresh, useCrmRpc, useNotice, type I18n } from './shared';

interface Expert { id: string; name: string; role: I18n; bio: I18n; photo_url: string | null; credentials_checked: boolean; answers_questions: boolean; is_active: boolean; sort_order: number }
interface Service { id: string; slug: string; title: I18n; body: I18n; image_url: string | null; price_azn: number | null; duration_min: number | null; bookable: boolean; is_active: boolean; sort_order: number }
interface TeamData { experts: Expert[]; services: Service[] }
interface Question { id: string; question: string; answer: string | null; status: 'open' | 'answered' | 'declined'; expert: string | null; asker: string; created_at: string; answered_at: string | null }

const ANSWER_FOOTER = 'Bu, ümumi məlumatdır, tibbi məsləhət deyil. Şəxsi vəziyyətiniz üçün həkiminizə müraciət edin.';

export default function Team(_props: { onOpen: (section: CrmSection) => void }) {
  const { me } = useCrm();
  const manager = isManager(me.role);
  const [tab, setTab] = useState<'experts' | 'services' | 'questions'>('experts');
  const team = useCrmQuery<TeamData>('supermama_crm_team_v1');
  return (
    <>
      <div className="crm-head"><h1>Komanda</h1></div>
      <div className="crm-tabs">
        <button className={`crm-tab ${tab === 'experts' ? 'on' : ''}`} onClick={() => setTab('experts')}>Mütəxəssislər</button>
        <button className={`crm-tab ${tab === 'services' ? 'on' : ''}`} onClick={() => setTab('services')}>Xidmətlər</button>
        <button className={`crm-tab ${tab === 'questions' ? 'on' : ''}`} onClick={() => setTab('questions')}>Suallar</button>
      </div>
      {team.isError && <div className="crm-msg err">Yüklənmədi.</div>}
      {tab === 'experts' && <Experts experts={team.data?.experts ?? []} manager={manager} />}
      {tab === 'services' && <Services services={team.data?.services ?? []} manager={manager} />}
      {tab === 'questions' && <Questions />}
    </>
  );
}

function Experts({ experts, manager }: { experts: Expert[]; manager: boolean }) {
  const [editing, setEditing] = useState<Expert | 'new' | null>(null);
  return (
    <>
      <div className="crm-between" style={{ marginBottom: 12 }}>
        <p className="crm-muted" style={{ margin: 0 }}>Mütəxəssis tətbiqdə yalnız Anacan onun ixtisasını yoxladıqdan sonra “yoxlanılıb” kimi görünür. Yalnız real, sənədli ixtisas yazın.</p>
        {manager && <button className="crm-btn primary" onClick={() => setEditing('new')}><Plus size={15} />Yeni mütəxəssis</button>}
      </div>
      {editing && <ExpertForm value={editing === 'new' ? null : editing} onClose={() => setEditing(null)} />}
      <div className="crm-grid">
        {experts.map((x) => (
          <div key={x.id} className="crm-card">
            <div className="crm-row">
              {x.photo_url ? <img src={x.photo_url} alt="" className="crm-avatar" /> : <span className="crm-avatar" />}
              <div style={{ flex: 1 }}><b>{x.name}</b><div className="crm-muted">{x.role.az}</div></div>
            </div>
            <p className="crm-muted" style={{ whiteSpace: 'pre-wrap' }}>{(x.bio.az ?? '').slice(0, 220)}</p>
            <div className="crm-row">
              <span className={`crm-tag ${x.credentials_checked ? 'green' : 'amber'}`}>{x.credentials_checked ? 'Anacan yoxlayıb' : 'Yoxlama gözlənilir'}</span>
              {x.answers_questions && <span className="crm-tag blue">suallara cavab verir</span>}
              {!x.is_active && <span className="crm-tag">gizli</span>}
              {manager && <button className="crm-btn" onClick={() => setEditing(x)}>Dəyiş</button>}
            </div>
          </div>
        ))}
        {!experts.length && <p className="crm-muted">Hələ mütəxəssis yoxdur.</p>}
      </div>
    </>
  );
}

function ExpertForm({ value, onClose }: { value: Expert | null; onClose: () => void }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const [name, setName] = useState(value?.name ?? '');
  const [role, setRole] = useState<I18n>(value?.role ?? {});
  const [bio, setBio] = useState<I18n>(value?.bio ?? {});
  const [photo, setPhoto] = useState<string | null>(value?.photo_url ?? null);
  const [answers, setAnswers] = useState(value?.answers_questions ?? false);
  const [active, setActive] = useState(value?.is_active ?? true);
  const [sort, setSort] = useState(String(value?.sort_order ?? 0));
  const submit = async (event: FormEvent) => {
    event.preventDefault();
    try {
      await rpc('supermama_crm_expert_save_v1', { p: { id: value?.id, name, role, bio, photo_url: photo ?? '', answers_questions: answers, is_active: active, sort_order: Number(sort) || 0 } });
      refresh(); onClose();
    } catch (e) { notice.fail(e); }
  };
  return (
    <form className="crm-card" style={{ marginBottom: 14 }} onSubmit={(e) => void submit(e)}>
      <div className="crm-between"><h2>{value ? value.name : 'Yeni mütəxəssis'}</h2><button type="button" className="crm-btn" onClick={onClose}>Bağla</button></div>
      {notice.view}
      <div className="crm-form">
        <label className="crm-field">Ad, soyad<input className="crm-input" required minLength={2} maxLength={80} value={name} onChange={(e) => setName(e.target.value)} /></label>
        <label className="crm-field">Sıra<input className="crm-input" type="number" value={sort} onChange={(e) => setSort(e.target.value)} /></label>
        <label className="crm-row" style={{ gap: 4 }}><input type="checkbox" checked={answers} onChange={(e) => setAnswers(e.target.checked)} />Suallara cavab verir</label>
        <label className="crm-row" style={{ gap: 4 }}><input type="checkbox" checked={active} onChange={(e) => setActive(e.target.checked)} />Tətbiqdə görünsün</label>
      </div>
      <I18nField label="Vəzifə / ixtisas" value={role} onChange={setRole} max={120} />
      <I18nField label="Bio" value={bio} onChange={setBio} max={1500} multiline />
      <ImagePicker kind="expert" value={photo} onChange={setPhoto} label="Foto" />
      <button className="crm-btn primary" style={{ marginTop: 10 }} type="submit">Yadda saxla</button>
    </form>
  );
}

function Services({ services, manager }: { services: Service[]; manager: boolean }) {
  const [editing, setEditing] = useState<Service | 'new' | null>(null);
  return (
    <>
      {manager && <div className="crm-row" style={{ marginBottom: 12, justifyContent: 'flex-end' }}><button className="crm-btn primary" onClick={() => setEditing('new')}><Plus size={15} />Yeni xidmət</button></div>}
      {editing && <ServiceForm value={editing === 'new' ? null : editing} onClose={() => setEditing(null)} />}
      <div className="crm-card crm-scroll">
        <table className="crm-table">
          <thead><tr><th>Xidmət</th><th>Qiymət</th><th>Müddət</th><th>Yazılış</th><th>Status</th><th /></tr></thead>
          <tbody>
            {services.map((s) => (
              <tr key={s.id}>
                <td><b>{s.title.az}</b><div className="crm-muted">{s.slug}</div></td>
                <td>{s.price_azn != null ? azn(s.price_azn) : <span className="crm-tag amber">{'{{NEEDED}}'}</span>}</td>
                <td>{s.duration_min ? `${s.duration_min} dəq` : '—'}</td>
                <td>{s.bookable ? 'bəli' : 'yox'}</td>
                <td>{s.is_active ? <span className="crm-tag green">aktiv</span> : <span className="crm-tag">gizli</span>}</td>
                <td>{manager && <button className="crm-btn" onClick={() => setEditing(s)}>Dəyiş</button>}</td>
              </tr>
            ))}
            {!services.length && <tr><td colSpan={6} className="crm-muted">Hələ xidmət yoxdur.</td></tr>}
          </tbody>
        </table>
      </div>
    </>
  );
}

function ServiceForm({ value, onClose }: { value: Service | null; onClose: () => void }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const [slug, setSlug] = useState(value?.slug ?? '');
  const [title, setTitle] = useState<I18n>(value?.title ?? {});
  const [body, setBody] = useState<I18n>(value?.body ?? {});
  const [image, setImage] = useState<string | null>(value?.image_url ?? null);
  const [price, setPrice] = useState(value?.price_azn != null ? String(value.price_azn) : '');
  const [duration, setDuration] = useState(value?.duration_min ? String(value.duration_min) : '');
  const [bookable, setBookable] = useState(value?.bookable ?? true);
  const [active, setActive] = useState(value?.is_active ?? true);
  const submit = async (event: FormEvent) => {
    event.preventDefault();
    try {
      await rpc('supermama_crm_service_save_v1', { p: { id: value?.id, slug, title, body, image_url: image ?? '', price, duration_min: duration, bookable, is_active: active, sort_order: value?.sort_order ?? 0 } });
      refresh(); onClose();
    } catch (e) { notice.fail(e); }
  };
  return (
    <form className="crm-card" style={{ marginBottom: 14 }} onSubmit={(e) => void submit(e)}>
      <div className="crm-between"><h2>{value ? value.title.az : 'Yeni xidmət'}</h2><button type="button" className="crm-btn" onClick={onClose}>Bağla</button></div>
      {notice.view}
      <div className="crm-form">
        {!value && <label className="crm-field">Qısa ad (latın, defis)<input className="crm-input" required pattern="[a-z0-9-]{2,40}" value={slug} onChange={(e) => setSlug(e.target.value.toLowerCase())} placeholder="yoqa" /></label>}
        <label className="crm-field">Qiymət (₼)<input className="crm-input" type="number" min={0} step="0.01" value={price} onChange={(e) => setPrice(e.target.value)} placeholder="{{NEEDED}}" /></label>
        <label className="crm-field">Müddət (dəq)<input className="crm-input" type="number" min={5} max={600} value={duration} onChange={(e) => setDuration(e.target.value)} /></label>
        <label className="crm-row" style={{ gap: 4 }}><input type="checkbox" checked={bookable} onChange={(e) => setBookable(e.target.checked)} />Tətbiqdən yazılmaq olar</label>
        <label className="crm-row" style={{ gap: 4 }}><input type="checkbox" checked={active} onChange={(e) => setActive(e.target.checked)} />Tətbiqdə görünsün</label>
      </div>
      <I18nField label="Ad" value={title} onChange={setTitle} max={80} />
      <I18nField label="Təsvir" value={body} onChange={setBody} max={1500} multiline />
      <ImagePicker kind="service" value={image} onChange={setImage} />
      <button className="crm-btn primary" style={{ marginTop: 10 }} type="submit">Yadda saxla</button>
    </form>
  );
}

function Questions() {
  const questions = useCrmQuery<Question[]>('supermama_crm_questions_v1');
  return (
    <>
      <div className="crm-msg ok" style={{ background: '#fff4d0', color: 'var(--c-amber)' }}>
        Cavab ümumi məlumat olmalıdır: diaqnoz qoymayın, dərman və doza yazmayın. Təcili hallarda 103 / 112. Tətbiq hər cavabın altına “həkiminizə müraciət edin” qeydini avtomatik əlavə edir.
      </div>
      <div className="crm-list crm-card">
        {(questions.data ?? []).map((q) => <QuestionItem key={q.id} q={q} />)}
        {questions.data && !questions.data.length && <p className="crm-muted">Hələ sual yoxdur.</p>}
      </div>
    </>
  );
}

function QuestionItem({ q }: { q: Question }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const [answer, setAnswer] = useState(q.answer ?? '');
  const send = async (status: 'answered' | 'declined') => {
    try { await rpc('supermama_crm_question_answer_v1', { p_id: q.id, p_answer: answer, p_status: status }); refresh(); } catch (e) { notice.fail(e); }
  };
  return (
    <div className="crm-item" style={{ flexDirection: 'column', alignItems: 'stretch' }}>
      <div className="crm-between">
        <span className="crm-muted">#{q.asker} · {q.expert ?? 'Supermama'} · {dt(q.created_at)}</span>
        <span className={`crm-tag ${q.status === 'open' ? 'amber' : q.status === 'answered' ? 'green' : ''}`}>{q.status === 'open' ? 'Cavab gözləyir' : q.status === 'answered' ? 'Cavablanıb' : 'Cavabsız bağlanıb'}</span>
      </div>
      <div style={{ whiteSpace: 'pre-wrap' }}>{q.question}</div>
      {notice.view}
      {q.status === 'open' ? (
        <>
          <textarea className="crm-textarea" maxLength={4000} value={answer} onChange={(e) => setAnswer(e.target.value)} placeholder="Cavab" />
          <p className="crm-muted">{ANSWER_FOOTER}</p>
          <div className="crm-row">
            <button className="crm-btn primary" disabled={answer.trim().length < 2} onClick={() => void send('answered')}>Cavab ver</button>
            <button className="crm-btn" onClick={() => void send('declined')}>Həkimə yönləndir və bağla</button>
          </div>
        </>
      ) : q.answer && <div className="crm-muted" style={{ whiteSpace: 'pre-wrap' }}>{q.answer}</div>}
    </div>
  );
}
