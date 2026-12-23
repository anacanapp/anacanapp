import { useCallback, useEffect, useRef } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { toast } from 'sonner';
import { useAuth } from '@/hooks/useAuth';
import { useUserStore } from '@/store/userStore';
import { loadCorporateText } from '@/data/corporate';
import { fill } from '@/lib/feature-text';
import { clearPendingCorp, CORP_FINAL, CORP_PENDING_EVENT, corpErrorText, corporateJoin, PREMIUM_QUERY_KEYS, readPendingCorp } from '@/lib/corporate';

/** Joins the company programme from a saved /sirket/<CODE> QR code once a session exists. Network failures keep the code. */
export function CorporateRedeemer() {
  const { user } = useAuth();
  const client = useQueryClient();
  const busy = useRef(false);
  const userId = user?.id ?? null;

  const run = useCallback(async () => {
    if (!userId || busy.current) return;
    const code = readPendingCorp();
    if (!code) return;
    busy.current = true;
    try {
      const language = useUserStore.getState().language || 'az';
      const result = await corporateJoin({ action: 'code', code, language });
      const text = await loadCorporateText(language);
      if ('error' in result) {
        if (CORP_FINAL.has(result.error)) { clearPendingCorp(); toast.error(corpErrorText(text, result)); }
      } else if (!('sent' in result)) {
        clearPendingCorp();
        toast.success(fill(result.already ? text.already : text.success, { company: result.account ?? '' }));
        void client.invalidateQueries({ predicate: (query) => PREMIUM_QUERY_KEYS.includes(String(query.queryKey[0])) });
      }
    } finally { busy.current = false; }
  }, [userId, client]);

  useEffect(() => {
    void run();
    const onPending = () => { void run(); };
    window.addEventListener(CORP_PENDING_EVENT, onPending);
    return () => window.removeEventListener(CORP_PENDING_EVENT, onPending);
  }, [run]);
  return null;
}
