import { useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { toast } from 'sonner';
import { Building2 } from 'lucide-react';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Button } from '@/components/ui/button';
import { useUserStore } from '@/store/userStore';
import { useCorporateText } from '@/data/corporate';
import { fill } from '@/lib/feature-text';
import { clearPendingCorp, corpErrorText, corporateJoin, fetchCorporateMembership, normalizeCorpCode, PREMIUM_QUERY_KEYS, type CorpResult } from '@/lib/corporate';

/** Profile › Şirkət proqramı: join the employer's programme with a company code or a verified work e-mail. */
export default function CorporateJoinDialog({ open, onClose }: { open: boolean; onClose: () => void }) {
  const language = useUserStore((state) => state.language) || 'az';
  const text = useCorporateText(language);
  const client = useQueryClient();
  const [tab, setTab] = useState<'code' | 'email'>('code');
  const [code, setCode] = useState('');
  const [email, setEmail] = useState('');
  const [otp, setOtp] = useState('');
  const [sent, setSent] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const membership = useQuery({ queryKey: ['corporate-membership'], queryFn: fetchCorporateMembership, enabled: open, staleTime: 30_000 });
  if (!text) return null;

  const finish = (result: CorpResult) => {
    if ('error' in result) { setError(corpErrorText(text, result)); return; }
    if ('sent' in result) { setSent(true); return; }
    clearPendingCorp();
    toast.success(fill(result.already ? text.already : text.success, { company: result.account ?? '' }));
    void client.invalidateQueries({ predicate: (query) => PREMIUM_QUERY_KEYS.includes(String(query.queryKey[0])) });
    setCode(''); setEmail(''); setOtp(''); setSent(false); onClose();
  };
  const run = async (body: Record<string, unknown>) => {
    setBusy(true); setError(null);
    try { finish(await corporateJoin({ ...body, language })); } finally { setBusy(false); }
  };
  const joinCode = () => { const value = normalizeCorpCode(code); if (!value) { setError(text.err_code); return; } void run({ action: 'code', code: value }); };
  const sendOtp = () => void run({ action: 'email_start', email: email.trim() });
  const confirmOtp = () => void run({ action: 'email_confirm', email: email.trim(), code: otp });

  const member = membership.data?.account ? membership.data : null;
  const until = member?.ends_at ? new Date(member.ends_at).toLocaleDateString(language) : '';

  return (
    <Dialog open={open} onOpenChange={(next) => { if (!next) { setError(null); onClose(); } }}>
      <DialogContent className="max-w-sm rounded-3xl">
        <DialogHeader>
          <DialogTitle>{text.profile_title}</DialogTitle>
          <DialogDescription>{text.intro}</DialogDescription>
        </DialogHeader>
        {member ? (
          <div className="flex items-start gap-3 rounded-2xl bg-muted p-4">
            <Building2 className="mt-0.5 h-5 w-5 shrink-0 text-primary" aria-hidden />
            <div className="text-sm">
              <p className="font-bold">{fill(text.member_title, { company: member.account ?? '' })}</p>
              <p className="text-muted-foreground">{member.live === false ? text.member_paused : fill(text.member_until, { date: until })}</p>
            </div>
          </div>
        ) : (
          <>
            <div role="tablist" className="grid grid-cols-2 gap-1 rounded-full bg-muted p-1">
              {(['code', 'email'] as const).map((id) => (
                <button key={id} role="tab" aria-selected={tab === id} type="button"
                  onClick={() => { setTab(id); setError(null); }}
                  className={`h-9 rounded-full text-sm font-semibold ${tab === id ? 'bg-background shadow-sm' : 'text-muted-foreground'}`}>
                  {id === 'code' ? text.tab_code : text.tab_email}
                </button>
              ))}
            </div>
            {tab === 'code' ? (
              <>
                <Input value={code} autoComplete="off" autoCapitalize="characters" aria-label={text.tab_code} placeholder={text.code_placeholder}
                  onChange={(e) => { setCode(e.target.value.toUpperCase().replace(/[^A-Z0-9-]/g, '').slice(0, 32)); setError(null); }}
                  onKeyDown={(e) => { if (e.key === 'Enter' && !busy) joinCode(); }}
                  className="h-12 rounded-xl font-mono text-lg tracking-[0.08em]" />
                {error && <p role="alert" className="text-sm text-destructive">{error}</p>}
                <Button onClick={joinCode} disabled={busy || !code} className="h-12 rounded-full font-bold">{busy ? text.loading : text.join}</Button>
              </>
            ) : !sent ? (
              <>
                <Input type="email" inputMode="email" autoComplete="email" value={email} aria-label={text.tab_email} placeholder={text.email_placeholder}
                  onChange={(e) => { setEmail(e.target.value.slice(0, 254)); setError(null); }}
                  onKeyDown={(e) => { if (e.key === 'Enter' && !busy && email) sendOtp(); }} className="h-12 rounded-xl" />
                {error && <p role="alert" className="text-sm text-destructive">{error}</p>}
                <Button onClick={sendOtp} disabled={busy || !email} className="h-12 rounded-full font-bold">{busy ? text.loading : text.send_code}</Button>
              </>
            ) : (
              <>
                <p className="text-sm text-muted-foreground">{fill(text.otp_sent, { email: email.trim() })}</p>
                <Input value={otp} inputMode="numeric" autoComplete="one-time-code" aria-label={text.otp_placeholder} placeholder={text.otp_placeholder}
                  onChange={(e) => { setOtp(e.target.value.replace(/\D/g, '').slice(0, 6)); setError(null); }}
                  onKeyDown={(e) => { if (e.key === 'Enter' && !busy && otp.length === 6) confirmOtp(); }}
                  className="h-12 rounded-xl text-center font-mono text-2xl tracking-[0.4em]" dir="ltr" />
                {error && <p role="alert" className="text-sm text-destructive">{error}</p>}
                <Button onClick={confirmOtp} disabled={busy || otp.length !== 6} className="h-12 rounded-full font-bold">{busy ? text.loading : text.confirm}</Button>
                <button type="button" className="text-sm font-semibold text-primary" onClick={() => { setSent(false); setOtp(''); setError(null); }}>{text.change_email}</button>
              </>
            )}
          </>
        )}
      </DialogContent>
    </Dialog>
  );
}
