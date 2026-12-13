import { lazy, Suspense, useMemo, useState } from 'react';
import type { CrmSection } from './access';
import { azn, dt, useCrmQuery } from './shared';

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
      <div className="crm-head"><h1>Satış</h1></div>
      <div className="crm-tabs">
        <button className={`crm-tab ${tab === 'orders' ? 'on' : ''}`} onClick={() => setTab('orders')}>Sifarişlər</button>
        <button className={`crm-tab ${tab === 'courses' ? 'on' : ''}`} onClick={() => setTab('courses')}>Video kurslar</button>
      </div>
      {tab === 'orders' ? <Orders /> : <Suspense fallback={<p className="crm-muted">Yüklənir…</p>}><Courses /></Suspense>}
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
      <div className="crm-row" style={{ marginBottom: 12 }}>
        <button className="crm-btn" onClick={() => setOffset((o) => o - 1)}>←</button>
        <b>{range.from.toLocaleDateString('az-Latn-AZ', { month: 'long', year: 'numeric' })}</b>
        <button className="crm-btn" disabled={offset >= 0} onClick={() => setOffset((o) => o + 1)}>→</button>
        <select className="crm-select" style={{ width: 180 }} value={status} onChange={(e) => setStatus(e.target.value as typeof status)}>
          <option value="all">Hamısı</option>
          {Object.entries(STATUS).map(([id, [label]]) => <option key={id} value={id}>{label}</option>)}
        </select>
      </div>
      {data.isError && <div className="crm-msg err">Yüklənmədi.</div>}
      <div className="crm-grid" style={{ marginBottom: 14 }}>
        <div className="crm-card"><h2>Ümumi gəlir</h2><div className="crm-kpi">{azn(totals?.gross)}</div>
          <p className="crm-muted">Ödənmiş sifarişlərin məbləği. Mağaza haqqı çıxılmayıb. Gəlir bölgüsü: {'{{NEEDED}}'}</p></div>
        <div className="crm-card"><h2>Ödənib</h2><div className="crm-kpi">{totals?.paid ?? 0}</div></div>
        <div className="crm-card"><h2>Ödəniş açıq qalıb</h2><div className="crm-kpi">{totals?.pending ?? 0}</div>
          <p className="crm-muted">Ödəniş səhifəsini açıb almayanlar. Alıcı anonimdir: əlaqəyə razılıq verməyib.</p></div>
        <div className="crm-card"><h2>Alınmadı</h2><div className="crm-kpi">{totals?.failed ?? 0}</div></div>
      </div>
      {!!data.data?.daily.length && (
        <div className="crm-card" style={{ marginBottom: 14 }}>
          <h2>Günlər üzrə</h2>
          <div className="crm-row" style={{ alignItems: 'flex-end', height: 110, flexWrap: 'nowrap', overflowX: 'auto' }}>
            {data.data.daily.map((d) => (
              <div key={d.day} title={`${d.day}: ${azn(d.gross)}`} style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 4, minWidth: 22 }}>
                <div style={{ width: 14, height: Math.max(4, (Number(d.gross) / maxDay) * 80), background: 'var(--c-blue)', borderRadius: 4 }} />
                <span className="crm-muted" style={{ fontSize: 10 }}>{d.day.slice(8, 10)}</span>
              </div>
            ))}
          </div>
        </div>
      )}
      <div className="crm-card crm-scroll">
        <table className="crm-table">
          <thead><tr><th>Tarix</th><th>Alıcı</th><th>Kurs</th><th>Kanal</th><th>Status</th><th>Qiymət</th><th>Endirim</th><th>Ödənən</th><th>Promo</th></tr></thead>
          <tbody>
            {orders.map((o) => (
              <tr key={o.id}>
                <td>{dt(o.paid_at ?? o.created_at)}</td>
                <td><code>#{o.buyer}</code></td>
                <td>{o.course ?? '—'}</td>
                <td>{PROVIDER[o.provider] ?? o.provider}</td>
                <td><span className={`crm-tag ${STATUS[o.status][1]}`}>{STATUS[o.status][0]}</span></td>
                <td>{azn(o.list_price)}</td>
                <td>{Number(o.discount) > 0 ? `−${azn(o.discount)}` : '—'}</td>
                <td><b>{azn(o.amount)}</b></td>
                <td>{o.promo_code ?? '—'}</td>
              </tr>
            ))}
            {!orders.length && <tr><td colSpan={9} className="crm-muted">Bu ay sifariş yoxdur.</td></tr>}
          </tbody>
        </table>
      </div>
    </>
  );
}
