import { useMemo, useState, type FormEvent } from 'react';
import { ArrowRight, Inbox, Plus, Search, Users } from 'lucide-react';
import type { CrmSection } from './access';
import {
  ContactButtons, dt, EmptyState, fromLocalInput, Initials, PageHeader, Sheet, SOURCE_LABEL, STAGES, TIME_LABEL, toLocalInput, useCrmQuery, useCrmRefresh,
  useCrmRpc, useNotice,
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
      <PageHeader title="Müştərilər" sub={leads.data ? `${leads.data.length} müraciət` : undefined}>
        <label className="crm-search"><Search size={16} /><span className="crm-sr">Axtar</span>
          <input className="crm-input" type="search" placeholder="Ad və ya telefon" value={query} onChange={(e) => setQuery(e.target.value)} /></label>
        <button className="crm-btn primary" onClick={() => setAdding(true)}><Plus size={16} />Yeni müraciət</button>
      </PageHeader>
      <div className="crm-tabs" role="tablist">
        {(['kanban', 'table', 'clients'] as View[]).map((v) => (
          <button key={v} role="tab" aria-selected={view === v} className={`crm-tab ${view === v ? 'on' : ''}`} onClick={() => setView(v)}>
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

function NextButton({ lead, small = false }: { lead: Lead; small?: boolean }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const stage = STAGES.find((s) => s.id === lead.stage);
  const [busy, setBusy] = useState(false);
  if (!stage?.next) return null;
  return (
    <>
      <button className={`crm-btn soft ${small ? 'sm' : ''}`} disabled={busy} onClick={async () => {
        setBusy(true);
        try { await rpc('supermama_crm_lead_next_v1', { p_lead: lead.id }); refresh(); } catch (e) { notice.fail(e); } finally { setBusy(false); }
      }}>{stage.next}<ArrowRight size={14} /></button>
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
          <section key={stage.id} className="crm-col" data-stage={stage.id} aria-label={stage.label}>
            <h3><span className="crm-stage-dot" aria-hidden />{stage.label}<span className="crm-tag">{items.length}</span></h3>
            {!items.length && <div className="crm-col-empty">Boşdur</div>}
            {items.map((l) => (
              <article key={l.id} className="crm-lead">
                <div className="crm-between" style={{ alignItems: 'flex-start' }}>
                  <button className="crm-btn link" style={{ textAlign: 'start', whiteSpace: 'normal' }} onClick={() => onOpen(l)}><b>{l.name}</b></button>
                  <span className="crm-tag outline">{SOURCE_LABEL[l.source] ?? l.source}</span>
                </div>
                {l.service && <span className="crm-tag blue" style={{ alignSelf: 'flex-start' }}>{l.service}</span>}
                {l.stage_note && <span className="crm-muted">{l.stage_note}</span>}
                {l.message && <span className="crm-lead-msg">{l.message.slice(0, 140)}</span>}
                <span className="crm-meta crm-num">{dt(l.created_at)}{l.preferred_time ? ` · ${TIME_LABEL[l.preferred_time] ?? ''}` : ''}{l.contact_pref === 'whatsapp' ? ' · WhatsApp' : ''}</span>
                {l.lost_reason && <span className="crm-tag red" style={{ alignSelf: 'flex-start', whiteSpace: 'normal', height: 'auto', minHeight: 22, padding: '3px 8px' }}>{l.lost_reason}</span>}
                {(l.phone || stage.next) && <div className="crm-lead-foot"><ContactButtons phone={l.phone} name={l.name} size="sm" /><NextButton lead={l} small /></div>}
              </article>
            ))}
          </section>
        );
      })}
    </div>
  );
}

function LeadTable({ leads, onOpen }: { leads: Lead[]; onOpen: (lead: Lead) => void }) {
  return (
    <div className="crm-card crm-scroll">
      <table className="crm-table">
        <thead><tr><th>Ad / Telefon</th><th>Mənbə</th><th>Xidmət</th><th>Mərhələ</th><th>Məsul</th><th>Növbəti addım</th><th>Tarix</th><th><span className="crm-sr">Əməliyyatlar</span></th></tr></thead>
        <tbody>
          {leads.map((l) => (
            <tr key={l.id}>
              <td><span className="crm-row" style={{ flexWrap: 'nowrap', gap: 10 }}><Initials name={l.name} small />
                <span style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-start', gap: 2 }}>
                  <button className="crm-btn link" style={{ fontWeight: 600 }} onClick={() => onOpen(l)}>{l.name}</button>
                  <span className="crm-muted crm-num nowrap">{l.phone ?? '—'}</span>
                </span></span></td>
              <td className="nowrap">{SOURCE_LABEL[l.source] ?? l.source}</td>
              <td style={{ minWidth: 130 }}>{l.service ?? '—'}</td>
              <td><span className={`crm-tag dot ${STAGE_TAG[l.stage]}`}>{STAGES.find((s) => s.id === l.stage)?.label}</span></td>
              <td>{l.owner || '—'}</td>
              <td className="nowrap">{dt(l.next_step_at)}</td>
              <td className="nowrap">{dt(l.created_at)}</td>
              <td className="crm-actions-cell"><div className="crm-row"><ContactButtons phone={l.phone} name={l.name} size="sm" /><NextButton lead={l} small /></div></td>
            </tr>
          ))}
          {!leads.length && <tr><td colSpan={8}><EmptyState icon={<Inbox size={18} />}>Müraciət yoxdur.</EmptyState></td></tr>}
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
        <thead><tr><th>Ad</th><th>Telefon</th><th>Mənbə</th><th className="num">Müraciət</th><th className="num">Yazılış</th><th className="num">Gəlib</th><th>Ödəyib</th><th>Son əlaqə</th><th><span className="crm-sr">Əlaqə</span></th></tr></thead>
        <tbody>
          {rows.map((c) => (
            <tr key={c.key}>
              <td><span className="crm-row" style={{ flexWrap: 'nowrap', gap: 10, fontWeight: 600 }}><Initials name={c.name} small />{c.name}</span></td>
              <td className="nowrap crm-num">{c.phone ?? '—'}</td>
              <td>{c.sources.map((s) => SOURCE_LABEL[s] ?? (s === 'crm' ? 'CRM' : s)).join(', ')}</td>
              <td className="num">{c.requests}</td><td className="num">{c.bookings}</td><td className="num">{c.attended}</td>
              <td>{c.paid ? <span className="crm-tag green dot">bəli</span> : <span className="crm-muted">—</span>}</td>
              <td className="nowrap">{dt(c.last_at)}</td>
              <td className="crm-actions-cell"><div className="crm-row"><ContactButtons phone={c.phone} name={c.name} size="sm" /></div></td>
            </tr>
          ))}
          {!rows.length && <tr><td colSpan={9}><EmptyState icon={<Users size={18} />}>Hələ müştəri yoxdur.</EmptyState></td></tr>}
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
    <Sheet title={lead ? lead.name : 'Yeni müraciət'} onClose={onClose} onSubmit={(e) => void submit(e)}
      sub={lead ? `${SOURCE_LABEL[lead.source]} · ${dt(lead.created_at)}${lead.stage_note ? ` · ${lead.stage_note}` : ''}` : undefined}
      footer={<>
        <button className="crm-btn primary" type="submit">Yadda saxla</button>
        <button type="button" className="crm-btn ghost" onClick={onClose}>Bağla</button>
        <span className="spacer" />
        {lead && <ContactButtons phone={lead.phone} name={lead.name} labels />}
      </>}>
      {notice.view}
      {lead?.message && <p className="crm-quote">“{lead.message}”</p>}
      {lead && !editableContact && <p className="crm-hint">Tətbiqdən və saytdan gələn əlaqə məlumatı dəyişdirilmir.</p>}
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
      {!lead && <label className="crm-field">Müraciət<textarea className="crm-textarea" maxLength={1000} value={form.message} onChange={(e) => set({ message: e.target.value })} /></label>}
      <label className="crm-field">Daxili qeyd<textarea className="crm-textarea" maxLength={4000} value={form.notes} onChange={(e) => set({ notes: e.target.value })} /></label>
    </Sheet>
  );
}
