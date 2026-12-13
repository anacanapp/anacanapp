import { AlarmClock, CalendarDays, CreditCard, Inbox, MessageCircleQuestion, ShoppingCart, Wallet } from 'lucide-react';
import type { CrmSection } from './access';
import { azn, ContactButtons, dt, isManager, SOURCE_LABEL, STAGES, useCrm, useCrmQuery, useCrmRefresh, useCrmRpc, useNotice, type Lead } from './shared';

interface TodayData {
  role: string; sla_minutes: number;
  waiting: Lead[]; awaiting_payment: Lead[]; follow_ups: Lead[]; open_checkouts: number;
  revenue_month: { gross: number; orders: number; by_provider: Record<string, number> } | null;
  classes_today: Array<{ id: string; title: string; starts_at: string; capacity: number; location: string; expert: string | null; booked: number; waitlist: number }>;
  open_questions: number;
}

const PROVIDER_LABEL: Record<string, string> = { epoint: 'Kart (Epoint)', app_store: 'App Store', play_store: 'Google Play', promo: 'Promo', manual: 'Əl ilə' };

export default function Today({ onOpen }: { onOpen: (section: CrmSection) => void }) {
  const { me } = useCrm();
  const today = useCrmQuery<TodayData>('supermama_crm_today_v1');
  const manager = isManager(me.role);
  const d = today.data;
  return (
    <>
      <div className="crm-head">
        <h1>Bu gün</h1>
        <span className="crm-muted">{new Date().toLocaleDateString('az-Latn-AZ', { weekday: 'long', day: 'numeric', month: 'long' })}</span>
      </div>
      {today.isError && <div className="crm-msg err">Yüklənmədi.</div>}
      {d && (
        <div className="crm-col-wrap" style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
          {manager && (
            <div className="crm-grid">
              <div className="crm-card"><h2><Inbox size={16} />Cavab gözləyir</h2><div className="crm-kpi">{d.waiting.length}</div>
                <p className="crm-muted">Hədəf: {d.sla_minutes} dəqiqə ərzində cavab</p></div>
              <div className="crm-card"><h2><CreditCard size={16} />Ödəniş gözləyir</h2><div className="crm-kpi">{d.awaiting_payment.length}</div>
                <p className="crm-muted">Dərsə yazılıb, hələ ödəməyib</p></div>
              <div className="crm-card"><h2><Wallet size={16} />Bu ayın gəliri (video)</h2><div className="crm-kpi">{azn(d.revenue_month?.gross)}</div>
                <p className="crm-muted">{d.revenue_month?.orders ?? 0} sifariş · {Object.entries(d.revenue_month?.by_provider ?? {}).map(([k, v]) => `${PROVIDER_LABEL[k] ?? k}: ${azn(v)}`).join(' · ') || '—'}</p>
                <p className="crm-muted">Ümumi məbləğ. Mağaza haqqı və gəlir bölgüsü: {'{{NEEDED: gəlir bölgüsü}}'}</p></div>
              <div className="crm-card"><h2><ShoppingCart size={16} />Yarımçıq ödənişlər (7 gün)</h2><div className="crm-kpi">{d.open_checkouts}</div>
                <p className="crm-muted">Ödəniş səhifəsini açıb almayanlar. Əlaqə məlumatı göstərilmir: alıcı əlaqəyə razılıq verməyib. Xatırlatma üçün Tanıtım › Push sorğusu.</p>
                <button className="crm-btn" onClick={() => onOpen('sales')}>Satışa bax</button></div>
            </div>
          )}
          {manager && <LeadList title="Cavab gözləyən analar" icon={<Inbox size={16} />} leads={d.waiting} empty="Hamısına cavab verilib." showWait />}
          {manager && <LeadList title="Bu gün növbəti addım" icon={<AlarmClock size={16} />} leads={d.follow_ups} empty="Bu günə planlanmış addım yoxdur." />}
          {manager && <LeadList title="Ödəniş gözləyənlər" icon={<CreditCard size={16} />} leads={d.awaiting_payment} empty="Yoxdur." />}
          <div className="crm-grid">
            <div className="crm-card">
              <h2><CalendarDays size={16} />Bugünkü dərslər</h2>
              {!d.classes_today.length && <p className="crm-muted">Bu gün dərs yoxdur.</p>}
              <div className="crm-list">
                {d.classes_today.map((c) => (
                  <div key={c.id} className="crm-item">
                    <b>{new Date(c.starts_at).toLocaleTimeString('az-Latn-AZ', { hour: '2-digit', minute: '2-digit' })}</b>
                    <span>{c.title}{c.expert ? ` · ${c.expert}` : ''}</span>
                    <span className="crm-tag blue" style={{ marginInlineStart: 'auto' }}>{c.booked}/{c.capacity}</span>
                    {c.waitlist > 0 && <span className="crm-tag amber">növbə {c.waitlist}</span>}
                  </div>
                ))}
              </div>
              <button className="crm-btn" style={{ marginTop: 8 }} onClick={() => onOpen('calendar')}>Təqvimə keç</button>
            </div>
            <div className="crm-card">
              <h2><MessageCircleQuestion size={16} />Cavabsız suallar</h2>
              <div className="crm-kpi">{d.open_questions}</div>
              <button className="crm-btn" onClick={() => onOpen('team')}>Suallara keç</button>
            </div>
          </div>
        </div>
      )}
    </>
  );
}

function LeadList({ title, icon, leads, empty, showWait = false }: { title: string; icon: React.ReactNode; leads: Lead[]; empty: string; showWait?: boolean }) {
  const rpc = useCrmRpc();
  const refresh = useCrmRefresh();
  const notice = useNotice();
  const next = async (lead: Lead) => {
    try { await rpc('supermama_crm_lead_next_v1', { p_lead: lead.id }); refresh(); } catch (e) { notice.fail(e); }
  };
  return (
    <div className="crm-card">
      <h2>{icon}{title} <span className="crm-tag">{leads.length}</span></h2>
      {notice.view}
      {!leads.length && <p className="crm-muted">{empty}</p>}
      <div className="crm-list">
        {leads.map((l) => {
          const stage = STAGES.find((s) => s.id === l.stage);
          const minutes = Math.round((Date.now() - new Date(l.created_at).getTime()) / 60_000);
          return (
            <div key={l.id} className="crm-item" style={{ flexWrap: 'wrap' }}>
              <div style={{ minWidth: 180, flex: 1 }}>
                <b>{l.name}</b> <span className="crm-tag">{SOURCE_LABEL[l.source] ?? l.source}</span> {l.service && <span className="crm-tag blue">{l.service}</span>}
                <div className="crm-muted">{showWait ? `${minutes < 60 ? `${minutes} dəq` : `${Math.round(minutes / 60)} saat`} əvvəl` : dt(l.next_step_at ?? l.updated_at)}
                  {l.contact_pref === 'whatsapp' ? ' · WhatsApp istəyir' : ''}{l.stage_note ? ` · ${l.stage_note}` : ''}</div>
              </div>
              <ContactButtons phone={l.phone} name={l.name} />
              {stage?.next && <button className="crm-btn primary" onClick={() => void next(l)}>{stage.next} →</button>}
            </div>
          );
        })}
      </div>
    </div>
  );
}
