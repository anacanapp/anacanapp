// Website request form (iframe page on super.anacan.az, loaded by /widget/embed.js). Plain DOM, no React, small.
// Every visible string is set with textContent; nothing from the network is rendered as HTML.
import { functionsUrl } from '../config';
import { framingAllowed, parentOriginOf, WIDGET_TEXT, widgetErrorText, widgetLang } from './logic';

interface Service { id: string; title: Record<string, string> }
interface Config { enabled: boolean; services: Service[]; origins: string[] }

const lang = widgetLang(window.location.search);
const t = WIDGET_TEXT[lang];
const root = document.getElementById('sm-widget') as HTMLElement;
document.documentElement.lang = lang;

const style = document.createElement('style');
style.textContent = `
  body{margin:0;font-family:Inter,system-ui,-apple-system,'Segoe UI',sans-serif;color:#1f2933;background:transparent}
  form,.box{background:#fff;border:1px solid #e3e8ee;border-radius:16px;padding:18px;display:flex;flex-direction:column;gap:10px}
  h1{font-size:18px;margin:0} p{margin:0;font-size:13.5px;color:#5f6b76}
  label{display:flex;flex-direction:column;gap:4px;font-size:12.5px;font-weight:700;color:#5f6b76}
  input,select,textarea{font:inherit;font-size:14px;border:1px solid #d5dce3;border-radius:10px;padding:9px 10px;color:#1f2933;background:#fff}
  textarea{min-height:70px;resize:vertical} .row{display:flex;gap:8px;flex-wrap:wrap} .row label{flex:1;min-width:120px}
  .check{flex-direction:row;align-items:flex-start;gap:8px;font-weight:500;color:#1f2933}
  .check input{margin-top:3px} button{height:44px;border:0;border-radius:12px;background:#1e88c8;color:#fff;font-weight:800;font-size:15px;cursor:pointer}
  button:disabled{opacity:.6} .err{background:#fde8ea;color:#b42335;border-radius:10px;padding:8px 10px;font-size:13px;font-weight:600}
  .ok{background:#e3f5ea;color:#1c7a4d;border-radius:10px;padding:12px;font-weight:700}
  .hp{position:absolute;left:-10000px;width:1px;height:1px;overflow:hidden} small{font-size:11.5px;color:#8a96a3}`;
document.head.appendChild(style);

function el<K extends keyof HTMLElementTagNameMap>(tag: K, props: Partial<HTMLElementTagNameMap[K]> = {}, ...children: Array<Node | string>): HTMLElementTagNameMap[K] {
  const node = Object.assign(document.createElement(tag), props);
  children.forEach((child) => node.append(child));
  return node;
}

function reportHeight() {
  if (window.parent !== window) window.parent.postMessage({ type: 'supermama-widget-height', height: document.body.scrollHeight + 4 }, '*');
}
new ResizeObserver(reportHeight).observe(document.body);

function message(text: string, kind: 'err' | 'ok') {
  root.replaceChildren(el('div', { className: 'box' }, el('div', { className: kind, textContent: text })));
}

function option(value: string, text: string) { return el('option', { value, textContent: text }); }

function render(config: Config) {
  const name = el('input', { name: 'name', required: true, maxLength: 80, autocomplete: 'name' });
  const phone = el('input', { name: 'phone', required: true, type: 'tel', inputMode: 'tel', placeholder: '+994 50 000 00 00', autocomplete: 'tel', maxLength: 30 });
  const email = el('input', { name: 'email', type: 'email', maxLength: 254, autocomplete: 'email' });
  const service = el('select', { name: 'service' }, option('', t.any_service), ...config.services.map((s) => option(s.id, s.title[lang] || s.title.az || '')));
  const contact = el('select', { name: 'contact' }, option('call', t.call), option('whatsapp', t.whatsapp));
  const time = el('select', { name: 'time' }, option('any', t.any), option('morning', t.morning), option('afternoon', t.afternoon), option('evening', t.evening));
  const note = el('textarea', { name: 'message', maxLength: 1000 });
  const consent = el('input', { type: 'checkbox', required: true });
  // Honeypot: hidden from people (and from screen readers); bots fill it in.
  const company = el('input', { name: 'company', tabIndex: -1, autocomplete: 'off' });
  const honeypot = el('label', { className: 'hp' }, 'Company', company);
  honeypot.setAttribute('aria-hidden', 'true');
  const error = el('div', { className: 'err', hidden: true });
  const send = el('button', { type: 'submit', textContent: t.send });

  const form = el('form', { noValidate: false },
    el('h1', { textContent: t.title }), el('p', { textContent: t.intro }), error,
    el('label', {}, t.name, name), el('label', {}, t.phone, phone), el('label', {}, t.email, email),
    ...(config.services.length ? [el('label', {}, t.service, service)] : []),
    el('div', { className: 'row' }, el('label', {}, t.contact, contact), el('label', {}, t.time, time)),
    el('label', {}, t.message, note), honeypot,
    el('label', { className: 'check' }, consent, el('span', { textContent: t.consent })),
    send, el('small', { textContent: t.disclaimer }), el('small', { textContent: `Supermama · ${t.powered}` }));

  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    error.hidden = true;
    if (!consent.checked) { error.textContent = t.err_consent; error.hidden = false; return; }
    send.disabled = true; send.textContent = t.sending;
    try {
      const response = await fetch(functionsUrl('supermama-widget'), {
        method: 'POST', headers: { 'content-type': 'application/json' }, credentials: 'omit',
        body: JSON.stringify({ name: name.value, phone: phone.value, email: email.value, service_id: service.value, contact_pref: contact.value,
          preferred_time: time.value, message: note.value, consent: true, company: company.value }),
      });
      const result = await response.json().catch(() => ({})) as { ok?: boolean; error?: string };
      if (result.ok) { message(t.done, 'ok'); return; }
      error.textContent = widgetErrorText(result.error, t); error.hidden = false;
    } catch {
      error.textContent = t.err_generic; error.hidden = false;
    }
    send.disabled = false; send.textContent = t.send;
  });
  root.replaceChildren(form);
}

async function start() {
  try {
    const response = await fetch(functionsUrl('supermama-widget'), { credentials: 'omit' });
    const config = await response.json() as Config;
    const parent = parentOriginOf(window.location.ancestorOrigins, document.referrer);
    if (!framingAllowed(parent, window.parent === window, Array.isArray(config.origins) ? config.origins : [])) { message(t.err_frame, 'err'); return; }
    if (!config.enabled) { message(t.err_off, 'err'); return; }
    render({ enabled: true, services: Array.isArray(config.services) ? config.services : [], origins: config.origins ?? [] });
  } catch {
    message(t.err_generic, 'err');
  }
}

void start();
