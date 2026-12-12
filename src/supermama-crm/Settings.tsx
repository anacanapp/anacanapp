import { useState, type FormEvent } from 'react';
import type { CrmSection } from './access';
import { dt, useCrm, useCrmQuery, useCrmRefresh, useCrmRpc, useNotice } from './shared';

interface StaffRow { id: string; role: string; display_name: string | null; email: string | null; created_at: string }

const WEEK_DAYS: Array<{ id: string; label: string }> = [
  { id: 'mon', label: 'Bazar ertəsi' }, { id: 'tue', label: 'Çərşənbə axşamı' }, { id: 'wed', label: 'Çərşənbə' }, { id: 'thu', label: 'Cümə axşamı' },
  { id: 'fri', label: 'Cümə' }, { id: 'sat', label: 'Şənbə' }, { id: 'sun', label: 'Bazar' },
];
const ROLE_LABEL: Record<string, string> = { owner: 'Sahib', manager: 'Menecer', trainer: 'Təlimçi' };
const EMBED_ORIGIN = 'https://super.anacan.az';

export default function Settings(_props: { onOpen: (section: CrmSection) => void }) {
  const { me } = useCrm();
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const team = useCrmQuery<{ staff: StaffRow[] }>('supermama_crm_team_v1');
  const canOrigins = me.role === 'owner' || me.role === 'admin';
  const p = me.partner;
  const [form, setForm] = useState({
    phone: p.phone ?? '', whatsapp: p.whatsapp ?? '', address: p.address ?? '', instagram: p.instagram ?? '', sla_minutes: String(p.sla_minutes),
    hours: { ...p.working_hours } as Record<string, string>, origins: (p.website_origins ?? []).join('\n'),
  });
  const submit = async (event: FormEvent) => {
    event.preventDefault();
    const payload: Record<string, unknown> = {
      phone: form.phone, whatsapp: form.whatsapp, address: form.address, instagram: form.instagram, sla_minutes: form.sla_minutes,
      working_hours: Object.fromEntries(Object.entries(form.hours).map(([k, v]) => [k, v.trim()]).filter(([, v]) => v)),
    };
    if (canOrigins) payload.website_origins = form.origins.split(/\s+/).filter(Boolean);
    try { await rpc('supermama_crm_settings_save_v1', { p: payload }); refresh(); notice.ok('Yadda saxlanıldı.'); } catch (e) { notice.fail(e); }
  };
  const embed = `<script src="${EMBED_ORIGIN}/widget/embed.js" async></script>\n<div data-supermama-form></div>`;

  return (
    <>
      <div className="crm-head"><h1>Parametrlər</h1></div>
      <form className="crm-card" style={{ marginBottom: 14 }} onSubmit={(e) => void submit(e)}>
        <h2>{p.name}: əlaqə və iş saatları</h2>
        {notice.view}
        <div className="crm-form">
          <label className="crm-field">Telefon<input className="crm-input" inputMode="tel" value={form.phone} onChange={(e) => setForm({ ...form, phone: e.target.value })} /></label>
          <label className="crm-field">WhatsApp<input className="crm-input" inputMode="tel" value={form.whatsapp} onChange={(e) => setForm({ ...form, whatsapp: e.target.value })} /></label>
          <label className="crm-field">Instagram<input className="crm-input" value={form.instagram} onChange={(e) => setForm({ ...form, instagram: e.target.value })} placeholder="supermama.az" /></label>
          <label className="crm-field">Cavab hədəfi (dəqiqə)<input className="crm-input" type="number" min={5} max={2880} value={form.sla_minutes} onChange={(e) => setForm({ ...form, sla_minutes: e.target.value })} /></label>
        </div>
        <label className="crm-field" style={{ marginTop: 10 }}>Ünvan<input className="crm-input" maxLength={300} value={form.address} onChange={(e) => setForm({ ...form, address: e.target.value })} /></label>
        <div className="crm-form" style={{ marginTop: 10 }}>
          {WEEK_DAYS.map((d) => (
            <label key={d.id} className="crm-field">{d.label}
              <input className="crm-input" maxLength={40} placeholder="09:00–20:00 və ya boş" value={form.hours[d.id] ?? ''}
                onChange={(e) => setForm({ ...form, hours: { ...form.hours, [d.id]: e.target.value } })} />
            </label>
          ))}
        </div>
        <label className="crm-field" style={{ marginTop: 10 }}>Formun yerləşdiriləcəyi saytlar (hər sətirdə biri, https://domen.az){!canOrigins && ' · yalnız sahib dəyişir'}
          <textarea className="crm-textarea" disabled={!canOrigins} value={form.origins} onChange={(e) => setForm({ ...form, origins: e.target.value })} placeholder="https://supermama.az" />
        </label>
        <button className="crm-btn primary" style={{ marginTop: 10 }} type="submit">Yadda saxla</button>
      </form>

      <div className="crm-card" style={{ marginBottom: 14 }}>
        <h2>Sayt üçün müraciət formu</h2>
        {me.flags.website_widget !== true && <div className="crm-msg err">Forma hələ Anacan tərəfindən açılmayıb. Kodu indi yerləşdirə bilərsiniz, açılanda işləyəcək.</div>}
        <p className="crm-muted">Bu kodu saytınızda formun görünəcəyi yerə qoyun. Gələn müraciətlər “Müştərilər” bölməsinə “Sayt” mənbəyi ilə düşür.</p>
        <pre style={{ background: 'var(--c-bg)', padding: 12, borderRadius: 9, overflowX: 'auto', fontSize: 12.5 }}>{embed}</pre>
        <button className="crm-btn" onClick={() => void navigator.clipboard?.writeText(embed).then(() => notice.ok('Kopyalandı.'))}>Kodu kopyala</button>
      </div>

      <div className="crm-card">
        <h2>Komanda üzvləri</h2>
        <p className="crm-muted">Yeni üzvü Anacan administratoru əlavə edir: onun Anacan hesabının e-poçtunu və rolunu Anacan komandasına göndərin.</p>
        <table className="crm-table">
          <thead><tr><th>Ad</th><th>E-poçt</th><th>Rol</th><th>Əlavə olunub</th></tr></thead>
          <tbody>
            {(team.data?.staff ?? []).map((s) => (
              <tr key={s.id}><td>{s.display_name ?? '—'}</td><td>{s.email ?? '—'}</td><td>{ROLE_LABEL[s.role] ?? s.role}</td><td>{dt(s.created_at, false)}</td></tr>
            ))}
          </tbody>
        </table>
        <p className="crm-muted">Sahib: hər şey, qiymət və sayt ünvanları daxil. Menecer: müştərilər, təqvim, satış, tanıtım, komanda. Təlimçi: bu gün, təqvim (iştirak), suallar.</p>
      </div>
    </>
  );
}
