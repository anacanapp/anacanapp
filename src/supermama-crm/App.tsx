import { lazy, Suspense, useEffect, useState, type FormEvent } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import type { Session, SupabaseClient } from '@supabase/supabase-js';
import { CalendarDays, Home, LogOut, Megaphone, Settings, ShoppingBag, Users, UserSquare2 } from 'lucide-react';
import { smRpc, SmError, type SmClient } from '@/lib/supermama/api';
import logo from '@/supermama/assets/sm-logo.webp';
import { crmGate, sectionsFor, type CrmSection } from './access';
import { CrmContext, useCrm, type CrmMe } from './shared';

const Today = lazy(() => import('./Today'));
const Clients = lazy(() => import('./Clients'));
const Calendar = lazy(() => import('./Calendar'));
const Sales = lazy(() => import('./Sales'));
const Promo = lazy(() => import('./Promo'));
const Team = lazy(() => import('./Team'));
const SettingsView = lazy(() => import('./Settings'));

const SECTION_META: Record<CrmSection, { label: string; icon: typeof Home }> = {
  today: { label: 'Bu gün', icon: Home },
  clients: { label: 'Müştərilər', icon: Users },
  calendar: { label: 'Təqvim', icon: CalendarDays },
  sales: { label: 'Satış', icon: ShoppingBag },
  promo: { label: 'Tanıtım', icon: Megaphone },
  team: { label: 'Komanda', icon: UserSquare2 },
  settings: { label: 'Parametrlər', icon: Settings },
};

const sectionFromHash = (): CrmSection | null => {
  const id = window.location.hash.replace('#', '');
  return id in SECTION_META ? id as CrmSection : null;
};

export default function CrmApp({ client, apikey }: { client: SupabaseClient; apikey: string }) {
  const queryClient = useQueryClient();
  const [session, setSession] = useState<Session | null | undefined>(undefined);
  useEffect(() => {
    void client.auth.getSession().then(({ data }) => setSession(data.session));
    const { data } = client.auth.onAuthStateChange((_event, next) => { setSession(next); void queryClient.invalidateQueries(); });
    return () => data.subscription.unsubscribe();
  }, [client, queryClient]);

  const me = useQuery({
    queryKey: ['crm', 'me', session?.user.id ?? null],
    queryFn: () => smRpc<CrmMe>(client as unknown as SmClient, 'supermama_crm_me_v1'),
    enabled: !!session, retry: false,
  });

  if (session === undefined || (session && me.isLoading)) return <div className="crm crm-login"><p className="crm-muted">Yüklənir…</p></div>;
  const gate = crmGate(!!session, me.data ?? null, me.error ? (me.error instanceof SmError ? me.error.code : 'SM_UNAVAILABLE') : null);
  if (gate.state === 'login') return <Login client={client} />;
  if (gate.state === 'denied' || gate.state === 'error') {
    return (
      <div className="crm crm-login">
        <div className="crm-card">
          <img src={logo} alt="Supermama" style={{ width: 90 }} />
          <h2>{gate.state === 'denied' ? 'Girişiniz yoxdur' : 'Yüklənmədi'}</h2>
          <p className="crm-muted">{gate.state === 'denied'
            ? 'Bu Anacan hesabı Supermama komandasına əlavə olunmayıb. Giriş Anacan administratoru tərəfindən verilir.'
            : 'Bir az sonra yenidən yoxlayın.'}</p>
          <button className="crm-btn" onClick={() => void client.auth.signOut()}>Başqa hesabla daxil ol</button>
        </div>
      </div>
    );
  }
  return (
    <CrmContext.Provider value={{ client, me: me.data!, apikey }}>
      <Shell onSignOut={() => void client.auth.signOut()} />
    </CrmContext.Provider>
  );
}

function Shell({ onSignOut }: { onSignOut: () => void }) {
  const ctx = useCrm();
  const allowed = sectionsFor(ctx.me.role);
  const [section, setSection] = useState<CrmSection>(() => { const h = sectionFromHash(); return h && allowed.includes(h) ? h : 'today'; });
  useEffect(() => {
    const onHash = () => { const h = sectionFromHash(); if (h && allowed.includes(h)) setSection(h); };
    window.addEventListener('hashchange', onHash);
    return () => window.removeEventListener('hashchange', onHash);
  }, [allowed]);
  const open = (id: CrmSection) => { setSection(id); window.history.replaceState(null, '', `#${id}`); };
  const View = { today: Today, clients: Clients, calendar: Calendar, sales: Sales, promo: Promo, team: Team, settings: SettingsView }[section];
  const roleLabel = { owner: 'Sahib', manager: 'Menecer', trainer: 'Təlimçi', admin: 'Anacan admin' }[ctx.me.role];
  return (
    <div className="crm crm-shell">
      <nav className="crm-side" aria-label="CRM">
        <div className="crm-brand"><img src={logo} alt="" /><div><b>Supermama</b><small>CRM · Anacan</small></div></div>
        {allowed.map((id) => {
          const Icon = SECTION_META[id].icon;
          return <button key={id} className={`crm-nav ${section === id ? 'on' : ''}`} onClick={() => open(id)}><Icon size={17} />{SECTION_META[id].label}</button>;
        })}
        <div className="crm-me">
          <div>{ctx.me.name || '—'} · {roleLabel}</div>
          <button className="crm-nav" onClick={onSignOut}><LogOut size={15} />Çıxış</button>
        </div>
      </nav>
      <main className="crm-main">
        <Suspense fallback={<p className="crm-muted">Yüklənir…</p>}><View onOpen={open} /></Suspense>
      </main>
    </div>
  );
}

function Login({ client }: { client: SupabaseClient }) {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [code, setCode] = useState('');
  const [mode, setMode] = useState<'password' | 'code' | 'code-sent'>('password');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const submit = async (event: FormEvent) => {
    event.preventDefault();
    setBusy(true); setError(null);
    try {
      if (mode === 'password') {
        const { error: e } = await client.auth.signInWithPassword({ email: email.trim(), password });
        if (e) setError('E-poçt və ya şifrə səhvdir.');
      } else if (mode === 'code') {
        // Existing Anacan accounts only: no account is created from this page.
        const { error: e } = await client.auth.signInWithOtp({ email: email.trim(), options: { shouldCreateUser: false } });
        if (e) setError('Kod göndərilmədi. E-poçtu yoxlayın.'); else setMode('code-sent');
      } else {
        const { error: e } = await client.auth.verifyOtp({ email: email.trim(), token: code.trim(), type: 'email' });
        if (e) setError('Kod səhvdir və ya vaxtı bitib.');
      }
    } catch { setError('Alınmadı. Yenidən yoxlayın.'); }
    setBusy(false);
  };

  return (
    <div className="crm crm-login">
      <form className="crm-card" onSubmit={(e) => void submit(e)}>
        <img src={logo} alt="Supermama" style={{ width: 96 }} />
        <h2 style={{ margin: 0 }}>Supermama CRM</h2>
        <p className="crm-muted">Anacan hesabınızla daxil olun. Giriş yalnız Supermama komandası və Anacan administratorları üçündür.</p>
        {error && <div className="crm-msg err">{error}</div>}
        <label className="crm-field">E-poçt<input className="crm-input" type="email" autoComplete="username" required value={email} onChange={(e) => setEmail(e.target.value)} /></label>
        {mode === 'password' && <label className="crm-field">Şifrə<input className="crm-input" type="password" autoComplete="current-password" required value={password} onChange={(e) => setPassword(e.target.value)} /></label>}
        {mode === 'code-sent' && <label className="crm-field">E-poçta gələn kod<input className="crm-input" inputMode="numeric" autoComplete="one-time-code" required value={code} onChange={(e) => setCode(e.target.value)} /></label>}
        <button className="crm-btn primary" type="submit" disabled={busy}>{mode === 'code' ? 'Kod göndər' : 'Daxil ol'}</button>
        <button className="crm-btn" type="button" onClick={() => { setMode(mode === 'password' ? 'code' : 'password'); setError(null); }}>
          {mode === 'password' ? 'Şifrəsiz, e-poçt kodu ilə' : 'Şifrə ilə daxil ol'}
        </button>
      </form>
    </div>
  );
}
