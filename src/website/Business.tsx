import { useState } from 'react';
import { BookOpenCheck, Check, Download, Lock, MessagesSquare, ShieldCheck, Users } from 'lucide-react';
import { Arrow, Eyebrow } from './components';
import { useWebsite } from './context';
import { businessLanguage } from './routes';
import { BUSINESS_COPY, BUSINESS_PDF, type BusinessCopy } from './business-copy';
import './business.css';

/** anacan.az/az/biznes/, /ru/biznes/, /en/business/: Anacan Premium as part of an employer's benefits package.
 * The company pays, the employee's health data never reaches the employer. The form posts to the business-lead
 * function (stored in business_leads, team told by e-mail); when that fails it falls back to the visitor's mail app.
 * Photos: /website/images/biznes/ (generated illustrations, no real people; app-*.webp are real app screens with demo data).
 * HR dashboard: /website/biznes/panel/index.html (the static server needs the file name). */
const IMG = '/website/images/biznes/';
export const BUSINESS_LEAD_FUNCTION = 'https://api.anacan.az/functions/v1/business-lead';
const PANEL = '/website/biznes/panel/index.html';
const SAMPLE_MONTHS = [9, 22, 18, 14, 12, 11];

function Photo({ name, alt, width, height, eager = false }: { name: string; alt: string; width: number; height: number; eager?: boolean }) {
  return <img src={`${IMG}${name}.webp`} alt={alt} width={width} height={height} loading={eager ? 'eager' : 'lazy'} decoding="async"/>;
}

type FormState = { kind: 'idle' | 'sending' | 'sent' | 'error'; text?: string };

export async function sendBusinessLead(body: Record<string, unknown>, post: typeof fetch = fetch): Promise<'ok' | 'rate_limited' | 'failed'> {
  try {
    const response = await post(BUSINESS_LEAD_FUNCTION, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
    const data = await response.json().catch(() => null) as { ok?: boolean; error?: string } | null;
    if (response.ok && data?.ok === true) return 'ok';
    return data?.error === 'rate_limited' ? 'rate_limited' : 'failed';
  } catch { return 'failed'; }
}

function ReportSample({ c }: { c: BusinessCopy }) {
  const max = Math.max(...SAMPLE_MONTHS);
  return <figure className="biz-sample" aria-label={`${c.sample}: ${c.sampleNote}`}>
    <div className="biz-sample-top"><b>{c.sampleCompany}</b><span className="biz-sample-tag">{c.sample}</span></div>
    <div className="biz-sample-kpis">{c.sampleKpis.map(([value, label]) => <div key={label}><b>{value}</b><span>{label}</span></div>)}</div>
    <p className="biz-sample-h">{c.sampleMonths}</p>
    <div className="biz-sample-bars" aria-hidden="true">{SAMPLE_MONTHS.map((n, i) => <i key={i} style={{ height: `${Math.round(n / max * 100)}%` }}/>)}</div>
    <p className="biz-sample-h">{c.sampleStages}</p>
    <ul className="biz-sample-stages">{c.sampleStageRows.map(([label, n]) => <li key={label}><span>{label}</span><i style={{ width: `${Math.round(Number(n) / 86 * 100)}%` }}/><b>{n}</b></li>)}</ul>
    <figcaption>{c.sampleHidden}. {c.sampleNote}</figcaption>
  </figure>;
}

export default function BusinessPage() {
  const { href, route } = useWebsite();
  const language = businessLanguage(route.language);
  const c = BUSINESS_COPY[language];
  const [meeting, setMeeting] = useState(false);
  const [state, setState] = useState<FormState>({ kind: 'idle' });

  const send = async (event: React.FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const form = event.currentTarget;
    if (!form.reportValidity() || state.kind === 'sending') return;
    const v = new FormData(form), get = (key: string) => String(v.get(key) || '').trim();
    const lead = { company: get('company'), name: get('name'), role: get('role'), email: get('email'), phone: get('phone'), company_size: get('size'),
      wants_meeting: meeting, preferred_time: meeting ? get('time') : '', message: get('message'), language, source_page: window.location.pathname, website: get('website') };
    setState({ kind: 'sending' });
    const result = await sendBusinessLead(lead);
    if (result === 'ok') { form.reset(); setMeeting(false); setState({ kind: 'sent', text: c.sent }); return; }
    if (result === 'rate_limited') { setState({ kind: 'error', text: c.rateLimited }); return; }
    const size = c.sizes.find(([value]) => value === lead.company_size)?.[1] ?? lead.company_size;
    const body = [`${c.fCompany}: ${lead.company}`, `${c.fName}: ${lead.name}`, `${c.fRole}: ${lead.role}`, `${c.fEmail}: ${lead.email}`, `${c.fPhone}: ${lead.phone}`,
      `${c.fSize}: ${size}`, ...(meeting ? [`${c.fMeeting}: ${lead.preferred_time}`] : []), '', lead.message].join('\n');
    window.location.href = `mailto:info@anacan.az?subject=${encodeURIComponent(`${c.mailSubject}: ${lead.company}`)}&body=${encodeURIComponent(body)}`;
    setState({ kind: 'error', text: c.fallback });
  };

  return <div className="biz">
    <section className="biz-hero">
      <div className="biz-hero-text">
        <Eyebrow>{c.eyebrow}</Eyebrow>
        <h1>{c.title}<em>{c.titleEm}</em></h1>
        <p>{c.lead}</p>
        <div className="biz-actions"><a className="biz-primary" href="#teklif">{c.ctaOffer}<Arrow/></a><a className="biz-secondary" href="#nece-isleyir">{c.ctaHow}</a></div>
      </div>
      <figure className="biz-hero-media">
        <Photo name="hero" alt={c.heroAlt} width={1200} height={896} eager/>
        <figcaption className="biz-float"><ShieldCheck size={18} strokeWidth={1.8} aria-hidden="true"/><span><b>{c.floatTitle}</b>{c.floatText}</span></figcaption>
      </figure>
    </section>

    <ul className="biz-trust" aria-label={c.trustLabel}>
      {c.trust.map(([title, text], i) => { const Icon = [Users, Lock, MessagesSquare][i]; return <li key={title}><Icon size={20} strokeWidth={1.6} aria-hidden="true"/><span><b>{title}</b>{text}</span></li>; })}
    </ul>

    <section className="site-section">
      <div className="biz-heading"><Eyebrow>{c.stagesEyebrow}</Eyebrow><h2>{c.stagesTitle}</h2><p>{c.stagesLead}</p></div>
      <div className="biz-stages">{c.stages.map(item => <a className="biz-stage" key={item.kind} href={href(item.kind)}>
        <Photo name={item.img} alt={item.title} width={640} height={794}/>
        <div><h3>{item.title}</h3><p>{item.text}</p><span className="biz-more">{c.more}<Arrow diagonal/></span></div></a>)}</div>
    </section>

    <section className="site-section biz-split">
      <figure className="biz-split-media"><Photo name="return" alt={c.returnAlt} width={1264} height={848}/></figure>
      <div>
        <Eyebrow>{c.reasonsEyebrow}</Eyebrow><h2>{c.reasonsTitle}</h2>
        <ol className="biz-reasons">{c.reasons.map(([title, text]) => <li key={title}><h3>{title}</h3><p>{text}</p></li>)}</ol>
      </div>
    </section>

    <section className="site-section">
      <div className="biz-heading"><Eyebrow>{c.appEyebrow}</Eyebrow><h2>{c.appTitle}</h2><p>{c.appLead}</p></div>
      <div className="biz-screens">{c.screens.map(item => <figure key={item.img}><div className="biz-phone"><Photo name={item.img} alt={item.alt} width={600} height={1405}/></div><figcaption>{item.title}</figcaption></figure>)}</div>
      <p className="biz-note">{c.appNote}</p>
    </section>

    <section className="site-section" id="nece-isleyir">
      <div className="biz-heading"><Eyebrow>{c.stepsEyebrow}</Eyebrow><h2>{c.stepsTitle}</h2><p>{c.stepsLead}</p></div>
      <ol className="biz-steps">{c.steps.map(([title, text]) => <li key={title}><h3>{title}</h3><p>{text}</p></li>)}</ol>
    </section>

    <section className="site-section biz-report">
      <div>
        <Eyebrow>{c.reportEyebrow}</Eyebrow><h2>{c.reportTitle}</h2><p className="biz-report-lead">{c.reportLead}</p>
        <ul>{c.reportPoints.map(line => <li key={line}><Check size={16} strokeWidth={2} aria-hidden="true"/>{line}</li>)}</ul>
        <a className="biz-link" href={PANEL}>{c.panelLink}<Arrow diagonal/></a>
      </div>
      <ReportSample c={c}/>
    </section>

    <section className="site-section biz-privacy">
      <div className="biz-privacy-text">
        <ShieldCheck size={30} strokeWidth={1.5} aria-hidden="true"/>
        <h2>{c.privacyTitle}</h2>
        <p>{c.privacyText}</p>
        <ul>{c.privacyPoints.map(line => <li key={line}><Check size={16} strokeWidth={2} aria-hidden="true"/>{line}</li>)}</ul>
        <a className="biz-link" href={href('privacy')}>{c.privacyLink}<Arrow diagonal/></a>
      </div>
      <figure><Photo name="privacy" alt={c.privacyAlt} width={1000} height={747}/></figure>
    </section>

    <section className="site-section biz-medical">
      <BookOpenCheck size={30} strokeWidth={1.5} aria-hidden="true"/>
      <div><Eyebrow>{c.medicalEyebrow}</Eyebrow><h2>{c.medicalTitle}</h2><p>{c.medicalText}</p></div>
      <ul>{c.medicalPoints.map(line => <li key={line}><Check size={16} strokeWidth={2} aria-hidden="true"/>{line}</li>)}</ul>
      <a className="biz-link" href={href('editorial')}>{c.medicalLink}<Arrow diagonal/></a>
    </section>

    <section className="site-section">
      <div className="biz-heading"><Eyebrow>{c.packagesEyebrow}</Eyebrow><h2>{c.packagesTitle}</h2><p>{c.packagesLead}</p></div>
      <div className="biz-packages">{c.packages.map(item => <article className={`biz-package${item.highlight ? ' on' : ''}`} key={item.name}>
        {item.highlight && <span className="biz-badge">{c.recommended}</span>}
        <p className="biz-who">{item.who}</p><h3>{item.name}</h3><ul>{item.items.map(line => <li key={line}><Check size={16} strokeWidth={2} aria-hidden="true"/>{line}</li>)}</ul>
        <p className="biz-price">{item.price ?? c.onRequest}{item.priceNote && <small>{item.priceNote}</small>}</p>
        <a className={item.highlight ? 'biz-primary' : 'biz-secondary'} href="#teklif">{c.ctaOffer}<Arrow/></a></article>)}</div>
      <div className="biz-pdf"><div><b>{c.pdfTitle}</b><span>{c.pdfText}</span></div><a className="biz-secondary" href={BUSINESS_PDF[language]} download><Download size={18} strokeWidth={1.8} aria-hidden="true"/>{c.pdfButton}</a></div>
    </section>

    <section className="site-section biz-form-wrap" id="teklif">
      <div className="biz-form-intro"><Eyebrow>{c.formEyebrow}</Eyebrow><h2>{c.formTitle}</h2>
        <p>{c.formLead}</p>
        <ul>{c.formPoints.map(line => <li key={line}><Check size={16} strokeWidth={2} aria-hidden="true"/>{line}</li>)}</ul>
        <p className="biz-direct">{c.direct} <a href="mailto:info@anacan.az">info@anacan.az</a></p></div>
      {state.kind === 'sent' ? <div className="biz-form biz-form-done" role="status"><Check size={28} strokeWidth={2} aria-hidden="true"/><p>{state.text}</p></div> :
      <form className="biz-form" onSubmit={send}>
        <div className="biz-row"><div><label htmlFor="biz-company">{c.fCompany}</label><input id="biz-company" name="company" autoComplete="organization" maxLength={120} required/></div>
          <div><label htmlFor="biz-size">{c.fSize}</label><select id="biz-size" name="size" required defaultValue=""><option value="" disabled>{c.fChoose}</option>{c.sizes.map(([value, label]) => <option key={value} value={value}>{label}</option>)}</select></div></div>
        <div className="biz-row"><div><label htmlFor="biz-name">{c.fName}</label><input id="biz-name" name="name" autoComplete="name" maxLength={100} required/></div>
          <div><label htmlFor="biz-role">{c.fRole}</label><input id="biz-role" name="role" autoComplete="organization-title" maxLength={100}/></div></div>
        <div className="biz-row"><div><label htmlFor="biz-email">{c.fEmail}</label><input id="biz-email" name="email" type="email" autoComplete="email" maxLength={254} required/></div>
          <div><label htmlFor="biz-phone">{c.fPhone}</label><input id="biz-phone" name="phone" type="tel" autoComplete="tel" maxLength={30}/></div></div>
        <label className="biz-check"><input type="checkbox" checked={meeting} onChange={event => setMeeting(event.target.checked)}/>{c.fMeeting}</label>
        {meeting && <><label htmlFor="biz-time">{c.fTime}</label><input id="biz-time" name="time" maxLength={60} placeholder={c.fTimePlaceholder}/></>}
        <label htmlFor="biz-message">{c.fMessage}</label><textarea id="biz-message" name="message" rows={4} maxLength={2000}/>
        <div className="biz-hp" aria-hidden="true"><label htmlFor="biz-website">Website</label><input id="biz-website" name="website" tabIndex={-1} autoComplete="off"/></div>
        <button type="submit" className="biz-primary" disabled={state.kind === 'sending'}>{state.kind === 'sending' ? c.fSending : c.fSubmit}<Arrow diagonal/></button>
        <p className="biz-help">{c.fConsent}</p><p role="status" className="biz-help">{state.kind === 'error' ? state.text : ''}</p>
      </form>}
    </section>

    <section className="site-section"><div className="biz-ask-band"><div><b>{c.askTitle}</b><span>{c.askText}</span></div><a className="biz-secondary" href={href('businessAsk')}>{c.askCta}<Arrow diagonal/></a></div></section>

    <section className="site-section biz-faq">
      <div className="biz-heading"><Eyebrow>{c.faqEyebrow}</Eyebrow><h2>{c.faqTitle}</h2></div>
      <div className="site-faq-list">{c.faq.map(([question, answer]) => <details key={question}><summary>{question}<span aria-hidden="true">+</span></summary><p>{answer}</p></details>)}</div>
    </section>
  </div>;
}
