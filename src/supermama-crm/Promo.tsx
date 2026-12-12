import { useState, type FormEvent } from 'react';
import { QRCodeCanvas } from 'qrcode.react';
import { Plus } from 'lucide-react';
import { promoDiscount, promoPrice, type PromoKind } from '@/lib/supermama/pricing';
import type { CrmSection } from './access';
import { azn, dt, fromLocalInput, I18nField, ImagePicker, toLocalInput, useCrm, useCrmQuery, useCrmRefresh, useCrmRpc, useNotice, type I18n } from './shared';

interface PromoCode {
  id: string; code: string; kind: PromoKind; value: number; scope: string; course_id: string | null; max_uses: number | null; used_count: number;
  starts_at: string | null; ends_at: string | null; is_active: boolean; label: string | null; created_at: string;
}
interface PushRequest { id: string; title: string; body: string; audience: { stages?: string[]; baku_only?: boolean }; target: string; send_after: string | null; status: string; review_note: string | null; created_at: string }
interface Banner { id: string; title: I18n; subtitle: I18n; cta: I18n; image_url: string | null; target: string; course_id: string | null; status: string; is_active: boolean; starts_at: string | null; ends_at: string | null }
interface PromoData { promos: PromoCode[]; pushes: PushRequest[]; banners: Banner[] }
interface CourseLite { id: string; title: I18n; price_azn: number }

const APP_LINK = 'https://app.anacan.az/tool/supermama';
const KIND_LABEL: Record<PromoKind, string> = { pct: 'Faiz endirim', fixed: 'Məbləğ endirim', price: 'Sabit qiymət' };
const REVIEW: Record<string, [string, string]> = {
  pending: ['Anacan təsdiqini gözləyir', 'amber'], approved: ['Təsdiqlənib', 'green'], rejected: ['Rədd edilib', 'red'], sent: ['Göndərilib', 'blue'], withdrawn: ['Geri götürülüb', ''],
};
const STAGE_LABEL: Record<string, string> = { flow: 'Tsikl', bump: 'Hamiləlik', mommy: 'Analıq' };
const TARGET_LABEL: Record<string, string> = { hub: 'Supermama səhifəsi', course: 'Video kurs', schedule: 'Cədvəl' };

export default function Promo(_props: { onOpen: (section: CrmSection) => void }) {
  const [tab, setTab] = useState<'codes' | 'push' | 'banner'>('codes');
  const data = useCrmQuery<PromoData>('supermama_crm_promos_v1');
  const courses = useCrmQuery<CourseLite[]>('supermama_crm_courses_v1');
  return (
    <>
      <div className="crm-head"><h1>Tanıtım</h1></div>
      <div className="crm-tabs">
        <button className={`crm-tab ${tab === 'codes' ? 'on' : ''}`} onClick={() => setTab('codes')}>Promo kodlar</button>
        <button className={`crm-tab ${tab === 'push' ? 'on' : ''}`} onClick={() => setTab('push')}>Push sorğusu</button>
        <button className={`crm-tab ${tab === 'banner' ? 'on' : ''}`} onClick={() => setTab('banner')}>Banner</button>
      </div>
      {data.isError && <div className="crm-msg err">Yüklənmədi.</div>}
      {tab === 'codes' && <Codes promos={data.data?.promos ?? []} courses={courses.data ?? []} />}
      {tab === 'push' && <Pushes pushes={data.data?.pushes ?? []} />}
      {tab === 'banner' && <Banners banners={data.data?.banners ?? []} courses={courses.data ?? []} />}
    </>
  );
}

function Codes({ promos, courses }: { promos: PromoCode[]; courses: CourseLite[] }) {
  const [editing, setEditing] = useState<PromoCode | 'new' | null>(null);
  const [qr, setQr] = useState<string | null>(null);
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const listPrice = (p: PromoCode) => Number(courses.find((c) => c.id === p.course_id)?.price_azn ?? courses[0]?.price_azn ?? 14.99);
  return (
    <>
      <div className="crm-between" style={{ marginBottom: 12 }}>
        <p className="crm-muted" style={{ margin: 0 }}>Promo kod yalnız saytda kartla ödənişdə işləyir (App Store və Google Play qiymətini mağaza təyin edir). Qiyməti həmişə server hesablayır.</p>
        <button className="crm-btn primary" onClick={() => setEditing('new')}><Plus size={15} />Yeni kod</button>
      </div>
      {notice.view}
      {editing && <CodeForm value={editing === 'new' ? null : editing} courses={courses} onClose={() => setEditing(null)} />}
      <div className="crm-card crm-scroll">
        <table className="crm-table">
          <thead><tr><th>Kod</th><th>Növ</th><th>Kurs</th><th>Qiymət</th><th>İstifadə</th><th>Müddət</th><th>Status</th><th /></tr></thead>
          <tbody>
            {promos.map((p) => {
              const list = listPrice(p);
              return (
                <tr key={p.id}>
                  <td><b>{p.code}</b>{p.label && <div className="crm-muted">{p.label}</div>}</td>
                  <td>{KIND_LABEL[p.kind]} · {p.kind === 'pct' ? `${p.value}%` : azn(p.value)}</td>
                  <td>{courses.find((c) => c.id === p.course_id)?.title.az ?? 'Bütün kurslar'}</td>
                  <td><s className="crm-muted">{azn(list)}</s> <b>{azn(promoPrice(p.kind, Number(p.value), list))}</b></td>
                  <td>{p.used_count}{p.max_uses ? ` / ${p.max_uses}` : ''}</td>
                  <td>{p.starts_at || p.ends_at ? `${dt(p.starts_at, false)} – ${dt(p.ends_at, false)}` : '—'}</td>
                  <td>{p.is_active ? <span className="crm-tag green">aktiv</span> : <span className="crm-tag">söndürülüb</span>}</td>
                  <td><div className="crm-row">
                    <button className="crm-btn" onClick={() => setEditing(p)}>Dəyiş</button>
                    <button className="crm-btn" onClick={() => setQr(qr === p.code ? null : p.code)}>QR</button>
                    <button className="crm-btn" onClick={async () => {
                      try { await rpc('supermama_crm_promo_save_v1', { p: { ...p, is_active: !p.is_active } }); refresh(); } catch (e) { notice.fail(e); }
                    }}>{p.is_active ? 'Söndür' : 'Aktiv et'}</button>
                  </div></td>
                </tr>
              );
            })}
            {!promos.length && <tr><td colSpan={8} className="crm-muted">Hələ kod yoxdur.</td></tr>}
          </tbody>
        </table>
      </div>
      {qr && <QrCard code={qr} />}
    </>
  );
}

function QrCard({ code }: { code: string }) {
  const link = `${APP_LINK}?promo=${encodeURIComponent(code)}`;
  const download = () => {
    const canvas = document.getElementById('sm-promo-qr') as HTMLCanvasElement | null;
    if (!canvas) return;
    const a = document.createElement('a');
    a.href = canvas.toDataURL('image/png');
    a.download = `supermama-${code}.png`;
    a.click();
  };
  return (
    <div className="crm-card" style={{ marginTop: 14, display: 'flex', gap: 16, alignItems: 'center', flexWrap: 'wrap' }}>
      <QRCodeCanvas id="sm-promo-qr" value={link} size={180} marginSize={2} />
      <div>
        <h2>{code}</h2>
        <p className="crm-muted" style={{ wordBreak: 'break-all' }}>{link}</p>
        <p className="crm-muted">Studiyada çap edin: skan edən Anacan-da Supermama səhifəsini açır, kod ödəniş zamanı avtomatik yazılır. [VERIFY: tətbiq quraşdırılmayıbsa link brauzerdə açılır]</p>
        <button className="crm-btn" onClick={download}>PNG yüklə</button>
      </div>
    </div>
  );
}

function CodeForm({ value, courses, onClose }: { value: PromoCode | null; courses: CourseLite[]; onClose: () => void }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const [form, setForm] = useState({
    code: value?.code ?? '', kind: value?.kind ?? 'pct' as PromoKind, value: value ? String(value.value) : '10', course_id: value?.course_id ?? '',
    max_uses: value?.max_uses ? String(value.max_uses) : '', starts_at: toLocalInput(value?.starts_at), ends_at: toLocalInput(value?.ends_at), label: value?.label ?? '',
  });
  const set = (patch: Partial<typeof form>) => setForm((f) => ({ ...f, ...patch }));
  const list = Number(courses.find((c) => c.id === form.course_id)?.price_azn ?? courses[0]?.price_azn ?? 14.99);
  const numeric = Number(form.value);
  const submit = async (event: FormEvent) => {
    event.preventDefault();
    try {
      await rpc('supermama_crm_promo_save_v1', { p: {
        id: value?.id, code: form.code, kind: form.kind, value: form.value, scope: 'course', course_id: form.course_id, max_uses: form.max_uses,
        starts_at: fromLocalInput(form.starts_at), ends_at: fromLocalInput(form.ends_at), label: form.label, is_active: value?.is_active ?? true,
      } });
      refresh(); onClose();
    } catch (e) { notice.fail(e); }
  };
  return (
    <form className="crm-card" style={{ marginBottom: 14 }} onSubmit={(e) => void submit(e)}>
      <div className="crm-between"><h2>{value ? `Kod: ${value.code}` : 'Yeni promo kod'}</h2><button type="button" className="crm-btn" onClick={onClose}>Bağla</button></div>
      {notice.view}
      <div className="crm-form">
        {!value && <label className="crm-field">Kod<input className="crm-input" required pattern="[A-Za-z0-9][A-Za-z0-9-]{2,31}" value={form.code}
          onChange={(e) => set({ code: e.target.value.toUpperCase().replace(/[^A-Z0-9-]/g, '') })} placeholder="MAMA10" /></label>}
        {!value && (
          <label className="crm-field">Növ
            <select className="crm-select" value={form.kind} onChange={(e) => set({ kind: e.target.value as PromoKind })}>
              {Object.entries(KIND_LABEL).map(([k, label]) => <option key={k} value={k}>{label}</option>)}
            </select>
          </label>
        )}
        <label className="crm-field">{form.kind === 'pct' ? 'Faiz (%)' : form.kind === 'fixed' ? 'Endirim (₼)' : 'Yekun qiymət (₼)'}
          <input className="crm-input" type="number" required min={0} max={form.kind === 'pct' ? 100 : 1000} step="0.01" value={form.value} onChange={(e) => set({ value: e.target.value })} />
        </label>
        <label className="crm-field">Kurs
          <select className="crm-select" value={form.course_id} onChange={(e) => set({ course_id: e.target.value })}>
            <option value="">Bütün kurslar</option>{courses.map((c) => <option key={c.id} value={c.id}>{c.title.az}</option>)}
          </select>
        </label>
        <label className="crm-field">Limit (dəfə)<input className="crm-input" type="number" min={1} value={form.max_uses} onChange={(e) => set({ max_uses: e.target.value })} placeholder="limitsiz" /></label>
        <label className="crm-field">Başlayır<input className="crm-input" type="datetime-local" value={form.starts_at} onChange={(e) => set({ starts_at: e.target.value })} /></label>
        <label className="crm-field">Bitir<input className="crm-input" type="datetime-local" value={form.ends_at} onChange={(e) => set({ ends_at: e.target.value })} /></label>
        <label className="crm-field">Qeyd<input className="crm-input" maxLength={80} value={form.label} onChange={(e) => set({ label: e.target.value })} placeholder="məs. Instagram, studiya" /></label>
      </div>
      <p style={{ marginTop: 10 }}>Önizləmə: <s className="crm-muted">{azn(list)}</s> → <b>{azn(promoPrice(form.kind, numeric, list))}</b> (endirim {azn(promoDiscount(form.kind, numeric, list))})</p>
      <button className="crm-btn primary" type="submit">Yadda saxla</button>
    </form>
  );
}

function Pushes({ pushes }: { pushes: PushRequest[] }) {
  const { me } = useCrm();
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const [form, setForm] = useState({ title: '', body: '', stages: ['bump', 'mommy'] as string[], baku_only: false, target: 'hub', send_after: '' });
  const enabled = me.flags.push_campaigns === true;
  const submit = async (event: FormEvent) => {
    event.preventDefault();
    try {
      await rpc('supermama_crm_push_request_v1', { p: { title: form.title, body: form.body, target: form.target, send_after: fromLocalInput(form.send_after),
        audience: { stages: form.stages, baku_only: form.baku_only } } });
      setForm((f) => ({ ...f, title: '', body: '' })); refresh(); notice.ok('Sorğu göndərildi. Anacan komandası baxacaq.');
    } catch (e) { notice.fail(e); }
  };
  return (
    <>
      <form className="crm-card" style={{ marginBottom: 14 }} onSubmit={(e) => void submit(e)}>
        <h2>Yeni push sorğusu</h2>
        <p className="crm-muted">Push-u Anacan komandası yoxlayır və özü göndərir. Tibbi iddia, qorxu yaradan və ya süni qida ilə bağlı mətn qəbul olunmur.</p>
        {!enabled && <div className="crm-msg err">Push kampaniyaları hələ açılmayıb.</div>}
        {notice.view}
        <div className="crm-form">
          <label className="crm-field">Başlıq ({form.title.length}/60)<input className="crm-input" required minLength={2} maxLength={60} value={form.title} onChange={(e) => setForm({ ...form, title: e.target.value })} /></label>
          <label className="crm-field">Hara açılsın
            <select className="crm-select" value={form.target} onChange={(e) => setForm({ ...form, target: e.target.value })}>
              {Object.entries(TARGET_LABEL).map(([k, label]) => <option key={k} value={k}>{label}</option>)}
            </select>
          </label>
          <label className="crm-field">Ən tez göndərmə vaxtı<input className="crm-input" type="datetime-local" value={form.send_after} onChange={(e) => setForm({ ...form, send_after: e.target.value })} /></label>
        </div>
        <label className="crm-field" style={{ marginTop: 10 }}>Mətn ({form.body.length}/180)<textarea className="crm-textarea" required minLength={2} maxLength={180} value={form.body} onChange={(e) => setForm({ ...form, body: e.target.value })} /></label>
        <div className="crm-row" style={{ marginTop: 10 }}>
          {Object.entries(STAGE_LABEL).map(([id, label]) => (
            <label key={id} className="crm-row" style={{ gap: 4 }}>
              <input type="checkbox" checked={form.stages.includes(id)} onChange={(e) => setForm({ ...form, stages: e.target.checked ? [...form.stages, id] : form.stages.filter((s) => s !== id) })} />{label}
            </label>
          ))}
          <label className="crm-row" style={{ gap: 4 }}><input type="checkbox" checked={form.baku_only} onChange={(e) => setForm({ ...form, baku_only: e.target.checked })} />Yalnız Bakı</label>
        </div>
        <button className="crm-btn primary" style={{ marginTop: 10 }} type="submit" disabled={!enabled || !form.stages.length}>Təsdiqə göndər</button>
      </form>
      <div className="crm-card crm-list">
        {pushes.map((p) => (
          <div key={p.id} className="crm-item" style={{ flexWrap: 'wrap' }}>
            <div style={{ flex: 1, minWidth: 220 }}>
              <b>{p.title}</b><div>{p.body}</div>
              <div className="crm-muted">{(p.audience.stages ?? []).map((s) => STAGE_LABEL[s] ?? s).join(', ')}{p.audience.baku_only ? ' · Bakı' : ''} · {TARGET_LABEL[p.target] ?? p.target} · {dt(p.created_at)}</div>
              {p.review_note && <div className="crm-muted">Anacan: {p.review_note}</div>}
            </div>
            <span className={`crm-tag ${REVIEW[p.status]?.[1] ?? ''}`}>{REVIEW[p.status]?.[0] ?? p.status}</span>
            {p.status === 'pending' && <button className="crm-btn" onClick={async () => {
              try { await rpc('supermama_crm_push_withdraw_v1', { p_id: p.id }); refresh(); } catch (e) { notice.fail(e); }
            }}>Geri götür</button>}
          </div>
        ))}
        {!pushes.length && <p className="crm-muted">Hələ sorğu yoxdur.</p>}
      </div>
    </>
  );
}

function Banners({ banners, courses }: { banners: Banner[]; courses: CourseLite[] }) {
  const [editing, setEditing] = useState<Banner | 'new' | null>(null);
  return (
    <>
      <div className="crm-between" style={{ marginBottom: 12 }}>
        <p className="crm-muted" style={{ margin: 0 }}>Banner Supermama səhifəsində görünür. Hər dəyişiklikdən sonra Anacan yenidən təsdiqləyir.</p>
        <button className="crm-btn primary" onClick={() => setEditing('new')}><Plus size={15} />Yeni banner</button>
      </div>
      {editing && <BannerForm value={editing === 'new' ? null : editing} courses={courses} onClose={() => setEditing(null)} />}
      <div className="crm-grid">
        {banners.map((b) => (
          <div key={b.id} className="crm-card">
            {b.image_url && <img src={b.image_url} alt="" style={{ width: '100%', aspectRatio: '2/1', objectFit: 'cover', borderRadius: 10 }} />}
            <h2>{b.title.az}</h2>
            <p className="crm-muted">{b.subtitle.az}</p>
            <div className="crm-row">
              <span className={`crm-tag ${REVIEW[b.status]?.[1] ?? ''}`}>{REVIEW[b.status]?.[0] ?? b.status}</span>
              <span className="crm-tag">{b.is_active ? 'aktiv' : 'söndürülüb'}</span>
              <button className="crm-btn" onClick={() => setEditing(b)}>Dəyiş</button>
            </div>
          </div>
        ))}
        {!banners.length && <p className="crm-muted">Hələ banner yoxdur.</p>}
      </div>
    </>
  );
}

function BannerForm({ value, courses, onClose }: { value: Banner | null; courses: CourseLite[]; onClose: () => void }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const [title, setTitle] = useState<I18n>(value?.title ?? {});
  const [subtitle, setSubtitle] = useState<I18n>(value?.subtitle ?? {});
  const [cta, setCta] = useState<I18n>(value?.cta ?? {});
  const [image, setImage] = useState<string | null>(value?.image_url ?? null);
  const [target, setTarget] = useState(value?.target ?? 'hub');
  const [course, setCourse] = useState(value?.course_id ?? '');
  const [active, setActive] = useState(value?.is_active ?? true);
  const [startsAt, setStartsAt] = useState(toLocalInput(value?.starts_at));
  const [endsAt, setEndsAt] = useState(toLocalInput(value?.ends_at));
  const submit = async (event: FormEvent) => {
    event.preventDefault();
    try {
      await rpc('supermama_crm_banner_save_v1', { p: { id: value?.id, title, subtitle, cta, image_url: image ?? '', target, course_id: target === 'course' ? course : '',
        is_active: active, starts_at: fromLocalInput(startsAt), ends_at: fromLocalInput(endsAt) } });
      refresh(); onClose();
    } catch (e) { notice.fail(e); }
  };
  return (
    <form className="crm-card" style={{ marginBottom: 14 }} onSubmit={(e) => void submit(e)}>
      <div className="crm-between"><h2>{value ? 'Banneri dəyiş' : 'Yeni banner'}</h2><button type="button" className="crm-btn" onClick={onClose}>Bağla</button></div>
      {notice.view}
      <I18nField label="Başlıq" value={title} onChange={setTitle} max={80} />
      <I18nField label="Alt mətn" value={subtitle} onChange={setSubtitle} max={140} />
      <I18nField label="Düymə" value={cta} onChange={setCta} max={30} />
      <div className="crm-form">
        <label className="crm-field">Hara açılsın
          <select className="crm-select" value={target} onChange={(e) => setTarget(e.target.value)}>
            {Object.entries(TARGET_LABEL).map(([k, label]) => <option key={k} value={k}>{label}</option>)}
          </select>
        </label>
        {target === 'course' && (
          <label className="crm-field">Kurs
            <select className="crm-select" required value={course} onChange={(e) => setCourse(e.target.value)}>
              <option value="">—</option>{courses.map((c) => <option key={c.id} value={c.id}>{c.title.az}</option>)}
            </select>
          </label>
        )}
        <label className="crm-field">Başlayır<input className="crm-input" type="datetime-local" value={startsAt} onChange={(e) => setStartsAt(e.target.value)} /></label>
        <label className="crm-field">Bitir<input className="crm-input" type="datetime-local" value={endsAt} onChange={(e) => setEndsAt(e.target.value)} /></label>
        <label className="crm-row" style={{ gap: 4 }}><input type="checkbox" checked={active} onChange={(e) => setActive(e.target.checked)} />Aktiv</label>
      </div>
      <ImagePicker kind="banner" value={image} onChange={setImage} />
      <button className="crm-btn primary" style={{ marginTop: 10 }} type="submit">Təsdiqə göndər</button>
    </form>
  );
}
