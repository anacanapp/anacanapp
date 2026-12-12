import { useMemo, useState, type FormEvent } from 'react';
import { ChevronLeft, ChevronRight, Plus } from 'lucide-react';
import type { CrmSection } from './access';
import { azn, isManager, toLocalInput, useCrm, useCrmQuery, useCrmRefresh, useCrmRpc, useNotice } from './shared';

interface Booking { id: string; name: string; phone: string | null; status: 'booked' | 'waitlist' | 'attended' | 'no_show' | 'cancelled'; source: string; created_at: string }
interface CrmClass {
  id: string; service_id: string | null; expert_id: string | null; expert: string | null; title: string; starts_at: string; duration_min: number;
  capacity: number; location: 'studio' | 'online'; price_azn: number | null; status: 'scheduled' | 'cancelled'; notes: string | null; bookings: Booking[];
}
interface TeamLite { services: Array<{ id: string; title: { az?: string }; duration_min: number | null; price_azn: number | null }>; experts: Array<{ id: string; name: string; is_active: boolean }> }

const DAY = 86_400_000;
const BOOKING_LABEL: Record<Booking['status'], string> = { booked: 'Yazılıb', waitlist: 'Növbədə', attended: 'Gəldi', no_show: 'Gəlmədi', cancelled: 'Ləğv' };
const BOOKING_TAG: Record<Booking['status'], string> = { booked: 'blue', waitlist: 'amber', attended: 'green', no_show: 'red', cancelled: '' };

function weekStart(offset: number): Date {
  const now = new Date();
  const d = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const weekday = (d.getDay() + 6) % 7; // Monday first
  return new Date(d.getTime() - weekday * DAY + offset * 7 * DAY);
}

export default function Calendar(_props: { onOpen: (section: CrmSection) => void }) {
  const { me } = useCrm();
  const manager = isManager(me.role);
  const [offset, setOffset] = useState(0);
  const [editing, setEditing] = useState<CrmClass | 'new' | null>(null);
  const [openId, setOpenId] = useState<string | null>(null);
  const start = useMemo(() => weekStart(offset), [offset]);
  const end = new Date(start.getTime() + 7 * DAY);
  const classes = useCrmQuery<CrmClass[]>('supermama_crm_classes_v1', { p_from: start.toISOString(), p_to: end.toISOString() });
  const team = useCrmQuery<TeamLite>('supermama_crm_team_v1');
  const days = Array.from({ length: 7 }, (_, i) => new Date(start.getTime() + i * DAY));
  const opened = classes.data?.find((c) => c.id === openId) ?? null;

  return (
    <>
      <div className="crm-head">
        <h1>Təqvim</h1>
        <div className="crm-row">
          <button className="crm-btn" aria-label="Əvvəlki həftə" onClick={() => setOffset((o) => o - 1)}><ChevronLeft size={16} /></button>
          <b>{start.toLocaleDateString('az-Latn-AZ', { day: 'numeric', month: 'short' })} – {new Date(end.getTime() - DAY).toLocaleDateString('az-Latn-AZ', { day: 'numeric', month: 'short' })}</b>
          <button className="crm-btn" aria-label="Növbəti həftə" onClick={() => setOffset((o) => o + 1)}><ChevronRight size={16} /></button>
          {offset !== 0 && <button className="crm-btn" onClick={() => setOffset(0)}>Bu həftə</button>}
          {manager && <button className="crm-btn primary" onClick={() => setEditing('new')}><Plus size={15} />Dərs əlavə et</button>}
        </div>
      </div>
      {editing && <ClassForm value={editing === 'new' ? null : editing} team={team.data} onClose={() => setEditing(null)} />}
      {classes.isError && <div className="crm-msg err">Yüklənmədi.</div>}
      <div className="crm-week">
        {days.map((day) => {
          const items = (classes.data ?? []).filter((c) => new Date(c.starts_at).toDateString() === day.toDateString());
          return (
            <div key={day.toISOString()} className="crm-day">
              <h4>{day.toLocaleDateString('az-Latn-AZ', { weekday: 'short', day: 'numeric', month: 'short' })}</h4>
              {items.map((c) => {
                const taken = c.bookings.filter((b) => b.status === 'booked' || b.status === 'attended').length;
                const wait = c.bookings.filter((b) => b.status === 'waitlist').length;
                return (
                  <button key={c.id} className="crm-class" onClick={() => setOpenId(c.id)} style={{ opacity: c.status === 'cancelled' ? 0.5 : 1 }}>
                    <b>{new Date(c.starts_at).toLocaleTimeString('az-Latn-AZ', { hour: '2-digit', minute: '2-digit' })} {c.title}</b>
                    <span className="crm-muted">{c.expert ?? ''}{c.location === 'online' ? ' · onlayn' : ''}</span>
                    <span className="crm-row"><span className={`crm-tag ${taken >= c.capacity ? 'amber' : 'blue'}`}>{taken}/{c.capacity}</span>
                      {wait > 0 && <span className="crm-tag amber">növbə {wait}</span>}{c.status === 'cancelled' && <span className="crm-tag red">ləğv</span>}</span>
                  </button>
                );
              })}
            </div>
          );
        })}
      </div>
      {opened && <ClassDetail value={opened} manager={manager} onEdit={() => { setEditing(opened); setOpenId(null); }} onClose={() => setOpenId(null)} />}
    </>
  );
}

function ClassForm({ value, team, onClose }: { value: CrmClass | null; team?: TeamLite; onClose: () => void }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const [form, setForm] = useState({
    title: value?.title ?? '', service_id: value?.service_id ?? '', expert_id: value?.expert_id ?? '', starts_at: toLocalInput(value?.starts_at),
    duration_min: String(value?.duration_min ?? 60), capacity: String(value?.capacity ?? 10), location: value?.location ?? 'studio',
    price: value?.price_azn != null ? String(value.price_azn) : '', notes: value?.notes ?? '', repeat: '1',
  });
  const set = (patch: Partial<typeof form>) => setForm((f) => ({ ...f, ...patch }));
  const pickService = (id: string) => {
    const service = team?.services.find((s) => s.id === id);
    set({ service_id: id, title: form.title || service?.title.az || '', duration_min: service?.duration_min ? String(service.duration_min) : form.duration_min,
      price: form.price || (service?.price_azn != null ? String(service.price_azn) : '') });
  };
  const submit = async (event: FormEvent) => {
    event.preventDefault();
    const base = { ...form, id: value?.id, duration_min: Number(form.duration_min), capacity: Number(form.capacity) };
    const repeat = value ? 1 : Math.min(Math.max(Number(form.repeat) || 1, 1), 12);
    try {
      // Weekly repeats are separate classes, so each one can be moved or cancelled on its own.
      for (let week = 0; week < repeat; week += 1) {
        const startsAt = new Date(new Date(form.starts_at).getTime() + week * 7 * DAY).toISOString();
        await rpc('supermama_crm_class_save_v1', { p: { ...base, starts_at: startsAt } });
      }
      refresh(); onClose();
    } catch (e) { notice.fail(e); refresh(); }
  };
  return (
    <form className="crm-card" style={{ marginBottom: 14 }} onSubmit={(e) => void submit(e)}>
      <div className="crm-between"><h2>{value ? 'Dərsi dəyiş' : 'Yeni dərs'}</h2><button type="button" className="crm-btn" onClick={onClose}>Bağla</button></div>
      {notice.view}
      <div className="crm-form">
        <label className="crm-field">Xidmət
          <select className="crm-select" value={form.service_id} onChange={(e) => pickService(e.target.value)}>
            <option value="">—</option>{(team?.services ?? []).map((s) => <option key={s.id} value={s.id}>{s.title.az}</option>)}
          </select>
        </label>
        <label className="crm-field">Ad<input className="crm-input" required minLength={2} maxLength={120} value={form.title} onChange={(e) => set({ title: e.target.value })} /></label>
        <label className="crm-field">Mütəxəssis
          <select className="crm-select" value={form.expert_id} onChange={(e) => set({ expert_id: e.target.value })}>
            <option value="">—</option>{(team?.experts ?? []).filter((x) => x.is_active).map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
          </select>
        </label>
        <label className="crm-field">Başlayır<input className="crm-input" type="datetime-local" required value={form.starts_at} onChange={(e) => set({ starts_at: e.target.value })} /></label>
        <label className="crm-field">Müddət (dəq)<input className="crm-input" type="number" min={5} max={600} value={form.duration_min} onChange={(e) => set({ duration_min: e.target.value })} /></label>
        <label className="crm-field">Yer sayı<input className="crm-input" type="number" min={1} max={1000} value={form.capacity} onChange={(e) => set({ capacity: e.target.value })} /></label>
        <label className="crm-field">Format
          <select className="crm-select" value={form.location} onChange={(e) => set({ location: e.target.value as 'studio' | 'online' })}>
            <option value="studio">Studiyada</option><option value="online">Onlayn</option>
          </select>
        </label>
        <label className="crm-field">Qiymət (₼)<input className="crm-input" type="number" min={0} step="0.01" placeholder="{{NEEDED}}" value={form.price} onChange={(e) => set({ price: e.target.value })} /></label>
        {!value && <label className="crm-field">Hər həftə təkrar (dəfə)<input className="crm-input" type="number" min={1} max={12} value={form.repeat} onChange={(e) => set({ repeat: e.target.value })} /></label>}
      </div>
      <label className="crm-field" style={{ marginTop: 10 }}>Qeyd<textarea className="crm-textarea" maxLength={1000} value={form.notes} onChange={(e) => set({ notes: e.target.value })} /></label>
      <button className="crm-btn primary" style={{ marginTop: 10 }} type="submit">Yadda saxla</button>
    </form>
  );
}

function ClassDetail({ value, manager, onEdit, onClose }: { value: CrmClass; manager: boolean; onEdit: () => void; onClose: () => void }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const run = async (fn: () => Promise<unknown>) => { try { await fn(); refresh(); } catch (e) { notice.fail(e); } };
  const setStatus = (id: string, status: Booking['status']) => run(() => rpc('supermama_crm_booking_save_v1', { p: { id, status } }));
  return (
    <div className="crm-card" style={{ marginTop: 14 }}>
      <div className="crm-between">
        <h2>{value.title} · {new Date(value.starts_at).toLocaleString('az-Latn-AZ', { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })}</h2>
        <div className="crm-row">
          {manager && <button className="crm-btn" onClick={onEdit}>Dəyiş</button>}
          {manager && value.status === 'scheduled' && (
            <button className="crm-btn danger" onClick={() => {
              if (window.confirm('Dərs ləğv edilsin? Yazılanlar varsa, dərs “ləğv” kimi qalır.')) void run(async () => { await rpc('supermama_crm_class_delete_v1', { p_id: value.id }); onClose(); });
            }}>Ləğv et</button>
          )}
          <button className="crm-btn" onClick={onClose}>Bağla</button>
        </div>
      </div>
      {notice.view}
      <p className="crm-muted">{value.expert ?? '—'} · {value.duration_min} dəq · {value.location === 'online' ? 'onlayn' : 'studiyada'} · {value.price_azn != null ? azn(value.price_azn) : 'qiymət: {{NEEDED}}'}{value.notes ? ` · ${value.notes}` : ''}</p>
      <table className="crm-table">
        <thead><tr><th>Ad</th><th>Telefon</th><th>Status</th><th /></tr></thead>
        <tbody>
          {value.bookings.map((b) => (
            <tr key={b.id}>
              <td>{b.name}</td><td>{manager ? (b.phone ?? '—') : '•••'}</td>
              <td><span className={`crm-tag ${BOOKING_TAG[b.status]}`}>{BOOKING_LABEL[b.status]}</span></td>
              <td><div className="crm-row">
                <button className="crm-btn" onClick={() => void setStatus(b.id, 'attended')}>Gəldi</button>
                <button className="crm-btn" onClick={() => void setStatus(b.id, 'no_show')}>Gəlmədi</button>
                <button className="crm-btn danger" onClick={() => void setStatus(b.id, 'cancelled')}>Ləğv</button>
              </div></td>
            </tr>
          ))}
          {!value.bookings.length && <tr><td colSpan={4} className="crm-muted">Hələ yazılan yoxdur.</td></tr>}
        </tbody>
      </table>
      {manager && value.status === 'scheduled' && (
        <form className="crm-row" style={{ marginTop: 10 }} onSubmit={(e) => {
          e.preventDefault();
          void run(async () => { await rpc('supermama_crm_booking_save_v1', { p: { class_id: value.id, name, phone } }); setName(''); setPhone(''); });
        }}>
          <input className="crm-input" style={{ width: 180 }} required maxLength={80} placeholder="Ad" value={name} onChange={(e) => setName(e.target.value)} />
          <input className="crm-input" style={{ width: 180 }} inputMode="tel" placeholder="Telefon" value={phone} onChange={(e) => setPhone(e.target.value)} />
          <button className="crm-btn primary" type="submit">Zəng / studiyadan yaz</button>
        </form>
      )}
    </div>
  );
}
