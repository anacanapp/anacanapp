import { createContext, useContext, useState, type ReactNode } from 'react';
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
  const view: ReactNode = notice ? <div className={`crm-msg ${notice.ok ? 'ok' : 'err'}`} role="status">{notice.text}</div> : null;
  return { view, ok: (text: string) => setNotice({ ok: true, text }), fail: (error: unknown) => setNotice({ ok: false, text: crmError(error) }),
    error: (text: string) => setNotice({ ok: false, text }), clear: () => setNotice(null) };
}

export const azn = (value: number | string | null | undefined) => `${Number(value ?? 0).toFixed(2)} ₼`;
export const dt = (value: string | null | undefined, withTime = true) => value
  ? new Date(value).toLocaleString('az-Latn-AZ', withTime ? { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' } : { day: 'numeric', month: 'short', year: 'numeric' })
  : '—';
export const telHref = (phone: string) => `tel:${phone.replace(/[^\d+]/g, '')}`;
export const waHref = (phone: string, text = '') => `https://wa.me/${phone.replace(/\D/g, '')}${text ? `?text=${encodeURIComponent(text)}` : ''}`;

export function ContactButtons({ phone, name }: { phone: string | null; name?: string }) {
  if (!phone) return null;
  const greeting = `Salam${name ? `, ${name}` : ''}! Supermama-dan yazırıq, müraciətiniz üçün təşəkkür edirik.`;
  return (
    <span className="crm-row">
      <a className="crm-btn" href={telHref(phone)}>Zəng</a>
      <a className="crm-btn wa" href={waHref(phone, greeting)} target="_blank" rel="noreferrer">WhatsApp</a>
    </span>
  );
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
        <label key={lang.id} className="crm-row" style={{ alignItems: 'flex-start' }}>
          <span className="crm-tag" style={{ minWidth: 34, textAlign: 'center' }}>{lang.label}</span>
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
      <div className="crm-row">
        {value && <img src={value} alt="" className="crm-avatar" style={{ objectFit: 'cover' }} />}
        <input type="file" accept="image/jpeg,image/png,image/webp" onChange={(e) => void pick(e.target.files?.[0])} disabled={progress !== null} />
        {value && <button type="button" className="crm-btn" onClick={() => onChange(null)}>Sil</button>}
      </div>
      {progress !== null && <div className="crm-progress"><span style={{ width: `${Math.round(progress * 100)}%` }} /></div>}
      {error && <div className="crm-msg err">{error}</div>}
      <p className="crm-muted">Uşaq qidası şüşəsi və ya süni qida təsviri olmasın.</p>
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
