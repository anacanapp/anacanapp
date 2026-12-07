import { useMemo, useState } from 'react';
import { Check, Copy, Download, Lock, Mail, MessageCircle, Send, ShieldCheck, UserRound, Wallet } from 'lucide-react';
import { Arrow, Eyebrow } from './components';
import { useWebsite } from './context';
import { businessLanguage, sitePath, WEBSITE_ORIGIN } from './routes';
import { BUSINESS_PDF } from './business-copy';
import { ASK_LEAD_ROLE, BUSINESS_ASK_COPY, type BusinessAskCopy, type LetterTone } from './business-ask-copy';
import { sendBusinessLead } from './Business';
import './business.css';

/** anacan.az/az/biznes/sirketinize-teklif-edin/ (ru, en too): an employee suggests Anacan to their employer.
 * Way 1: a ready letter built on the visitor's device (copy, mailto, WhatsApp); nothing is sent to us.
 * Way 2: a form that posts to the business-lead function with role ASK_LEAD_ROLE, so the team contacts HR.
 * Way 3: the one-page PDF of the business page. Photos: /website/images/biznes/ask-*.webp (generated, no real people). */
const IMG = '/website/images/biznes/';

function Photo({ name, alt, width, height, eager = false }: { name: string; alt: string; width: number; height: number; eager?: boolean }) {
  return <img src={`${IMG}${name}.webp`} alt={alt} width={width} height={height} loading={eager ? 'eager' : 'lazy'} decoding="async"/>;
}

/** Letter for the given tone and fields; empty fields fall back to neutral wording inside the copy. */
export function buildLetter(c: BusinessAskCopy, tone: LetterTone, fields: { name: string; company: string; hr: string }, link: string) {
  const clean = (value: string) => value.replace(/\s+/g, ' ').trim().slice(0, 100);
  return c.letter[tone]({ name: clean(fields.name), company: clean(fields.company), hr: clean(fields.hr), link });
}

/** Message stored with an employee lead: HR contact, permission to name them, note. */
export function askLeadMessage(c: BusinessAskCopy, hr: string, shareName: boolean, note: string) {
  return [`${c.mHr}: ${hr || '—'}`, `${c.mShare}: ${shareName ? c.mYes : c.mNo}`, ...(note ? [`${c.mNote}: ${note}`] : [])].join('\n');
}

type FormState = { kind: 'idle' | 'sending' | 'sent' | 'error'; text?: string };

function LetterBuilder({ c, link }: { c: BusinessAskCopy; link: string }) {
  const [tone, setTone] = useState<LetterTone>('formal');
  const [fields, setFields] = useState({ name: '', company: '', hr: '' });
  const [copied, setCopied] = useState(false);
  const letter = useMemo(() => buildLetter(c, tone, fields, link), [c, tone, fields, link]);
  const set = (key: keyof typeof fields) => (event: React.ChangeEvent<HTMLInputElement>) => { setFields(value => ({ ...value, [key]: event.target.value })); setCopied(false); };
  const copy = async () => {
    try { await navigator.clipboard.writeText(letter.body); setCopied(true); window.setTimeout(() => setCopied(false), 2500); }
    catch { const area = document.getElementById('ask-letter-text') as HTMLTextAreaElement | null; area?.select(); }
  };
  const mailto = `mailto:?subject=${encodeURIComponent(letter.subject)}&body=${encodeURIComponent(letter.body)}`;
  const whatsapp = `https://wa.me/?text=${encodeURIComponent(letter.body)}`;
  return <div className="ask-letter">
    <div className="ask-letter-fields">
      <label htmlFor="ask-company">{c.lCompany}</label><input id="ask-company" value={fields.company} onChange={set('company')} maxLength={100} autoComplete="organization"/>
      <label htmlFor="ask-hr">{c.lHr} <small>{c.lOptional}</small></label><input id="ask-hr" value={fields.hr} onChange={set('hr')} maxLength={100}/>
      <label htmlFor="ask-name">{c.lName} <small>{c.lOptional}</small></label><input id="ask-name" value={fields.name} onChange={set('name')} maxLength={100} autoComplete="name"/>
      <p className="ask-label">{c.lTone}</p>
      <div className="ask-tones" role="radiogroup" aria-label={c.lTone}>{c.tones.map(([key, label]) =>
        <button type="button" key={key} role="radio" aria-checked={tone === key} className={tone === key ? 'on' : ''} onClick={() => { setTone(key); setCopied(false); }}>{label}</button>)}</div>
      <p className="biz-help">{c.lNote}</p>
    </div>
    <div className="ask-letter-preview">
      <label htmlFor="ask-letter-text" className="ask-label">{c.lPreview}</label>
      <textarea id="ask-letter-text" readOnly value={letter.body} rows={tone === 'formal' ? 17 : 8}/>
      <div className="ask-letter-actions">
        <button type="button" className="biz-primary" onClick={copy}>{copied ? <Check size={18} strokeWidth={2} aria-hidden="true"/> : <Copy size={18} strokeWidth={1.8} aria-hidden="true"/>}{copied ? c.lCopied : c.lCopy}</button>
        <a className="biz-secondary" href={mailto}><Mail size={18} strokeWidth={1.8} aria-hidden="true"/>{c.lEmail}</a>
        <a className="biz-secondary" href={whatsapp} target="_blank" rel="noopener noreferrer"><MessageCircle size={18} strokeWidth={1.8} aria-hidden="true"/>{c.lWhatsapp}</a>
      </div>
      <p role="status" className="ask-sr">{copied ? c.lCopied : ''}</p>
    </div>
  </div>;
}

export default function BusinessAskPage() {
  const { href, route } = useWebsite();
  const language = businessLanguage(route.language);
  const c = BUSINESS_ASK_COPY[language];
  const link = WEBSITE_ORIGIN + sitePath(language, 'business');
  const [shareName, setShareName] = useState(false);
  const [state, setState] = useState<FormState>({ kind: 'idle' });

  const send = async (event: React.FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const form = event.currentTarget;
    if (!form.reportValidity() || state.kind === 'sending') return;
    const v = new FormData(form), get = (key: string) => String(v.get(key) || '').trim();
    const message = askLeadMessage(c, get('hr'), shareName, get('note'));
    const lead = { company: get('company'), name: get('name'), role: ASK_LEAD_ROLE, email: get('email'), phone: '', company_size: get('size'),
      wants_meeting: false, preferred_time: '', message, language, source_page: window.location.pathname, website: get('website') };
    setState({ kind: 'sending' });
    const result = await sendBusinessLead(lead);
    if (result === 'ok') { form.reset(); setShareName(false); setState({ kind: 'sent', text: c.sent }); return; }
    if (result === 'rate_limited') { setState({ kind: 'error', text: c.rateLimited }); return; }
    const body = [`${c.fCompany}: ${lead.company}`, `${c.fName}: ${lead.name}`, `${c.fEmail}: ${lead.email}`, `${c.fSize}: ${lead.company_size || '—'}`, '', message].join('\n');
    window.location.href = `mailto:info@anacan.az?subject=${encodeURIComponent(`${c.mailSubject}: ${lead.company}`)}&body=${encodeURIComponent(body)}`;
    setState({ kind: 'error', text: c.fallback });
  };
  const wayHref = (target: string) => target === 'pdf' ? BUSINESS_PDF[language] : target;
  const WayIcon = [Send, UserRound, Download];

  return <div className="biz ask">
    <section className="biz-hero">
      <div className="biz-hero-text">
        <Eyebrow>{c.eyebrow}</Eyebrow>
        <h1>{c.title}<em>{c.titleEm}</em></h1>
        <p>{c.lead}</p>
        <div className="biz-actions"><a className="biz-primary" href="#mektub">{c.ctaLetter}<Arrow/></a><a className="biz-secondary" href="#biz-yazaq">{c.ctaForm}</a></div>
      </div>
      <figure className="biz-hero-media">
        <Photo name="ask-hero" alt={c.heroAlt} width={1200} height={896} eager/>
        <figcaption className="biz-float"><Send size={18} strokeWidth={1.8} aria-hidden="true"/><span><b>{c.floatTitle}</b>{c.floatText}</span></figcaption>
      </figure>
    </section>

    <ul className="biz-trust" aria-label={c.trustLabel}>
      {c.trust.map(([title, text], i) => { const Icon = [Wallet, Lock, ShieldCheck][i]; return <li key={title}><Icon size={20} strokeWidth={1.6} aria-hidden="true"/><span><b>{title}</b>{text}</span></li>; })}
    </ul>

    <section className="site-section">
      <div className="biz-heading"><Eyebrow>{c.waysEyebrow}</Eyebrow><h2>{c.waysTitle}</h2><p>{c.waysLead}</p></div>
      <ol className="ask-ways">{c.ways.map(([title, text, target], i) => { const Icon = WayIcon[i]; return <li key={title}>
        <a href={wayHref(target)} {...(target === 'pdf' ? { download: true } : {})}>
          <span className="ask-way-icon"><Icon size={22} strokeWidth={1.7} aria-hidden="true"/></span>
          <span className="ask-way-n">0{i + 1}</span><h3>{title}</h3><p>{text}</p><span className="biz-more">{[c.ctaLetter, c.ctaForm, c.pdfButton][i]}<Arrow diagonal/></span></a></li>; })}</ol>
    </section>

    <section className="site-section ask-letter-wrap" id="mektub">
      <div className="ask-letter-head">
        <div className="biz-heading"><Eyebrow>{c.letterEyebrow}</Eyebrow><h2>{c.letterTitle}</h2><p>{c.letterLead}</p></div>
        <figure className="ask-letter-photo"><Photo name="ask-email" alt={c.lAlt} width={1264} height={848}/></figure>
      </div>
      <LetterBuilder c={c} link={link}/>
    </section>

    <section className="site-section biz-split">
      <figure className="biz-split-media"><Photo name="ask-team" alt={c.whyAlt} width={1264} height={848}/></figure>
      <div>
        <Eyebrow>{c.whyEyebrow}</Eyebrow><h2>{c.whyTitle}</h2>
        <ol className="biz-reasons">{c.why.map(([title, text]) => <li key={title}><h3>{title}</h3><p>{text}</p></li>)}</ol>
      </div>
    </section>

    <section className="site-section ask-company">
      <figure><Photo name="ask-hr" alt={c.companyAlt} width={640} height={794}/></figure>
      <div>
        <Eyebrow>{c.companyEyebrow}</Eyebrow><h2>{c.companyTitle}</h2><p className="biz-report-lead">{c.companyLead}</p>
        <ul>{c.companyPoints.map(line => <li key={line}><Check size={16} strokeWidth={2} aria-hidden="true"/>{line}</li>)}</ul>
        <p className="ask-price">{c.companyPrice}</p>
        <div className="biz-actions"><a className="biz-secondary" href={href('business')}>{c.companyLink}<Arrow diagonal/></a>
          <a className="biz-secondary" href={BUSINESS_PDF[language]} download><Download size={18} strokeWidth={1.8} aria-hidden="true"/>{c.pdfButton}</a></div>
      </div>
    </section>

    <section className="site-section ask-father">
      <div>
        <Eyebrow>{c.fatherEyebrow}</Eyebrow><h2>{c.fatherTitle}</h2><p>{c.fatherText}</p>
        <div className="biz-actions"><a className="biz-primary" href="#mektub">{c.ctaLetter}<Arrow/></a><a className="ask-link" href={href('partner')}>{c.fatherCta}<Arrow diagonal/></a></div>
      </div>
      <figure><Photo name="ask-father" alt={c.fatherAlt} width={640} height={794}/></figure>
    </section>

    <section className="site-section biz-form-wrap" id="biz-yazaq">
      <div className="biz-form-intro"><Eyebrow>{c.formEyebrow}</Eyebrow><h2>{c.formTitle}</h2>
        <p>{c.formLead}</p>
        <ul>{c.formPoints.map(line => <li key={line}><Check size={16} strokeWidth={2} aria-hidden="true"/>{line}</li>)}</ul></div>
      {state.kind === 'sent' ? <div className="biz-form biz-form-done" role="status"><Check size={28} strokeWidth={2} aria-hidden="true"/><p>{state.text}</p></div> :
      <form className="biz-form" onSubmit={send}>
        <div className="biz-row"><div><label htmlFor="ask-f-name">{c.fName}</label><input id="ask-f-name" name="name" autoComplete="name" maxLength={100} required/></div>
          <div><label htmlFor="ask-f-email">{c.fEmail}</label><input id="ask-f-email" name="email" type="email" autoComplete="email" maxLength={254} required/></div></div>
        <div className="biz-row"><div><label htmlFor="ask-f-company">{c.fCompany}</label><input id="ask-f-company" name="company" autoComplete="organization" maxLength={120} required/></div>
          <div><label htmlFor="ask-f-size">{c.fSize}</label><select id="ask-f-size" name="size" defaultValue=""><option value="">{c.fChoose}</option>{c.sizes.map(([value, label]) => <option key={value} value={value}>{label}</option>)}</select></div></div>
        <label htmlFor="ask-f-hr">{c.fHr}</label><input id="ask-f-hr" name="hr" maxLength={200} placeholder={c.fHrPlaceholder}/>
        <label htmlFor="ask-f-note" className="ask-gap">{c.fNote}</label><textarea id="ask-f-note" name="note" rows={3} maxLength={1500}/>
        <label className="biz-check"><input type="checkbox" checked={shareName} onChange={event => setShareName(event.target.checked)}/>{c.fShareName}</label>
        <div className="biz-hp" aria-hidden="true"><label htmlFor="ask-f-website">Website</label><input id="ask-f-website" name="website" tabIndex={-1} autoComplete="off"/></div>
        <button type="submit" className="biz-primary" disabled={state.kind === 'sending'}>{state.kind === 'sending' ? c.fSending : c.fSubmit}<Arrow diagonal/></button>
        <p className="biz-help">{c.fConsent}</p><p role="status" className="biz-help">{state.kind === 'error' ? state.text : ''}</p>
      </form>}
    </section>

    <section className="site-section biz-privacy ask-privacy">
      <div className="biz-privacy-text">
        <ShieldCheck size={30} strokeWidth={1.5} aria-hidden="true"/>
        <h2>{c.privacyTitle}</h2>
        <p>{c.privacyText}</p>
        <ul>{c.privacyPoints.map(line => <li key={line}><Check size={16} strokeWidth={2} aria-hidden="true"/>{line}</li>)}</ul>
      </div>
    </section>

    <section className="site-section biz-faq">
      <div className="biz-heading"><Eyebrow>{c.faqEyebrow}</Eyebrow><h2>{c.faqTitle}</h2></div>
      <div className="site-faq-list">{c.faq.map(([question, answer]) => <details key={question}><summary>{question}<span aria-hidden="true">+</span></summary><p>{answer}</p></details>)}</div>
    </section>

    <section className="site-section ask-end">
      <h2>{c.endTitle}</h2><p>{c.endText}</p>
      <div className="biz-actions"><a className="biz-primary" href="#mektub">{c.endCta}<Arrow/></a><a className="biz-secondary" href="#biz-yazaq">{c.endSecondary}</a></div>
    </section>
  </div>;
}
