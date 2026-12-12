import { useMemo, useState, type FormEvent } from 'react';
import { Plus } from 'lucide-react';
import type { CrmSection } from './access';
import {
  ContactButtons, dt, fromLocalInput, SOURCE_LABEL, STAGES, TIME_LABEL, toLocalInput, useCrmQuery, useCrmRefresh, useCrmRpc, useNotice,
  type Lead, type Stage,
} from './shared';

type View = 'kanban' | 'table' | 'clients';
interface Client { key: string; name: string; phone: string | null; sources: string[]; requests: number; bookings: number; attended: number; paid: boolean; first_at: string; last_at: string }
interface TeamLite { services: Array<{ id: string; title: { az?: string }; is_active: boolean }>; staff: Array<{ id: string; display_name: string | null; email: string | null }> }

const STAGE_TAG: Record<Stage, string> = { new: 'amber', contacted: 'blue', scheduled: 'blue', paid: 'green', lost: 'red' };

export default function Clients(_props: { onOpen: (section: CrmSection) => void }) {
  const [view, setView] = useState<View>('kanban');
  const [query, setQuery] = useState('');
  const [adding, setAdding] = useState(false);
  const [open, setOpen] = useState<Lead | null>(null);
  const leads = useCrmQuery<Lead[]>('supermama_crm_leads_v1');
  const team = useCrmQuery<TeamLite>('supermama_crm_team_v1');
  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return (leads.data ?? []).filter((l) => !q || l.name.toLowerCase().includes(q) || (l.phone ?? '').replace(/\D/g, '').includes(q.replace(/\D/g, '') || '\u0000'));
  }, [leads.data, query]);

  return (
    <>
      <div className="crm-head">
        <h1>Müştərilər</h1>
        <div className="crm-row">
          <input className="crm-input" style={{ width: 220 }} placeholder="Ad və ya telefon" value={query} onChange={(e) => setQuery(e.target.value)} />
          <button className="crm-btn primary" onClick={() => setAdding(true)}><Plus size={15} />Yeni müraciət</button>
        </div>
      </div>
      <div className="crm-tabs">
        {(['kanban', 'table', 'clients'] as View[]).map((v) => (
          <button key={v} className={`crm-tab ${view === v ? 'on' : ''}`} onClick={() => setView(v)}>
            {v === 'kanban' ? 'Lövhə' : v === 'table' ? 'Cədvəl' : 'Müştəri bazası'}
          </button>
        ))}
      </div>
      {adding && <LeadForm team={team.data} onClose={() => setAdding(false)} />}
      {open && <LeadForm team={team.data} lead={open} onClose={() => setOpen(null)} />}
      {leads.isError && <div className="crm-msg err">Yüklənmədi.</div>}
      {view === 'kanban' && <Kanban leads={filtered} onOpen={setOpen} />}
      {view === 'table' && <LeadTable leads={filtered} onOpen={setOpen} />}
      {view === 'clients' && <ClientBase query={query} />}
    </>
  );
}

function NextButton({ lead }: { lead: Lead }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const stage = STAGES.find((s) => s.id === lead.stage);
  const [busy, setBusy] = useState(false);
  if (!stage?.next) return null;
  return (
    <>
      <button className="crm-btn primary" disabled={busy} onClick={async () => {
        setBusy(true);
        try { await rpc('supermama_crm_lead_next_v1', { p_lead: lead.id }); refresh(); } catch (e) { notice.fail(e); } finally { setBusy(false); }
      }}>{stage.next} →</button>
      {notice.view}
    </>
  );
}

function Kanban({ leads, onOpen }: { leads: Lead[]; onOpen: (lead: Lead) => void }) {
  return (
    <div className="crm-kanban">
      {STAGES.map((stage) => {
        const items = leads.filter((l) => l.stage === stage.id);
        return (
          <div key={stage.id} className="crm-col">
            <h3>{stage.label}<span className="crm-tag">{items.length}</span></h3>
            {items.map((l) => (
              <div key={l.id} className="crm-lead">
                <div className="crm-between">
                  <button className="crm-btn" style={{ border: 0, padding: 0, height: 'auto', background: 'none' }} onClick={() => onOpen(l)}><b>{l.name}</b></button>
                  <span className="crm-tag">{SOURCE_LABEL[l.source] ?? l.source}</span>
                </div>
                {l.service && <span className="crm-muted">{l.service}</span>}
                {l.stage_note && <span className="crm-muted">{l.stage_note}</span>}
                {l.message && <span className="crm-muted" style={{ whiteSpace: 'pre-wrap' }}>{l.message.slice(0, 140)}</span>}
                <span className="crm-muted">{dt(l.created_at)}{l.preferred_time ? ` · ${TIME_LABEL[l.preferred_time] ?? ''}` : ''}{l.contact_pref === 'whatsapp' ? ' · WhatsApp' : ''}</span>
                {l.lost_reason && <span className="crm-tag red">{l.lost_reason}</span>}
                <ContactButtons phone={l.phone} name={l.name} />
                <NextButton lead={l} />
              </div>
            ))}
          </div>
        );
      })}
    </div>
  );
}

function LeadTable({ leads, onOpen }: { leads: Lead[]; onOpen: (lead: Lead) => void }) {
  return (
    <div className="crm-card crm-scroll">
      <table className="crm-table">
        <thead><tr><th>Ad</th><th>Telefon</th><th>Mənbə</th><th>Xidmət</th><th>Mərhələ</th><th>Məsul</th><th>Növbəti addım</th><th>Tarix</th><th /></tr></thead>
        <tbody>
          {leads.map((l) => (
            <tr key={l.id}>
              <td><button className="crm-btn" style={{ border: 0, padding: 0, height: 'auto', background: 'none' }} onClick={() => onOpen(l)}>{l.name}</button></td>
              <td>{l.phone ?? '—'}</td>
              <td>{SOURCE_LABEL[l.source] ?? l.source}</td>
              <td>{l.service ?? '—'}</td>
              <td><span className={`crm-tag ${STAGE_TAG[l.stage]}`}>{STAGES.find((s) => s.id === l.stage)?.label}</span></td>
              <td>{l.owner || '—'}</td>
              <td>{dt(l.next_step_at)}</td>
              <td>{dt(l.created_at)}</td>
              <td><div className="crm-row"><ContactButtons phone={l.phone} name={l.name} /><NextButton lead={l} /></div></td>
            </tr>
          ))}
          {!leads.length && <tr><td colSpan={9} className="crm-muted">Müraciət yoxdur.</td></tr>}
        </tbody>
      </table>
    </div>
  );
}

function ClientBase({ query }: { query: string }) {
  const clients = useCrmQuery<Client[]>('supermama_crm_clients_v1');
  const q = query.trim().toLowerCase();
  const rows = (clients.data ?? []).filter((c) => !q || c.name.toLowerCase().includes(q) || (c.phone ?? '').includes(q));
  return (
    <div className="crm-card crm-scroll">
      <p className="crm-muted">Yalnız müraciət edən və ya dərsə yazılan, əlaqəyə razılıq vermiş insanlar. Video alanlar və sual verənlər anonim qalır.</p>
      <table className="crm-table">
        <thead><tr><th>Ad</th><th>Telefon</th><th>Mənbə</th><th>Müraciət</th><th>Yazılış</th><th>Gəlib</th><th>Ödəyib</th><th>Son əlaqə</th><th /></tr></thead>
        <tbody>
          {rows.map((c) => (
            <tr key={c.key}>
              <td>{c.name}</td><td>{c.phone ?? '—'}</td>
              <td>{c.sources.map((s) => SOURCE_LABEL[s] ?? (s === 'crm' ? 'CRM' : s)).join(', ')}</td>
              <td>{c.requests}</td><td>{c.bookings}</td><td>{c.attended}</td>
              <td>{c.paid ? <span className="crm-tag green">bəli</span> : '—'}</td>
              <td>{dt(c.last_at)}</td>
              <td><ContactButtons phone={c.phone} name={c.name} /></td>
            </tr>
          ))}
          {!rows.length && <tr><td colSpan={9} className="crm-muted">Hələ müştəri yoxdur.</td></tr>}
        </tbody>
      </table>
    </div>
  );
}

const MANUAL_SOURCES = ['call', 'whatsapp', 'instagram', 'walk_in', 'other'] as const;

function LeadForm({ lead, team, onClose }: { lead?: Lead; team?: TeamLite; onClose: () => void }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const editableContact = !lead || !['app', 'widget'].includes(lead.source);
  const [form, setForm] = useState({
    name: lead?.name ?? '', phone: lead?.phone ?? '', source: lead?.source ?? 'call', service_id: lead?.service_id ?? '',
    stage: lead?.stage ?? 'new', owner_staff_id: lead?.owner_staff_id ?? '', next_step_at: toLocalInput(lead?.next_step_at),
    notes: lead?.notes ?? '', lost_reason: lead?.lost_reason ?? '', message: '', contact_pref: lead?.contact_pref ?? 'call',
  });
  const set = (patch: Partial<typeof form>) => setForm((f) => ({ ...f, ...patch }));
  const submit = async (event: FormEvent) => {
    event.preventDefault();
    const payload: Record<string, unknown> = {
      stage: form.stage, service_id: form.service_id, owner_staff_id: form.owner_staff_id, next_step_at: fromLocalInput(form.next_step_at),
      notes: form.notes, lost_reason: form.lost_reason,
    };
    if (lead) payload.id = lead.id;
    if (editableContact) Object.assign(payload, { name: form.name, phone: form.phone });
    if (!lead) Object.assign(payload, { source: form.source, message: form.message, contact_pref: form.contact_pref });
    try { await rpc('supermama_crm_lead_save_v1', { p: payload }); refresh(); onClose(); } catch (e) { notice.fail(e); }
  };
  return (
    <form className="crm-card" style={{ marginBottom: 14 }} onSubmit={(e) => void submit(e)}>
      <div className="crm-between"><h2>{lead ? lead.name : 'Yeni müraciət'}</h2><button type="button" className="crm-btn" onClick={onClose}>Bağla</button></div>
      {notice.view}
      {lead && (
        <p className="crm-muted">
          {SOURCE_LABEL[lead.source]} · {dt(lead.created_at)}{lead.stage_note ? ` · ${lead.stage_note}` : ''}
          {lead.message ? <><br />“{lead.message}”</> : null}
          {!editableContact && <><br />Tətbiqdən və saytdan gələn əlaqə məlumatı dəyişdirilmir.</>}
        </p>
      )}
      <div className="crm-form">
        <label className="crm-field">Ad<input className="crm-input" required maxLength={80} disabled={!editableContact} value={form.name} onChange={(e) => set({ name: e.target.value })} /></label>
        <label className="crm-field">Telefon<input className="crm-input" inputMode="tel" disabled={!editableContact} placeholder="+994 50 000 00 00" value={form.phone} onChange={(e) => set({ phone: e.target.value })} /></label>
        {!lead && (
          <label className="crm-field">Mənbə
            <select className="crm-select" value={form.source} onChange={(e) => set({ source: e.target.value })}>
              {MANUAL_SOURCES.map((s) => <option key={s} value={s}>{SOURCE_LABEL[s]}</option>)}
            </select>
          </label>
        )}
        {!lead && (
          <label className="crm-field">Əlaqə yolu
            <select className="crm-select" value={form.contact_pref} onChange={(e) => set({ contact_pref: e.target.value as 'call' | 'whatsapp' })}>
              <option value="call">Zəng</option><option value="whatsapp">WhatsApp</option>
            </select>
          </label>
        )}
        <label className="crm-field">Xidmət
          <select className="crm-select" value={form.service_id} onChange={(e) => set({ service_id: e.target.value })}>
            <option value="">—</option>
            {(team?.services ?? []).map((s) => <option key={s.id} value={s.id}>{s.title.az}</option>)}
          </select>
        </label>
        <label className="crm-field">Mərhələ
          <select className="crm-select" value={form.stage} onChange={(e) => set({ stage: e.target.value as Stage })}>
            {STAGES.map((s) => <option key={s.id} value={s.id}>{s.label}</option>)}
          </select>
        </label>
        <label className="crm-field">Məsul
          <select className="crm-select" value={form.owner_staff_id} onChange={(e) => set({ owner_staff_id: e.target.value })}>
            <option value="">—</option>
            {(team?.staff ?? []).map((s) => <option key={s.id} value={s.id}>{s.display_name || s.email}</option>)}
          </select>
        </label>
        <label className="crm-field">Növbəti addım<input className="crm-input" type="datetime-local" value={form.next_step_at} onChange={(e) => set({ next_step_at: e.target.value })} /></label>
        {form.stage === 'lost' && <label className="crm-field">Səbəb<input className="crm-input" maxLength={200} value={form.lost_reason} onChange={(e) => set({ lost_reason: e.target.value })} /></label>}
      </div>
      {!lead && <label className="crm-field" style={{ marginTop: 10 }}>Müraciət<textarea className="crm-textarea" maxLength={1000} value={form.message} onChange={(e) => set({ message: e.target.value })} /></label>}
      <label className="crm-field" style={{ marginTop: 10 }}>Daxili qeyd<textarea className="crm-textarea" maxLength={4000} value={form.notes} onChange={(e) => set({ notes: e.target.value })} /></label>
      <div className="crm-row" style={{ marginTop: 10 }}>
        <button className="crm-btn primary" type="submit">Yadda saxla</button>
        {lead && <ContactButtons phone={lead.phone} name={lead.name} />}
      </div>
    </form>
  );
}
