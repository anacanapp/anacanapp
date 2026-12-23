// One-page PDF of the business page for each of its languages: public/website/biznes/<name>.pdf.
// Run: CHROMIUM_PATH=... npx tsx scripts/website/business-onepager.ts   (uses the copy in src/website/business-copy.ts)
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { createRequire } from 'node:module';
import { BUSINESS_COPY, BUSINESS_PDF } from '../../src/website/business-copy';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const esc = (v: string) => v.replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));
const img = (name: string) => `data:image/webp;base64,${readFileSync(`public/website/images/biznes/${name}.webp`).toString('base64')}`;
const mark = `data:image/png;base64,${readFileSync('public/website/premium/account/mark-coral.png').toString('base64')}`;
const URLS = { az: 'anacan.az/az/biznes', ru: 'anacan.az/ru/biznes', en: 'anacan.az/en/business' } as const;

// Photos go in as JPEG (re-encoded in the browser) so the PDF stays small; Chromium keeps JPEG data as is.
let heroJpeg = '';
function html(code: keyof typeof BUSINESS_COPY) {
  const c = BUSINESS_COPY[code];
  return `<!doctype html><html lang="${code}"><head><meta charset="utf-8"><style>
@page{size:A4;margin:0}*{box-sizing:border-box}body{margin:0;font-family:Inter,"Segoe UI",Roboto,Arial,sans-serif;color:#2b2523;font-size:9.5pt;line-height:1.38}
.page{width:210mm;height:297mm;padding:10mm 12mm 8mm;display:flex;flex-direction:column;gap:3.4mm;overflow:hidden}
.top{display:flex;justify-content:space-between;align-items:center}.brand{display:flex;gap:8px;align-items:center;font-weight:800;font-size:15pt;color:#e2444a}.brand img{width:24px;height:24px}
.eyebrow{font-size:8.5pt;letter-spacing:.12em;text-transform:uppercase;color:#bd353d;font-weight:700}
.hero{display:grid;grid-template-columns:1.25fr .75fr;gap:6mm;align-items:center}
h1{font-size:19pt;line-height:1.12;margin:1mm 0 2mm;letter-spacing:-.02em}h1 em{font-style:normal;color:#e2444a}
.hero p{margin:0;color:#5b4f4a}.hero img{width:100%;height:42mm;border-radius:12px;object-fit:cover}
h2{font-size:11pt;margin:0 0 2mm}
.grid4{display:grid;grid-template-columns:repeat(4,1fr);gap:2.4mm}.card{border:1px solid #eadfda;border-radius:9px;padding:2.4mm 2.6mm}.card b{display:block;font-size:9pt;margin-bottom:.8mm}.card span{font-size:8pt;line-height:1.32;color:#5b4f4a;display:block}
.steps{counter-reset:s}.steps .card b:before{counter-increment:s;content:counter(s) ". ";color:#e2444a}
.two{display:grid;grid-template-columns:1fr 1fr;gap:3mm}
.dark{background:#2b2523;color:#fff;border-radius:10px;padding:3.2mm}.dark h2{color:#fff}.dark li{color:rgba(255,255,255,.85)}
ul{margin:0;padding-left:4mm}li{margin:.6mm 0;font-size:8.4pt;line-height:1.32}
.pk{display:grid;grid-template-columns:repeat(3,1fr);gap:2.4mm}.pk .card.on{border:1.5px solid #e2444a;background:#fff6f3}.pk .price{margin-top:2mm;font-weight:700;font-size:9.5pt}.pk small{display:block;font-weight:400;color:#786b63}
.foot{margin-top:auto;display:flex;justify-content:space-between;align-items:center;border-top:1px solid #eadfda;padding-top:3mm;font-size:9.5pt}.foot b{color:#bd353d}
.note{font-size:8pt;color:#786b63}
</style></head><body><div class="page">
<div class="top"><div class="brand"><img src="${mark}" alt="">Anacan</div><div class="eyebrow">${esc(c.eyebrow)}</div></div>
<div class="hero"><div><h1>${esc(c.title)}<em>${esc(c.titleEm)}</em></h1><p>${esc(c.lead)}</p></div><img src="${heroJpeg}" alt=""></div>
<div><h2>${esc(c.stagesTitle)}</h2><div class="grid4">${c.stages.map(s => `<div class="card"><b>${esc(s.title)}</b><span>${esc(s.text)}</span></div>`).join('')}</div></div>
<div><h2>${esc(c.stepsTitle)}</h2><div class="grid4 steps">${c.steps.map(([t, x]) => `<div class="card"><b>${esc(t)}</b><span>${esc(x)}</span></div>`).join('')}</div></div>
<div class="two"><div class="dark"><h2>${esc(c.privacyTitle)}</h2><ul>${c.privacyPoints.map(x => `<li>${esc(x)}</li>`).join('')}</ul></div>
<div class="card"><h2>${esc(c.reportTitle)}</h2><ul>${c.reportPoints.map(x => `<li>${esc(x)}</li>`).join('')}</ul></div></div>
<div><h2>${esc(c.packagesTitle)}</h2><div class="pk">${c.packages.map(p => `<div class="card${p.highlight ? ' on' : ''}"><b>${esc(p.name)}</b><span>${esc(p.who)}</span><ul>${p.items.map(x => `<li>${esc(x)}</li>`).join('')}</ul><div class="price">${esc(p.price ?? c.onRequest)}${p.priceNote ? `<small>${esc(p.priceNote)}</small>` : ''}</div></div>`).join('')}</div></div>
<p class="note">${esc(c.medicalText)}</p>
<div class="foot"><span><b>${esc(c.ctaOffer)}:</b> info@anacan.az</span><span>${URLS[code]}</span></div>
</div></body></html>`;
}

const browser = await chromium.launch(process.env.CHROMIUM_PATH ? { executablePath: process.env.CHROMIUM_PATH } : {});
const page = await browser.newPage();
await page.setContent(`<img id="h" src="${img('hero')}">`, { waitUntil: 'load' });
heroJpeg = await page.evaluate(() => {
  const el = document.getElementById('h') as HTMLImageElement, c = document.createElement('canvas');
  c.width = 900; c.height = Math.round(900 * el.naturalHeight / el.naturalWidth);
  c.getContext('2d')!.drawImage(el, 0, 0, c.width, c.height);
  return c.toDataURL('image/jpeg', 0.84);
});
mkdirSync('public/website/biznes', { recursive: true });
for (const code of ['az', 'ru', 'en'] as const) {
  await page.setContent(html(code), { waitUntil: 'load' });
  const [height, room] = await page.evaluate(() => { const el = document.querySelector('.page')!; return [el.scrollHeight, el.clientHeight]; });
  if (height > room + 1) throw new Error(`[onepager] ${code} overflows A4 (${height} > ${room}px)`);
  const pdf = await page.pdf({ format: 'A4', printBackground: true, preferCSSPageSize: true });
  writeFileSync(`public${BUSINESS_PDF[code]}`, pdf);
  console.log(code, BUSINESS_PDF[code], pdf.length);
}
await browser.close();
