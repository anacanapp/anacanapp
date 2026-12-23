import { AlarmClock, ArrowRight, CalendarDays, Clock, CreditCard, Inbox, MessageCircleQuestion, ShoppingCart, Wallet } from 'lucide-react';
import type { CrmSection } from './access';
import {
  azn, ContactButtons, dt, EmptyState, Initials, isManager, Kpi, Needed, PageHeader, SOURCE_LABEL, STAGES, useCrm, useCrmQuery, useCrmRefresh, useCrmRpc,
  useNotice, type Lead,
} from './shared';

interface TodayData {
  role: string; sla_minutes: number;
  waiting: Lead[]; awaiting_payment: Lead[]; follow_ups: Lead[]; open_checkouts: number;
  revenue_month: { gross: number; orders: number; by_provider: Record<string, number> } | null;
  classes_today: Array<{ id: string; title: string; starts_at: string; capacity: number; location: string; expert: string | null; booked: number; waitlist: number }>;
  open_questions: number;
}

const PROVIDER_LABEL: Record<string, string> = { epoint: 'Kart (Epoint)', app_store: 'App Store', play_store: 'Google Play', promo: 'Promo', manual: 'Əl ilə' };
const time = (iso: string) => new Date(iso).toLocaleTimeString('az-Latn-AZ', { hour: '2-digit', minute: '2-digit' });

export default function Today({ onOpen }: { onOpen: (section: CrmSection) => void }) {
  const { me } = useCrm();
  const today = useCrmQuery<TodayData>('supermama_crm_today_v1');
  const manager = isManager(me.role);
  const d = today.data;
  const providers = Object.entries(d?.revenue_month?.by_provider ?? {});

  const side = d && (
    <div className="crm-stack">
      <div className="crm-card flush">
        <div className="crm-card-head">
          <h2><CalendarDays size={16} />Bugünkü dərslər <span className="crm-tag">{d.classes_today.length}</span></h2>
          <button className="crm-btn ghost sm" onClick={() => onOpen('calendar')}>Təqvimə keç<ArrowRight size={14} /></button>
        </div>
        {!d.classes_today.length && <EmptyState icon={<CalendarDays size={18} />}>Bu gün dərs yoxdur.</EmptyState>}
        <div className="crm-list">
          {d.classes_today.map((c) => {
            const full = c.booked >= c.capacity;
            return (
              <div key={c.id} className="crm-item" style={{ alignItems: 'flex-start' }}>
                <span className="crm-tag blue crm-num" style={{ height: 26, fontWeight: 600 }}>{time(c.starts_at)}</span>
                <div className="crm-rowmain" style={{ minWidth: 0 }}>
                  <span style={{ fontWeight: 600 }}>{c.title}</span>
                  {c.expert && <span className="crm-muted">{c.expert}</span>}
                  <div className="crm-row" style={{ gap: 8, marginTop: 2, flexWrap: 'nowrap' }}>
                    <div className={`crm-progress ${full ? 'full' : ''}`} style={{ flex: 1 }} aria-hidden><span style={{ width: `${Math.min(100, (c.booked / Math.max(1, c.capacity)) * 100)}%` }} /></div>
                    <span className="crm-muted crm-num" style={{ fontSize: 12 }}>{c.booked}/{c.capacity}</span>
                    {c.waitlist > 0 && <span className="crm-tag amber">növbə {c.waitlist}</span>}
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      </div>
      <Kpi icon={<MessageCircleQuestion size={16} />} tone="grey" label="Cavabsız suallar" value={d.open_questions}
        action={<button className="crm-btn sm" onClick={() => onOpen('team')}>Suallara keç<ArrowRight size={14} /></button>} />
    </div>
  );

  return (
    <>
      <PageHeader title="Bu gün" />
      {today.isError && <div className="crm-msg err">Yüklənmədi.</div>}
      {!d && !today.isError && <div className="crm-pending" role="status"><span className="crm-spinner" />Yüklənir…</div>}
      {d && manager && (
        <>
          <div className="crm-kpis">
            <Kpi icon={<Inbox size={16} />} tone={d.waiting.length ? 'amber' : 'green'} label="Cavab gözləyir" value={d.waiting.length}
              hint={`Hədəf: ${d.sla_minutes} dəqiqə ərzində cavab`} />
            <Kpi icon={<CreditCard size={16} />} label="Ödəniş gözləyir" value={d.awaiting_payment.length} hint="Dərsə yazılıb, hələ ödəməyib" />
            <Kpi icon={<Wallet size={16} />} tone="green" label="Bu ayın gəliri (video)" value={azn(d.revenue_month?.gross)}
              hint={`${d.revenue_month?.orders ?? 0} sifariş`}
              help={<>
                <p>{providers.length ? providers.map(([k, v]) => `${PROVIDER_LABEL[k] ?? k}: ${azn(v)}`).join(' · ') : '—'}</p>
                <p>Ümumi məbləğ. Mağaza haqqı və gəlir bölgüsü: <Needed topic="gəlir bölgüsü" /></p>
              </>} />
            <Kpi icon={<ShoppingCart size={16} />} tone="grey" label="Yarımçıq ödənişlər (7 gün)" value={d.open_checkouts}
              hint="Alıcı anonimdir"
              help={<p>Ödəniş səhifəsini açıb almayanlar. Əlaqə məlumatı göstərilmir: alıcı əlaqəyə razılıq verməyib. Xatırlatma üçün Tanıtım › Push sorğusu.</p>}
              action={<button className="crm-btn ghost sm" onClick={() => onOpen('sales')}>Satışa bax<ArrowRight size={14} /></button>} />
          </div>
          <div className="crm-split">
            <div className="crm-stack">
              <LeadList title="Cavab gözləyən analar" icon={<Inbox size={16} />} leads={d.waiting} empty="Hamısına cavab verilib." sla={d.sla_minutes} showWait />
              <LeadList title="Bu gün növbəti addım" icon={<AlarmClock size={16} />} leads={d.follow_ups} empty="Bu günə planlanmış addım yoxdur." />
              <LeadList title="Ödəniş gözləyənlər" icon={<CreditCard size={16} />} leads={d.awaiting_payment} empty="Yoxdur." />
            </div>
            {side}
          </div>
        </>
      )}
      {d && !manager && <div style={{ maxWidth: 640 }}>{side}</div>}
    </>
  );
}

function LeadList({ title, icon, leads, empty, sla = 0, showWait = false }: { title: string; icon: React.ReactNode; leads: Lead[]; empty: string; sla?: number; showWait?: boolean }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const next = async (lead: Lead) => {
    try { await rpc('supermama_crm_lead_next_v1', { p_lead: lead.id }); refresh(); } catch (e) { notice.fail(e); }
  };
  return (
    <div className="crm-card flush">
      <div className="crm-card-head"><h2>{icon}{title} <span className="crm-tag">{leads.length}</span></h2></div>
      {notice.view && <div style={{ padding: '12px 20px 0' }}>{notice.view}</div>}
      {!leads.length && <EmptyState icon={icon}>{empty}</EmptyState>}
      <div className="crm-list">
        {leads.map((l) => {
          const stage = STAGES.find((s) => s.id === l.stage);
          const minutes = Math.round((Date.now() - new Date(l.created_at).getTime()) / 60_000);
          const late = sla > 0 && minutes > sla;
          return (
            <div key={l.id} className="crm-item" style={{ flexWrap: 'wrap' }}>
              <Initials name={l.name} />
              <div className="crm-rowmain">
                <div className="crm-rowtitle">{l.name}{l.service && <span className="crm-tag blue">{l.service}</span>}</div>
                <div className="crm-meta">
                  {showWait
                    ? <span className={`crm-tag ${late ? 'red' : 'amber'}`}><Clock size={12} />{minutes < 60 ? `${minutes} dəq` : `${Math.round(minutes / 60)} saat`} əvvəl</span>
                    : <span className="crm-num">{dt(l.next_step_at ?? l.updated_at)}</span>}
                  <span className="dot" /><span>{SOURCE_LABEL[l.source] ?? l.source}</span>
                  {l.contact_pref === 'whatsapp' && <><span className="dot" /><span>WhatsApp istəyir</span></>}
                  {l.stage_note && <><span className="dot" /><span>{l.stage_note}</span></>}
                </div>
              </div>
              <div className="crm-rowactions">
                <ContactButtons phone={l.phone} name={l.name} />
                {stage?.next && <button className="crm-btn soft" onClick={() => void next(l)}>{stage.next}<ArrowRight size={14} /></button>}
              </div>
            </div>
          );
        })}
      </div>
    </div>
  );
}
