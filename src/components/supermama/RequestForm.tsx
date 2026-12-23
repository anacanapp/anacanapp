// One-tap request: name and phone come from the profile, the person only confirms the consent. The pregnancy week or
// baby age is a separate opt-in (health data) and is not sent unless ticked.
import { useMemo, useState } from 'react';
import { CheckCircle2, Info } from 'lucide-react';
import { useAuth } from '@/hooks/useAuth';
import { useUserStore } from '@/store/userStore';
import { smApi } from '@/lib/supermama/app';
import { stageNote } from '@/lib/supermama/stage';
import type { SmRequestInput } from '@/lib/supermama/api';
import { fmt, smErrorText, useSm } from './SupermamaTool';

type Time = NonNullable<SmRequestInput['preferred_time']>;

export default function RequestForm({ serviceId, onDone }: { serviceId: string | null; onDone: () => void }) {
  const { t, catalog } = useSm();
  const { user } = useAuth();
  const store = useUserStore();
  const note = useMemo(() => stageNote({ lifeStage: store.lifeStage, dueDate: store.dueDate, babyBirthDate: store.babyBirthDate }, t),
    [store.lifeStage, store.dueDate, store.babyBirthDate, t]);
  const [service, setService] = useState<string>(serviceId ?? '');
  const [name, setName] = useState(store.name ?? '');
  const [phone, setPhone] = useState(user?.phone ? `+${user.phone.replace(/^\+/, '')}` : '');
  const [pref, setPref] = useState<'call' | 'whatsapp'>('call');
  const [time, setTime] = useState<Time>('any');
  const [message, setMessage] = useState('');
  const [shareStage, setShareStage] = useState(false);
  const [consent, setConsent] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [sent, setSent] = useState(false);

  if (sent) {
    return (
      <div className="sm-card sm-col" style={{ alignItems: 'center', textAlign: 'center', padding: 28 }}>
        <CheckCircle2 size={40} style={{ color: 'var(--a-green-ink)' }} />
        <b style={{ fontSize: 17, color: 'var(--a-ink)' }}>{t.sent_title}</b>
        <p className="sm-small">{t.sent_text}</p>
        <button type="button" className="sm-btn soft" onClick={onDone}>{t.close}</button>
      </div>
    );
  }

  const submit = async () => {
    setBusy(true); setError(null);
    try {
      await smApi.request({
        name: name.trim(), phone: phone.trim(), service_id: service || null, contact_pref: pref, preferred_time: time,
        message: message.trim() || undefined, stage_note: shareStage && note ? note : undefined, share_stage: shareStage && !!note,
      });
      setSent(true);
    } catch (e) { setError(smErrorText(t, e)); }
    setBusy(false);
  };

  const times: Array<[Time, string]> = [['any', t.time_any], ['morning', t.time_morning], ['afternoon', t.time_afternoon], ['evening', t.time_evening]];
  return (
    <div className="sm-wrap">
      <div className="sm-card sm-col">
        <p className="sm-small">{t.request_sub}</p>
        {!!catalog.services?.length && (
          <label className="sm-field">{t.services}
            <select className="sm-select" value={service} onChange={(e) => setService(e.target.value)}>
              <option value="">{t.service_any}</option>
              {catalog.services.map((s) => <option key={s.id} value={s.id}>{s.title}</option>)}
            </select>
          </label>
        )}
        <label className="sm-field">{t.name}<input className="sm-input" value={name} maxLength={80} onChange={(e) => setName(e.target.value)} autoComplete="name" /></label>
        <label className="sm-field">{t.phone}<input className="sm-input" value={phone} maxLength={24} inputMode="tel" placeholder={t.phone_hint} onChange={(e) => setPhone(e.target.value)} autoComplete="tel" /></label>
        <div className="sm-field">{t.contact_pref}
          <div className="sm-seg">
            <button type="button" className={`sm-chip ${pref === 'call' ? 'on' : ''}`} onClick={() => setPref('call')}>{t.pref_call}</button>
            <button type="button" className={`sm-chip ${pref === 'whatsapp' ? 'on' : ''}`} onClick={() => setPref('whatsapp')}>{t.pref_whatsapp}</button>
          </div>
        </div>
        <div className="sm-field">{t.preferred_time}
          <div className="sm-seg">
            {times.map(([key, label]) => <button key={key} type="button" className={`sm-chip ${time === key ? 'on' : ''}`} onClick={() => setTime(key)}>{label}</button>)}
          </div>
        </div>
        <label className="sm-field">{t.message}<textarea className="sm-textarea" value={message} maxLength={1000} onChange={(e) => setMessage(e.target.value)} /></label>
        {note && <label className="sm-check"><input type="checkbox" checked={shareStage} onChange={(e) => setShareStage(e.target.checked)} />{fmt(t.share_stage, { note })}</label>}
        <label className="sm-check"><input type="checkbox" checked={consent} onChange={(e) => setConsent(e.target.checked)} />{t.consent_contact}</label>
        {error && <p className="sm-error">{error}</p>}
        <button type="button" className="sm-btn block" disabled={busy || !consent || !name.trim() || !phone.trim()} onClick={() => void submit()}>
          {busy ? t.sending : t.send}
        </button>
      </div>
      <p className="sm-note"><Info size={14} />{t.disclaimer}</p>
    </div>
  );
}
