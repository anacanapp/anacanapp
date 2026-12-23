// "Supermama" label next to a community author who is Supermama staff (flag community_label).
import { useContext, useEffect, useState } from 'react';
import { QueryClientContext } from '@tanstack/react-query';
import { smApi, useSupermamaFlags } from '@/lib/supermama/app';
import { createLabelBatcher } from '@/lib/supermama/labels';
import { SM_MARK } from './assets';

const batcher = createLabelBatcher((ids) => smApi.staffLabels(ids));

// Post cards are also rendered in isolated trees (tests, previews) without a query client: show nothing there.
export default function SupermamaLabel({ userId }: { userId?: string | null }) {
  const client = useContext(QueryClientContext);
  return client && userId ? <Label userId={userId} /> : null;
}

function Label({ userId }: { userId: string }) {
  const flags = useSupermamaFlags();
  const [staff, setStaff] = useState(false);
  const on = flags.community_label;
  useEffect(() => {
    if (!on) return;
    let alive = true;
    void batcher.isStaff(userId).then((value) => { if (alive) setStaff(value); });
    return () => { alive = false; };
  }, [on, userId]);
  if (!on || !staff) return null;
  return (
    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3, fontSize: 10.5, fontWeight: 800, color: '#1c5a80', background: '#fff3c4', borderRadius: 999, padding: '1px 7px' }}>
      <img src={SM_MARK} alt="" width={8} height={12} />
      {'Supermama'}
    </span>
  );
}
