import { lazy, Suspense, useEffect, useState, type FormEvent } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import type { Session, SupabaseClient } from '@supabase/supabase-js';
import { AlertCircle, CalendarDays, Home, LogOut, Megaphone, PanelLeftClose, Settings, ShoppingBag, Users, UserSquare2 } from 'lucide-react';
import { smRpc, SmError, type SmClient } from '@/lib/supermama/api';
import logo from '@/supermama/assets/sm-logo.webp';
import { crmGate, sectionsFor, type CrmSection } from './access';
import { CrmContext, Initials, useCrm, type CrmMe } from './shared';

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

const COLLAPSE_KEY = 'supermama-crm-side-collapsed';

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

  if (session === undefined || (session && me.isLoading)) {
    return <div className="crm crm-loading" role="status"><span className="crm-spinner" /><span className="crm-sr">Yüklənir…</span></div>;
  }
  const gate = crmGate(!!session, me.data ?? null, me.error ? (me.error instanceof SmError ? me.error.code : 'SM_UNAVAILABLE') : null);
  if (gate.state === 'login') return <Login client={client} />;
  if (gate.state === 'denied' || gate.state === 'error') {
    return (
      <div className="crm crm-login">
        <div className="crm-card">
          <span className="crm-login-logo"><img src={logo} alt="Supermama" /></span>
          <h2>{gate.state === 'denied' ? 'Girişiniz yoxdur' : 'Yüklənmədi'}</h2>
          <p className="crm-muted">{gate.state === 'denied'
            ? 'Bu Anacan hesabı Supermama komandasına əlavə olunmayıb. Giriş Anacan administratoru tərəfindən verilir.'
            : 'Bir az sonra yenidən yoxlayın.'}</p>
          <button className="crm-btn" onClick={() => void client.auth.signOut()}>Başqa hesabla daxil ol</button>
          <div className="crm-login-foot">Supermama CRM · Anacan ilə</div>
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
  const open = (id: CrmSection) => { setSection(id); window.history.replaceState(null, '', `#${id}`); window.scrollTo(0, 0); };
  const [collapsed, setCollapsed] = useState(() => { try { return localStorage.getItem(COLLAPSE_KEY) === '1'; } catch { return false; } });
  const toggle = () => setCollapsed((v) => { try { localStorage.setItem(COLLAPSE_KEY, v ? '0' : '1'); } catch { /* private mode */ } return !v; });
  const View = { today: Today, clients: Clients, calendar: Calendar, sales: Sales, promo: Promo, team: Team, settings: SettingsView }[section];
  const roleLabel = { owner: 'Sahib', manager: 'Menecer', trainer: 'Təlimçi', admin: 'Anacan admin' }[ctx.me.role];
  return (
    <div className={`crm crm-shell ${collapsed ? 'collapsed' : ''}`}>
      <nav className="crm-side" aria-label="CRM">
        <div className="crm-brand"><img src={logo} alt="Supermama" /><div><b>Supermama</b><small>CRM · Anacan</small></div></div>
        {allowed.map((id) => {
          const Icon = SECTION_META[id].icon;
          return (
            <button key={id} className={`crm-nav ${section === id ? 'on' : ''}`} aria-current={section === id ? 'page' : undefined} title={SECTION_META[id].label} onClick={() => open(id)}>
              <Icon size={18} /><span className="crm-nav-text">{SECTION_META[id].label}</span>
            </button>
          );
        })}
        <div className="crm-me">
          <div className="crm-user"><Initials name={ctx.me.name || roleLabel} small /><div><b>{ctx.me.name || '—'}</b><small>{roleLabel}</small></div></div>
          <button className="crm-nav" onClick={onSignOut} title="Çıxış"><LogOut size={17} /><span className="crm-nav-text">Çıxış</span></button>
          <button className="crm-nav crm-collapse" onClick={toggle} aria-pressed={collapsed} title={collapsed ? 'Menyunu aç' : 'Menyunu yığ'}>
            <PanelLeftClose size={17} /><span className="crm-nav-text">{collapsed ? 'Menyunu aç' : 'Menyunu yığ'}</span>
          </button>
          <div className="crm-powered">Anacan ilə</div>
        </div>
      </nav>
      <main className="crm-main">
        <div className="crm-content">
          <Suspense fallback={<div className="crm-pending" role="status"><span className="crm-spinner" />Yüklənir…</div>}><View onOpen={open} /></Suspense>
        </div>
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
        <span className="crm-login-logo"><img src={logo} alt="Supermama" /></span>
        <div>
          <h2>Supermama CRM</h2>
          <p className="crm-muted" style={{ marginTop: 6 }}>Anacan hesabınızla daxil olun. Giriş yalnız Supermama komandası və Anacan administratorları üçündür.</p>
        </div>
        {error && <div className="crm-msg err" role="alert" style={{ margin: 0 }}><AlertCircle size={16} /><span>{error}</span></div>}
        <label className="crm-field">E-poçt<input className="crm-input" type="email" autoComplete="username" required value={email} onChange={(e) => setEmail(e.target.value)} /></label>
        {mode === 'password' && <label className="crm-field">Şifrə<input className="crm-input" type="password" autoComplete="current-password" required value={password} onChange={(e) => setPassword(e.target.value)} /></label>}
        {mode === 'code-sent' && <label className="crm-field">E-poçta gələn kod<input className="crm-input" inputMode="numeric" autoComplete="one-time-code" required value={code} onChange={(e) => setCode(e.target.value)} /></label>}
        <button className="crm-btn primary block" type="submit" disabled={busy}>{busy && <span className="crm-spinner" style={{ width: 16, height: 16, borderWidth: 2, borderColor: 'rgba(255,255,255,.4)', borderTopColor: '#fff' }} />}{mode === 'code' ? 'Kod göndər' : 'Daxil ol'}</button>
        <div className="crm-divider">və ya</div>
        <button className="crm-btn block" type="button" onClick={() => { setMode(mode === 'password' ? 'code' : 'password'); setError(null); }}>
          {mode === 'password' ? 'Şifrəsiz, e-poçt kodu ilə' : 'Şifrə ilə daxil ol'}
        </button>
        <div className="crm-login-foot">Supermama CRM · Anacan ilə</div>
      </form>
    </div>
  );
}
