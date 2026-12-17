import { useState, type FormEvent } from 'react';
import { AlertTriangle, Info, MessageCircleQuestion, Pencil, Plus, ShieldCheck, Sparkles, UserSquare2 } from 'lucide-react';
import type { CrmSection } from './access';
import { azn, dt, EmptyState, I18nField, ImagePicker, Initials, isManager, Needed, PageHeader, Sheet, useCrm, useCrmQuery, useCrmRefresh, useCrmRpc, useNotice, type I18n } from './shared';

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
      <PageHeader title="Komanda" />
      <div className="crm-tabs" role="tablist">
        <button role="tab" aria-selected={tab === 'experts'} className={`crm-tab ${tab === 'experts' ? 'on' : ''}`} onClick={() => setTab('experts')}>Mütəxəssislər</button>
        <button role="tab" aria-selected={tab === 'services'} className={`crm-tab ${tab === 'services' ? 'on' : ''}`} onClick={() => setTab('services')}>Xidmətlər</button>
        <button role="tab" aria-selected={tab === 'questions'} className={`crm-tab ${tab === 'questions' ? 'on' : ''}`} onClick={() => setTab('questions')}>Suallar</button>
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
      <div className="crm-toolbar">
        <p className="crm-note"><Info size={15} /><span>Mütəxəssis tətbiqdə yalnız Anacan onun ixtisasını yoxladıqdan sonra “yoxlanılıb” kimi görünür. Yalnız real, sənədli ixtisas yazın.</span></p>
        {manager && <button className="crm-btn primary" onClick={() => setEditing('new')}><Plus size={16} />Yeni mütəxəssis</button>}
      </div>
      {editing && <ExpertForm value={editing === 'new' ? null : editing} onClose={() => setEditing(null)} />}
      <div className="crm-cards">
        {experts.map((x) => (
          <div key={x.id} className="crm-card" style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            <div className="crm-row" style={{ flexWrap: 'nowrap', gap: 12 }}>
              {x.photo_url ? <img src={x.photo_url} alt="" className="crm-avatar" /> : <span className="crm-initials" style={{ width: 44, height: 44, fontSize: 15 }} aria-hidden>{x.name.slice(0, 1).toUpperCase()}</span>}
              <div style={{ flex: 1, minWidth: 0 }}><b style={{ fontWeight: 600, fontSize: 15 }}>{x.name}</b><div className="crm-muted">{x.role.az}</div></div>
              {manager && <button className="crm-btn ghost sm icon" aria-label={`Dəyiş: ${x.name}`} title="Dəyiş" onClick={() => setEditing(x)}><Pencil size={15} /></button>}
            </div>
            {x.bio.az && <p className="crm-muted" style={{ whiteSpace: 'pre-wrap', margin: 0 }}>{x.bio.az.slice(0, 220)}</p>}
            <div className="crm-row" style={{ gap: 6, marginTop: 'auto' }}>
              <span className={`crm-tag ${x.credentials_checked ? 'green' : 'amber'}`}><ShieldCheck size={12} />{x.credentials_checked ? 'Anacan yoxlayıb' : 'Yoxlama gözlənilir'}</span>
              {x.answers_questions && <span className="crm-tag blue">suallara cavab verir</span>}
              {!x.is_active && <span className="crm-tag">gizli</span>}
            </div>
          </div>
        ))}
        {!experts.length && <div className="crm-card"><EmptyState icon={<UserSquare2 size={18} />}>Hələ mütəxəssis yoxdur.</EmptyState></div>}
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
    <Sheet title={value ? value.name : 'Yeni mütəxəssis'} onClose={onClose} onSubmit={(e) => void submit(e)}
      footer={<><button className="crm-btn primary" type="submit">Yadda saxla</button><button type="button" className="crm-btn ghost" onClick={onClose}>Bağla</button></>}>
      {notice.view}
      <div className="crm-form">
        <label className="crm-field">Ad, soyad<input className="crm-input" required minLength={2} maxLength={80} value={name} onChange={(e) => setName(e.target.value)} /></label>
        <label className="crm-field">Sıra<input className="crm-input" type="number" value={sort} onChange={(e) => setSort(e.target.value)} /></label>
        <label className="crm-check"><input type="checkbox" checked={answers} onChange={(e) => setAnswers(e.target.checked)} />Suallara cavab verir</label>
        <label className="crm-check"><input type="checkbox" checked={active} onChange={(e) => setActive(e.target.checked)} />Tətbiqdə görünsün</label>
      </div>
      <I18nField label="Vəzifə / ixtisas" value={role} onChange={setRole} max={120} />
      <I18nField label="Bio" value={bio} onChange={setBio} max={1500} multiline />
      <ImagePicker kind="expert" value={photo} onChange={setPhoto} label="Foto" />
    </Sheet>
  );
}

function Services({ services, manager }: { services: Service[]; manager: boolean }) {
  const [editing, setEditing] = useState<Service | 'new' | null>(null);
  return (
    <>
      {manager && <div className="crm-row" style={{ marginBottom: 16, justifyContent: 'flex-end' }}><button className="crm-btn primary" onClick={() => setEditing('new')}><Plus size={16} />Yeni xidmət</button></div>}
      {editing && <ServiceForm value={editing === 'new' ? null : editing} onClose={() => setEditing(null)} />}
      <div className="crm-card crm-scroll">
        <table className="crm-table">
          <thead><tr><th>Xidmət</th><th className="num">Qiymət</th><th className="num">Müddət</th><th>Yazılış</th><th>Status</th><th><span className="crm-sr">Əməliyyatlar</span></th></tr></thead>
          <tbody>
            {services.map((s) => (
              <tr key={s.id}>
                <td><b style={{ fontWeight: 600 }}>{s.title.az}</b><div className="crm-muted"><code>{s.slug}</code></div></td>
                <td className="num">{s.price_azn != null ? azn(s.price_azn) : <Needed topic="qiymət" />}</td>
                <td className="num">{s.duration_min ? `${s.duration_min} dəq` : <span className="crm-muted">—</span>}</td>
                <td>{s.bookable ? 'bəli' : 'yox'}</td>
                <td>{s.is_active ? <span className="crm-tag green dot">aktiv</span> : <span className="crm-tag dot">gizli</span>}</td>
                <td className="crm-actions-cell"><div className="crm-row">{manager && <button className="crm-btn ghost sm" onClick={() => setEditing(s)}><Pencil size={14} />Dəyiş</button>}</div></td>
              </tr>
            ))}
            {!services.length && <tr><td colSpan={6}><EmptyState icon={<Sparkles size={18} />}>Hələ xidmət yoxdur.</EmptyState></td></tr>}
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
    <Sheet title={value ? value.title.az : 'Yeni xidmət'} onClose={onClose} onSubmit={(e) => void submit(e)}
      footer={<><button className="crm-btn primary" type="submit">Yadda saxla</button><button type="button" className="crm-btn ghost" onClick={onClose}>Bağla</button></>}>
      {notice.view}
      <div className="crm-form">
        {!value && <label className="crm-field">Qısa ad (latın, defis)<input className="crm-input" required pattern="[a-z0-9-]{2,40}" value={slug} onChange={(e) => setSlug(e.target.value.toLowerCase())} placeholder="yoqa" /></label>}
        <label className="crm-field">Qiymət (₼)<input className="crm-input" type="number" min={0} step="0.01" value={price} onChange={(e) => setPrice(e.target.value)} placeholder="Razılaşdırılmalıdır" /></label>
        <label className="crm-field">Müddət (dəq)<input className="crm-input" type="number" min={5} max={600} value={duration} onChange={(e) => setDuration(e.target.value)} /></label>
        <label className="crm-check"><input type="checkbox" checked={bookable} onChange={(e) => setBookable(e.target.checked)} />Tətbiqdən yazılmaq olar</label>
        <label className="crm-check"><input type="checkbox" checked={active} onChange={(e) => setActive(e.target.checked)} />Tətbiqdə görünsün</label>
      </div>
      <I18nField label="Ad" value={title} onChange={setTitle} max={80} />
      <I18nField label="Təsvir" value={body} onChange={setBody} max={1500} multiline />
      <ImagePicker kind="service" value={image} onChange={setImage} />
    </Sheet>
  );
}

function Questions() {
  const questions = useCrmQuery<Question[]>('supermama_crm_questions_v1');
  return (
    <>
      <div className="crm-msg warn" style={{ marginBottom: 16 }}>
        <AlertTriangle size={16} /><span>Cavab ümumi məlumat olmalıdır: diaqnoz qoymayın, dərman və doza yazmayın. Təcili hallarda 103 / 112. Tətbiq hər cavabın altına “həkiminizə müraciət edin” qeydini avtomatik əlavə edir.</span>
      </div>
      <div className="crm-list crm-card flush">
        {(questions.data ?? []).map((q) => <QuestionItem key={q.id} q={q} />)}
        {questions.data && !questions.data.length && <EmptyState icon={<MessageCircleQuestion size={18} />}>Hələ sual yoxdur.</EmptyState>}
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
    <div className="crm-item" style={{ flexDirection: 'column', alignItems: 'stretch', gap: 10 }}>
      <div className="crm-between">
        <span className="crm-meta"><code>#{q.asker}</code><span className="dot" />{q.expert ?? 'Supermama'}<span className="dot" />{dt(q.created_at)}</span>
        <span className={`crm-tag dot ${q.status === 'open' ? 'amber' : q.status === 'answered' ? 'green' : ''}`}>{q.status === 'open' ? 'Cavab gözləyir' : q.status === 'answered' ? 'Cavablanıb' : 'Cavabsız bağlanıb'}</span>
      </div>
      <div style={{ whiteSpace: 'pre-wrap', fontSize: 15, lineHeight: 1.55 }}>{q.question}</div>
      {notice.view}
      {q.status === 'open' ? (
        <>
          <textarea className="crm-textarea" maxLength={4000} value={answer} onChange={(e) => setAnswer(e.target.value)} placeholder="Cavab" />
          <p className="crm-hint">{ANSWER_FOOTER}</p>
          <div className="crm-row">
            <button className="crm-btn primary" disabled={answer.trim().length < 2} onClick={() => void send('answered')}>Cavab ver</button>
            <button className="crm-btn ghost" onClick={() => void send('declined')}>Həkimə yönləndir və bağla</button>
          </div>
        </>
      ) : q.answer && <div className="crm-quote">{q.answer}</div>}
    </div>
  );
}
