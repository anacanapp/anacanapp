import { createContext, Fragment, useContext, useEffect, useId, useRef, useState, type FormEvent, type ReactNode } from 'react';
import { AlertCircle, CheckCircle2, CircleDashed, HelpCircle, MessageCircle, Phone, X } from 'lucide-react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import type { SupabaseClient } from '@supabase/supabase-js';
import { smInvoke, smRpc, SmError, type SmClient } from '@/lib/supermama/api';
import type { CrmRole } from './access';
import { fileExt, IMAGE_TYPES, uploadToSignedUrl } from './upload';

export interface CrmMe {
  role: CrmRole; user_id: string; name: string;
  partner: { id: string; name: string; phone: string | null; whatsapp: string | null; address: string | null; instagram: string | null;
    working_hours: Record<string, string>; sla_minutes: number; website_origins: string[] };
  flags: Record<string, boolean>;
}

interface CrmContextValue { client: SupabaseClient; me: CrmMe; apikey: string }
export const CrmContext = createContext<CrmContextValue | null>(null);
export function useCrm(): CrmContextValue {
  const value = useContext(CrmContext);
  if (!value) throw new Error('useCrm outside CRM');
  return value;
}
export const isManager = (role: CrmRole) => role !== 'trainer';

export function useCrmRpc() {
  const { client } = useCrm();
  return <T,>(name: string, args?: Record<string, unknown>) => smRpc<T>(client as unknown as SmClient, name, args);
}
export function useCrmFunction() {
  const { client } = useCrm();
  return <T,>(body: Record<string, unknown>) => smInvoke<T>(client as unknown as SmClient, 'supermama-crm', body);
}

export function useCrmQuery<T>(name: string, args?: Record<string, unknown>, enabled = true) {
  const rpc = useCrmRpc();
  return useQuery({ queryKey: ['crm', name, args ?? null], queryFn: () => rpc<T>(name, args), enabled, staleTime: 15_000 });
}
export function useCrmRefresh() {
  const queryClient = useQueryClient();
  return () => { void queryClient.invalidateQueries({ queryKey: ['crm'] }); };
}

/** Azerbaijani message for a server refusal code. */
export function crmError(error: unknown): string {
  const code = error instanceof SmError ? error.code : error instanceof Error ? error.message : '';
  const messages: Record<string, string> = {
    SM_MANAGER_ONLY: 'Bu əməliyyat yalnız sahib və menecer üçündür.',
    SM_STAFF_ONLY: 'Bu hesabın CRM-ə girişi yoxdur.',
    SM_PHONE_INVALID: 'Telefon nömrəsi düzgün deyil.',
    SM_MEDICAL_REVIEW_REQUIRED: 'Kursu dərc etmək üçün Anacan tərəfindən tibbi rəy qeyd olunmalıdır.',
    SM_NO_LESSONS: 'Kursda heç bir dərs yoxdur.',
    SM_LESSON_WITHOUT_VIDEO: 'Bütün dərslərə video yüklənməlidir.',
    SM_TITLE_PLACEHOLDER: 'Kursun adını yazın.',
    SM_LESSON_NOT_DELETABLE: 'Dərc olunmuş kursdan dərs silinmir. Əvvəlcə kursu dərcdən çıxarın.',
    SM_PATH_INVALID: 'Fayl yolu uyğun deyil. Yenidən yükləyin.',
    SM_UPLOAD_MISSING: 'Fayl serverdə tapılmadı. Yenidən yükləyin.',
    SM_FEATURE_OFF: 'Bu funksiya Anacan tərəfindən hələ açılmayıb.',
    SM_TOO_MANY_PENDING: 'Təsdiq gözləyən 5 sorğu var. Cavabı gözləyin.',
    SM_ORIGIN_INVALID: 'Sayt ünvanı https://domen.az formasında olmalıdır.',
    SM_RANGE_INVALID: 'Tarix aralığı düzgün deyil.',
    SM_SOURCE_INVALID: 'Mənbə seçin.',
    UPLOAD_NETWORK: 'Yükləmə kəsildi. İnterneti yoxlayıb yenidən cəhd edin.',
  };
  if (/duplicate|unique/i.test(code)) return 'Bu kod artıq var.';
  return messages[code] ?? (code.startsWith('UPLOAD_') ? 'Yükləmə alınmadı.' : 'Alınmadı. Yenidən yoxlayın.');
}

export function useNotice() {
  const [notice, setNotice] = useState<{ ok: boolean; text: string } | null>(null);
  const view: ReactNode = notice
    ? <div className={`crm-msg ${notice.ok ? 'ok' : 'err'}`} role="status">{notice.ok ? <CheckCircle2 size={16} /> : <AlertCircle size={16} />}<span>{notice.text}</span></div>
    : null;
  return { view, ok: (text: string) => setNotice({ ok: true, text }), fail: (error: unknown) => setNotice({ ok: false, text: crmError(error) }),
    error: (text: string) => setNotice({ ok: false, text }), clear: () => setNotice(null) };
}

/** Money in the az format: 1 234,50 ₼ (comma decimals, non-breaking thin groups). */
export const azn = (value: number | string | null | undefined) => {
  const n = Number(value ?? 0);
  const [int, dec] = Math.abs(Number.isFinite(n) ? n : 0).toFixed(2).split('.');
  return `${n < 0 ? '−' : ''}${int.replace(/\B(?=(\d{3})+(?!\d))/g, '\u00a0')},${dec}\u00a0₼`;
};
export const dt = (value: string | null | undefined, withTime = true) => value
  ? new Date(value).toLocaleString('az-Latn-AZ', withTime ? { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' } : { day: 'numeric', month: 'short', year: 'numeric' })
  : '—';
export const telHref = (phone: string) => `tel:${phone.replace(/[^\d+]/g, '')}`;
export const waHref = (phone: string, text = '') => `https://wa.me/${phone.replace(/\D/g, '')}${text ? `?text=${encodeURIComponent(text)}` : ''}`;

/** Call and WhatsApp: quiet icon buttons in rows, labelled buttons where there is room. */
export function ContactButtons({ phone, name, labels = false, size }: { phone: string | null; name?: string; labels?: boolean; size?: 'sm' }) {
  if (!phone) return null;
  const greeting = `Salam${name ? `, ${name}` : ''}! Supermama-dan yazırıq, müraciətiniz üçün təşəkkür edirik.`;
  const cls = `crm-btn ${labels ? '' : 'icon'} ${size ?? ''}`;
  return (
    <span className="crm-row" style={{ gap: 6, flexWrap: 'nowrap' }}>
      <a className={cls} href={telHref(phone)} aria-label={`Zəng: ${phone}`} title={`Zəng: ${phone}`}><Phone size={15} />{labels && 'Zəng'}</a>
      <a className={`${cls} wa`} href={waHref(phone, greeting)} target="_blank" rel="noreferrer" aria-label="WhatsApp" title="WhatsApp"><MessageCircle size={15} />{labels && 'WhatsApp'}</a>
    </span>
  );
}

/** Placeholder for something the team still has to agree on. Never shows the raw {{NEEDED}} marker. */
export function Needed({ topic }: { topic?: string }) {
  const tip = topic ? `Razılaşdırılmalıdır: ${topic}` : 'Razılaşdırılmalıdır';
  return <span className="crm-needed" title={tip}><CircleDashed size={12} aria-hidden />Razılaşdırılmalıdır{topic && <span className="crm-sr">: {topic}</span>}</span>;
}

const MARKER = /\{\{\s*NEEDED(?::\s*([^}]*))?\}\}|\[CONFIRMED\]|\[VERIFY:?\s*([^\]]*)\]/g;
/** Renders text with status markers ({{NEEDED: x}}, [CONFIRMED], [VERIFY: x]) as chips. The data itself is untouched. */
export function Txt({ children }: { children: string | null | undefined }) {
  const text = children ?? '';
  if (!text.includes('{{') && !text.includes('[')) return <>{text}</>;
  const parts: ReactNode[] = [];
  let last = 0;
  for (const m of text.matchAll(MARKER)) {
    const at = m.index ?? 0;
    if (at > last) parts.push(text.slice(last, at));
    if (m[0].startsWith('{{')) parts.push(<Needed key={at} topic={m[1]?.trim() || undefined} />);
    else if (m[0] === '[CONFIRMED]') parts.push(<span key={at} className="crm-tag green dot">Təsdiqlənib</span>);
    else parts.push(<Fragment key={at}><span className="crm-tag amber dot">Yoxlanılmalıdır</span>{m[2] ? ` ${m[2].trim()}` : ''}</Fragment>);
    last = at + m[0].length;
  }
  if (last < text.length) parts.push(text.slice(last));
  return <>{parts}</>;
}

/** Small "?" button that opens the longer explanation. Click or keyboard; Escape and outside clicks close it. */
export function Help({ children, label = 'Ətraflı' }: { children: ReactNode; label?: string }) {
  const [open, setOpen] = useState(false);
  const id = useId();
  const box = useRef<HTMLSpanElement>(null);
  useEffect(() => {
    if (!open) return undefined;
    const onDown = (e: MouseEvent) => { if (!box.current?.contains(e.target as Node)) setOpen(false); };
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape') setOpen(false); };
    document.addEventListener('mousedown', onDown);
    document.addEventListener('keydown', onKey);
    return () => { document.removeEventListener('mousedown', onDown); document.removeEventListener('keydown', onKey); };
  }, [open]);
  return (
    <span className="crm-help" ref={box}>
      <button type="button" aria-label={label} title={label} aria-expanded={open} aria-controls={id} onClick={() => setOpen((v) => !v)}><HelpCircle size={16} /></button>
      {open && <span id={id} role="note" className="crm-pop">{children}</span>}
    </span>
  );
}

/** Page top bar: title, today's date (or a subtitle) and the page actions. */
export function PageHeader({ title, sub, children }: { title: string; sub?: ReactNode; children?: ReactNode }) {
  const date = new Date().toLocaleDateString('az-Latn-AZ', { weekday: 'long', day: 'numeric', month: 'long' });
  return (
    <div className="crm-head">
      <div><h1>{title}</h1><span className="crm-sub">{sub ?? date}</span></div>
      {children && <div className="crm-actions">{children}</div>}
    </div>
  );
}

/** KPI tile: one big number and one short line; the long explanation goes into `help`. */
export function Kpi({ icon, tone = '', label, value, hint, help, action }: {
  icon: ReactNode; tone?: '' | 'amber' | 'green' | 'red' | 'grey'; label: string; value: ReactNode; hint?: ReactNode; help?: ReactNode; action?: ReactNode;
}) {
  return (
    <div className="crm-card crm-kpi-card">
      <div className="crm-kpi-label"><span className={`crm-kpi-icon ${tone}`}>{icon}</span><span className="t" title={label}>{label}</span>{help && <Help>{help}</Help>}</div>
      <div className="crm-kpi">{value}</div>
      {(hint || action) && <div className="crm-kpi-foot"><span className="crm-muted">{hint}</span>{action}</div>}
    </div>
  );
}

export function EmptyState({ icon, children }: { icon: ReactNode; children: ReactNode }) {
  return <div className="crm-empty"><span className="crm-empty-icon">{icon}</span><span>{children}</span></div>;
}

const initials = (name: string | null | undefined) => (name ?? '').trim().split(/\s+/).filter(Boolean).slice(0, 2).map((w) => w[0]?.toUpperCase()).join('') || '?';
export function Initials({ name, small = false }: { name: string | null | undefined; small?: boolean }) {
  return <span className={`crm-initials ${small ? 'sm' : ''}`} aria-hidden>{initials(name)}</span>;
}

/**
 * A form shown as a side drawer (modal dialog): focus moves in, Tab stays inside, Escape closes and focus returns.
 * With `inline` it renders as a normal card instead.
 */
export function Sheet({ title, sub, onClose, onSubmit, footer, children, inline = false, closeLabel = 'Bağla' }: {
  title: ReactNode; sub?: ReactNode; onClose?: () => void; onSubmit: (event: FormEvent) => void; footer: ReactNode; children: ReactNode; inline?: boolean; closeLabel?: string;
}) {
  const headingId = useId();
  const panel = useRef<HTMLFormElement>(null);
  const closeRef = useRef(onClose);
  closeRef.current = onClose;
  useEffect(() => {
    if (inline) return undefined;
    const before = document.activeElement as HTMLElement | null;
    const node = panel.current;
    const focusables = () => Array.from(node?.querySelectorAll<HTMLElement>('a[href], button:not([disabled]), input:not([disabled]):not([type=hidden]), select:not([disabled]), textarea:not([disabled])') ?? []);
    (focusables().find((el) => !el.closest('.crm-sheet-head')) ?? node)?.focus({ preventScroll: true });
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') { e.preventDefault(); closeRef.current?.(); return; }
      if (e.key !== 'Tab') return;
      const items = focusables();
      if (!items.length) return;
      const first = items[0]; const last = items[items.length - 1];
      if (e.shiftKey && document.activeElement === first) { e.preventDefault(); last.focus(); } else if (!e.shiftKey && document.activeElement === last) { e.preventDefault(); first.focus(); }
    };
    document.addEventListener('keydown', onKey);
    const overflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => { document.removeEventListener('keydown', onKey); document.body.style.overflow = overflow; before?.focus?.({ preventScroll: true }); };
  }, [inline]);
  const form = (
    <form ref={panel} className={inline ? 'crm-card crm-panel' : 'crm-sheet'} onSubmit={onSubmit} tabIndex={-1}
      {...(inline ? {} : { role: 'dialog', 'aria-modal': true, 'aria-labelledby': headingId })}>
      <div className={inline ? 'crm-card-head' : 'crm-sheet-head'}>
        <div style={{ minWidth: 0 }}><h2 id={headingId}>{title}</h2>{sub && <span className="crm-muted">{sub}</span>}</div>
        {onClose && !inline && <button type="button" className="crm-btn ghost icon" aria-label={closeLabel} title={closeLabel} onClick={onClose}><X size={18} /></button>}
      </div>
      <div className={inline ? 'crm-panel' : 'crm-sheet-body'}>{children}</div>
      <div className={inline ? 'crm-row' : 'crm-sheet-foot'}>{footer}</div>
    </form>
  );
  if (inline) return form;
  return <div className="crm-overlay" onMouseDown={(e) => { if (e.target === e.currentTarget) onClose?.(); }}>{form}</div>;
}

export const STAGES = [
  { id: 'new', label: 'Yeni', next: 'Əlaqə saxlanıldı' },
  { id: 'contacted', label: 'Əlaqə saxlanıldı', next: 'Dərsə yazıldı' },
  { id: 'scheduled', label: 'Dərsə yazıldı', next: 'Ödədi' },
  { id: 'paid', label: 'Ödədi', next: null },
  { id: 'lost', label: 'Alınmadı', next: null },
] as const;
export type Stage = typeof STAGES[number]['id'];
export const SOURCE_LABEL: Record<string, string> = {
  app: 'Anacan tətbiqi', widget: 'Sayt', instagram: 'Instagram', whatsapp: 'WhatsApp', call: 'Zəng', walk_in: 'Studiyaya gəlib', other: 'Digər',
};
export const TIME_LABEL: Record<string, string> = { morning: 'Səhər', afternoon: 'Gündüz', evening: 'Axşam', any: 'Fərq etməz' };

export interface Lead {
  id: string; user_id: string | null; source: string; service_id: string | null; service: string | null; name: string; phone: string | null; email: string | null;
  contact_pref: 'call' | 'whatsapp'; preferred_time: string | null; stage_note: string | null; message: string | null; stage: Stage; lost_reason: string | null;
  owner_staff_id: string | null; owner: string | null; next_step_at: string | null; notes: string | null; created_at: string; updated_at: string;
}

export type I18n = Partial<Record<'az' | 'ru' | 'en', string>>;
const LANGS: Array<{ id: keyof I18n; label: string }> = [{ id: 'az', label: 'AZ' }, { id: 'ru', label: 'RU' }, { id: 'en', label: 'EN' }];

/** Text in az (required) with optional ru / en; the app falls back to az for other languages. */
export function I18nField({ label, value, onChange, multiline = false, max }: { label: string; value: I18n; onChange: (next: I18n) => void; multiline?: boolean; max: number }) {
  return (
    <div className="crm-field">
      <span>{label}</span>
      {LANGS.map((lang) => (
        <label key={lang.id} className="crm-i18n">
          <span className="crm-tag" title={lang.id === 'az' ? 'Məcburi' : undefined}>{lang.label}</span>
          {multiline
            ? <textarea className="crm-textarea" maxLength={max} rows={3} value={value[lang.id] ?? ''} required={lang.id === 'az'}
                onChange={(e) => onChange({ ...value, [lang.id]: e.target.value })} />
            : <input className="crm-input" maxLength={max} value={value[lang.id] ?? ''} required={lang.id === 'az'}
                onChange={(e) => onChange({ ...value, [lang.id]: e.target.value })} />}
        </label>
      ))}
    </div>
  );
}

export type MediaKind = 'expert' | 'service' | 'course' | 'banner' | 'partner';

/** Picks an image, uploads it to the public media bucket through a signed URL and returns its public URL. */
export function ImagePicker({ kind, value, onChange, label = 'Şəkil' }: { kind: MediaKind; value: string | null; onChange: (url: string | null) => void; label?: string }) {
  const { apikey } = useCrm();
  const call = useCrmFunction();
  const [progress, setProgress] = useState<number | null>(null);
  const [error, setError] = useState<string | null>(null);
  const pick = async (file: File | undefined) => {
    if (!file) return;
    const ext = fileExt(file.name);
    if (!IMAGE_TYPES[ext]) { setError('Yalnız JPG, PNG və ya WEBP.'); return; }
    if (file.size > 5 * 1024 * 1024) { setError('Şəkil 5 MB-dan böyük olmamalıdır.'); return; }
    setError(null); setProgress(0);
    try {
      const target = await call<{ signed_url: string; public_url: string }>({ action: 'media_upload_url', kind, ext });
      await uploadToSignedUrl(target.signed_url, file, IMAGE_TYPES[ext], { apikey, onProgress: setProgress });
      onChange(target.public_url);
    } catch (e) { setError(crmError(e)); } finally { setProgress(null); }
  };
  return (
    <div className="crm-field">
      <span>{label}</span>
      <div className="crm-row" style={{ gap: 12 }}>
        {value && <img src={value} alt="" className="crm-avatar" style={{ objectFit: 'cover', borderRadius: 10, width: 56, height: 56 }} />}
        <input type="file" accept="image/jpeg,image/png,image/webp" onChange={(e) => void pick(e.target.files?.[0])} disabled={progress !== null} />
        {value && <button type="button" className="crm-btn ghost sm danger" onClick={() => onChange(null)}>Sil</button>}
      </div>
      {progress !== null && <div className="crm-progress"><span style={{ width: `${Math.round(progress * 100)}%` }} /></div>}
      {error && <div className="crm-msg err"><AlertCircle size={16} /><span>{error}</span></div>}
      <p className="crm-hint">Uşaq qidası şüşəsi və ya süni qida təsviri olmasın.</p>
    </div>
  );
}

/** datetime-local value (Baku wall clock in the browser) ↔ ISO string. */
export const toLocalInput = (iso: string | null | undefined) => {
  if (!iso) return '';
  const d = new Date(iso);
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
};
export const fromLocalInput = (value: string) => (value ? new Date(value).toISOString() : '');
