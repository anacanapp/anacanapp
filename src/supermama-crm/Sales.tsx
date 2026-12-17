import { lazy, Suspense, useMemo, useState } from 'react';
import { AlertTriangle, CheckCircle2, ChevronLeft, ChevronRight, Clock, Receipt, Wallet } from 'lucide-react';
import type { CrmSection } from './access';
import { azn, dt, EmptyState, Kpi, Needed, PageHeader, useCrmQuery } from './shared';

const Courses = lazy(() => import('./Courses'));

interface Order {
  id: string; buyer: string; course: string | null; provider: string; platform: string; status: 'pending' | 'paid' | 'failed' | 'refunded' | 'cancelled';
  list_price: number; discount: number; amount: number; currency: string; promo_code: string | null; created_at: string; paid_at: string | null;
}
interface OrdersData { orders: Order[]; totals: { paid: number; gross: number; pending: number; failed: number }; daily: Array<{ day: string; gross: number }> }

const PROVIDER: Record<string, string> = { epoint: 'Kart (Epoint)', app_store: 'App Store', play_store: 'Google Play', promo: 'Promo (pulsuz)', manual: 'Əl ilə' };
const STATUS: Record<Order['status'], [string, string]> = {
  pending: ['Ödəniş açıq', 'amber'], paid: ['Ödənib', 'green'], failed: ['Alınmadı', 'red'], refunded: ['Geri qaytarılıb', 'red'], cancelled: ['Ləğv', ''],
};

function monthRange(offset: number) {
  const now = new Date();
  const from = new Date(now.getFullYear(), now.getMonth() + offset, 1);
  const to = new Date(now.getFullYear(), now.getMonth() + offset + 1, 1);
  return { from, to };
}

export default function Sales(_props: { onOpen: (section: CrmSection) => void }) {
  const [tab, setTab] = useState<'orders' | 'courses'>('orders');
  return (
    <>
      <PageHeader title="Satış" />
      <div className="crm-tabs" role="tablist">
        <button role="tab" aria-selected={tab === 'orders'} className={`crm-tab ${tab === 'orders' ? 'on' : ''}`} onClick={() => setTab('orders')}>Sifarişlər</button>
        <button role="tab" aria-selected={tab === 'courses'} className={`crm-tab ${tab === 'courses' ? 'on' : ''}`} onClick={() => setTab('courses')}>Video kurslar</button>
      </div>
      {tab === 'orders' ? <Orders /> : <Suspense fallback={<div className="crm-pending" role="status"><span className="crm-spinner" />Yüklənir…</div>}><Courses /></Suspense>}
    </>
  );
}

function Orders() {
  const [offset, setOffset] = useState(0);
  const [status, setStatus] = useState<'all' | Order['status']>('all');
  const range = useMemo(() => monthRange(offset), [offset]);
  const data = useCrmQuery<OrdersData>('supermama_crm_orders_v1', { p_from: range.from.toISOString(), p_to: range.to.toISOString() });
  const orders = (data.data?.orders ?? []).filter((o) => status === 'all' || o.status === status);
  const totals = data.data?.totals;
  const maxDay = Math.max(1, ...(data.data?.daily ?? []).map((d) => Number(d.gross)));
  return (
    <>
      <div className="crm-toolbar">
        <div className="crm-weeknav">
          <button className="crm-btn icon" aria-label="Əvvəlki ay" title="Əvvəlki ay" onClick={() => setOffset((o) => o - 1)}><ChevronLeft size={16} /></button>
          <b style={{ textTransform: 'capitalize' }}>{range.from.toLocaleDateString('az-Latn-AZ', { month: 'long', year: 'numeric' })}</b>
          <button className="crm-btn icon" aria-label="Növbəti ay" title="Növbəti ay" disabled={offset >= 0} onClick={() => setOffset((o) => o + 1)}><ChevronRight size={16} /></button>
        </div>
        <select className="crm-select" aria-label="Status" style={{ width: 200 }} value={status} onChange={(e) => setStatus(e.target.value as typeof status)}>
          <option value="all">Hamısı</option>
          {Object.entries(STATUS).map(([id, [label]]) => <option key={id} value={id}>{label}</option>)}
        </select>
      </div>
      {data.isError && <div className="crm-msg err">Yüklənmədi.</div>}
      <div className="crm-kpis">
        <Kpi icon={<Wallet size={16} />} tone="green" label="Ümumi gəlir" value={azn(totals?.gross)} hint="Mağaza haqqı çıxılmayıb"
          help={<p>Ödənmiş sifarişlərin məbləği. Mağaza haqqı çıxılmayıb. Gəlir bölgüsü: <Needed topic="gəlir bölgüsü" /></p>} />
        <Kpi icon={<CheckCircle2 size={16} />} label="Ödənib" value={totals?.paid ?? 0} />
        <Kpi icon={<Clock size={16} />} tone="amber" label="Ödəniş açıq qalıb" value={totals?.pending ?? 0} hint="Alıcı anonimdir"
          help={<p>Ödəniş səhifəsini açıb almayanlar. Alıcı anonimdir: əlaqəyə razılıq verməyib.</p>} />
        <Kpi icon={<AlertTriangle size={16} />} tone="red" label="Alınmadı" value={totals?.failed ?? 0} />
      </div>
      {!!data.data?.daily.length && (
        <div className="crm-card" style={{ marginBottom: 16 }}>
          <div className="crm-card-head"><h2>Günlər üzrə</h2><span className="crm-muted crm-num">maks. {azn(maxDay)}</span></div>
          <div className="crm-bars" role="img" aria-label="Günlər üzrə gəlir">
            {data.data.daily.map((d) => (
              <div key={d.day} className="crm-bar" title={`${d.day}: ${azn(d.gross)}`}>
                <span style={{ height: Math.max(4, (Number(d.gross) / maxDay) * 104) }} />
                <span>{d.day.slice(8, 10)}</span>
              </div>
            ))}
          </div>
        </div>
      )}
      <div className="crm-card crm-scroll">
        <table className="crm-table">
          <thead><tr><th>Tarix</th><th>Alıcı</th><th>Kurs</th><th>Kanal</th><th>Status</th><th className="num">Qiymət</th><th className="num">Endirim</th><th className="num">Ödənən</th><th>Promo</th></tr></thead>
          <tbody>
            {orders.map((o) => (
              <tr key={o.id}>
                <td className="nowrap">{dt(o.paid_at ?? o.created_at)}</td>
                <td><code>#{o.buyer}</code></td>
                <td>{o.course ?? '—'}</td>
                <td className="nowrap">{PROVIDER[o.provider] ?? o.provider}</td>
                <td><span className={`crm-tag dot ${STATUS[o.status][1]}`}>{STATUS[o.status][0]}</span></td>
                <td className="num">{azn(o.list_price)}</td>
                <td className="num">{Number(o.discount) > 0 ? `−${azn(o.discount)}` : <span className="crm-muted">—</span>}</td>
                <td className="num" style={{ fontWeight: 600 }}>{azn(o.amount)}</td>
                <td>{o.promo_code ? <span className="crm-tag outline">{o.promo_code}</span> : <span className="crm-muted">—</span>}</td>
              </tr>
            ))}
            {!orders.length && <tr><td colSpan={9}><EmptyState icon={<Receipt size={18} />}>Bu ay sifariş yoxdur.</EmptyState></td></tr>}
          </tbody>
        </table>
      </div>
    </>
  );
}
