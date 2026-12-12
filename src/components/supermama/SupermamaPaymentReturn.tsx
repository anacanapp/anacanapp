// Return page after an Epoint card payment for a course (/payment/success?kind=supermama&order=<id>). The return URL is
// not a receipt: the order status comes from the server, which marks it paid only from the signed Epoint callback.
import { useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { CheckCircle, Clock } from 'lucide-react';
import { useUserStore } from '@/store/userStore';
import { useSupermamaText } from '@/data/supermama';
import { smApi } from '@/lib/supermama/app';
import './supermama.css';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export default function SupermamaPaymentReturn({ orderId }: { orderId: string | null }) {
  const navigate = useNavigate();
  const language = useUserStore((s) => s.language);
  const t = useSupermamaText(language);
  const [paid, setPaid] = useState<boolean | null>(null);

  useEffect(() => {
    if (!orderId || !UUID.test(orderId)) { setPaid(false); return; }
    let alive = true;
    const check = async (attempt: number) => {
      try {
        const order = await smApi.orderStatus(orderId);
        if (!alive) return;
        if (order.status === 'paid') { setPaid(true); return; }
      } catch { /* keep waiting */ }
      if (attempt < 6 && alive) setTimeout(() => void check(attempt + 1), 2500);
      else if (alive) setPaid(false);
    };
    void check(0);
    return () => { alive = false; };
  }, [orderId]);

  if (!t) return null;
  const Icon = paid ? CheckCircle : Clock;
  return (
    <div className="a-scope min-h-screen flex items-center justify-center p-4" style={{ background: 'var(--a-bg)' }}>
      <div className="sm-card sm-col" style={{ maxWidth: 420, width: '100%', alignItems: 'center', textAlign: 'center', padding: 28 }}>
        <Icon size={40} style={{ color: paid ? 'var(--a-green-ink)' : 'var(--a-blue-ink)' }} />
        <b style={{ fontSize: 19, color: 'var(--a-ink)' }}>{paid ? t.pay_ok : t.pay_title}</b>
        {paid === false && <p className="sm-small">{t.pay_wait}</p>}
        <button type="button" className="sm-btn block" onClick={() => navigate('/tool/supermama')}>{t.open_course}</button>
      </div>
    </div>
  );
}
