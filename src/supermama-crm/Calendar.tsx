import { useMemo, useState, type FormEvent } from 'react';
import { CalendarX2, ChevronLeft, ChevronRight, Clock, MapPin, Plus, Tag, User, Users, X } from 'lucide-react';
import type { CrmSection } from './access';
import { azn, EmptyState, isManager, Needed, PageHeader, Sheet, toLocalInput, useCrm, useCrmQuery, useCrmRefresh, useCrmRpc, useNotice } from './shared';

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
      <PageHeader title="Təqvim">
        <div className="crm-weeknav">
          <button className="crm-btn icon" aria-label="Əvvəlki həftə" title="Əvvəlki həftə" onClick={() => setOffset((o) => o - 1)}><ChevronLeft size={16} /></button>
          <b>{start.toLocaleDateString('az-Latn-AZ', { day: 'numeric', month: 'short' })} – {new Date(end.getTime() - DAY).toLocaleDateString('az-Latn-AZ', { day: 'numeric', month: 'short' })}</b>
          <button className="crm-btn icon" aria-label="Növbəti həftə" title="Növbəti həftə" onClick={() => setOffset((o) => o + 1)}><ChevronRight size={16} /></button>
        </div>
        {offset !== 0 && <button className="crm-btn ghost" onClick={() => setOffset(0)}>Bu həftə</button>}
        {manager && <button className="crm-btn primary" onClick={() => setEditing('new')}><Plus size={16} />Dərs əlavə et</button>}
      </PageHeader>
      {editing && <ClassForm value={editing === 'new' ? null : editing} team={team.data} onClose={() => setEditing(null)} />}
      {classes.isError && <div className="crm-msg err">Yüklənmədi.</div>}
      <div className="crm-week">
        {days.map((day, index) => {
          const items = (classes.data ?? []).filter((c) => new Date(c.starts_at).toDateString() === day.toDateString());
          const isToday = day.toDateString() === new Date().toDateString();
          return (
            <div key={day.toISOString()} className={`crm-day ${isToday ? 'today' : ''} ${index >= 5 ? 'weekend' : ''}`}>
              <h4><span className="d">{day.getDate()}</span>{day.toLocaleDateString('az-Latn-AZ', { weekday: 'short' })}</h4>
              {items.map((c) => {
                const taken = c.bookings.filter((b) => b.status === 'booked' || b.status === 'attended').length;
                const wait = c.bookings.filter((b) => b.status === 'waitlist').length;
                return (
                  <button key={c.id} className={`crm-class ${c.status === 'cancelled' ? 'cancelled' : ''} ${openId === c.id ? 'on' : ''}`} aria-pressed={openId === c.id} onClick={() => setOpenId(c.id)}>
                    <span className="t">{new Date(c.starts_at).toLocaleTimeString('az-Latn-AZ', { hour: '2-digit', minute: '2-digit' })}{c.location === 'online' ? ' · onlayn' : ''}</span>
                    <b>{c.title}</b>
                    {c.expert && <span className="crm-muted" style={{ fontSize: 12 }}>{c.expert}</span>}
                    <span className="crm-row" style={{ gap: 4 }}><span className={`crm-tag ${taken >= c.capacity ? 'amber' : ''}`}><Users size={11} />{taken}/{c.capacity}</span>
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
    <Sheet title={value ? 'Dərsi dəyiş' : 'Yeni dərs'} onClose={onClose} onSubmit={(e) => void submit(e)}
      footer={<><button className="crm-btn primary" type="submit">Yadda saxla</button><button type="button" className="crm-btn ghost" onClick={onClose}>Bağla</button></>}>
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
        <label className="crm-field">Qiymət (₼)<input className="crm-input" type="number" min={0} step="0.01" placeholder="Razılaşdırılmalıdır" value={form.price} onChange={(e) => set({ price: e.target.value })} /></label>
        {!value && <label className="crm-field">Hər həftə təkrar (dəfə)<input className="crm-input" type="number" min={1} max={12} value={form.repeat} onChange={(e) => set({ repeat: e.target.value })} /></label>}
      </div>
      <label className="crm-field">Qeyd<textarea className="crm-textarea" maxLength={1000} value={form.notes} onChange={(e) => set({ notes: e.target.value })} /></label>
    </Sheet>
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
    <div className="crm-card flush" style={{ marginTop: 16 }}>
      <div className="crm-card-head" style={{ flexWrap: 'wrap' }}>
        <div style={{ minWidth: 0 }}>
          <h2>{value.title} · {new Date(value.starts_at).toLocaleString('az-Latn-AZ', { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })}</h2>
          <div className="crm-meta" style={{ marginTop: 6 }}>
            <span className="crm-row" style={{ gap: 4 }}><User size={13} />{value.expert ?? '—'}</span><span className="dot" />
            <span className="crm-row" style={{ gap: 4 }}><Clock size={13} />{value.duration_min} dəq</span><span className="dot" />
            <span className="crm-row" style={{ gap: 4 }}><MapPin size={13} />{value.location === 'online' ? 'onlayn' : 'studiyada'}</span><span className="dot" />
            <span className="crm-row" style={{ gap: 4 }}><Tag size={13} />{value.price_azn != null ? <span className="crm-num">{azn(value.price_azn)}</span> : <>qiymət: <Needed topic="qiymət" /></>}</span>
            {value.notes && <><span className="dot" /><span>{value.notes}</span></>}
            {value.status === 'cancelled' && <span className="crm-tag red">ləğv</span>}
          </div>
        </div>
        <div className="crm-row">
          {manager && <button className="crm-btn sm" onClick={onEdit}>Dəyiş</button>}
          {manager && value.status === 'scheduled' && (
            <button className="crm-btn sm danger" onClick={() => {
              if (window.confirm('Dərs ləğv edilsin? Yazılanlar varsa, dərs “ləğv” kimi qalır.')) void run(async () => { await rpc('supermama_crm_class_delete_v1', { p_id: value.id }); onClose(); });
            }}>Ləğv et</button>
          )}
          <button className="crm-btn ghost sm icon" aria-label="Bağla" title="Bağla" onClick={onClose}><X size={16} /></button>
        </div>
      </div>
      {notice.view && <div style={{ padding: '12px 20px 0' }}>{notice.view}</div>}
      <div className="crm-scroll" style={{ maxHeight: 'none' }}>
        <table className="crm-table">
          <thead><tr><th>Ad</th><th>Telefon</th><th>Status</th><th><span className="crm-sr">İştirak</span></th></tr></thead>
          <tbody>
            {value.bookings.map((b) => (
              <tr key={b.id}>
                <td style={{ fontWeight: 600 }}>{b.name}</td><td className="nowrap crm-num">{manager ? (b.phone ?? '—') : '•••'}</td>
                <td><span className={`crm-tag dot ${BOOKING_TAG[b.status]}`}>{BOOKING_LABEL[b.status]}</span></td>
                <td className="crm-actions-cell"><div className="crm-row">
                  <button className="crm-btn soft sm" onClick={() => void setStatus(b.id, 'attended')}>Gəldi</button>
                  <button className="crm-btn ghost sm" onClick={() => void setStatus(b.id, 'no_show')}>Gəlmədi</button>
                  <button className="crm-btn ghost sm danger" onClick={() => void setStatus(b.id, 'cancelled')}>Ləğv</button>
                </div></td>
              </tr>
            ))}
            {!value.bookings.length && <tr><td colSpan={4}><EmptyState icon={<CalendarX2 size={18} />}>Hələ yazılan yoxdur.</EmptyState></td></tr>}
          </tbody>
        </table>
      </div>
      {manager && value.status === 'scheduled' && (
        <form className="crm-row" style={{ padding: '14px 20px', borderTop: '1px solid var(--c-line)', background: '#fbfcfd' }} onSubmit={(e) => {
          e.preventDefault();
          void run(async () => { await rpc('supermama_crm_booking_save_v1', { p: { class_id: value.id, name, phone } }); setName(''); setPhone(''); });
        }}>
          <input className="crm-input" style={{ width: 200, flex: '1 1 160px' }} required maxLength={80} placeholder="Ad" aria-label="Ad" value={name} onChange={(e) => setName(e.target.value)} />
          <input className="crm-input" style={{ width: 200, flex: '1 1 160px' }} inputMode="tel" placeholder="Telefon" aria-label="Telefon" value={phone} onChange={(e) => setPhone(e.target.value)} />
          <button className="crm-btn primary" type="submit"><Plus size={15} />Zəng / studiyadan yaz</button>
        </form>
      )}
    </div>
  );
}
