// WhatsApp Embedded Signup with "coexistence": the number keeps working in the
// WhatsApp Business app on the phone and is also reachable through the Cloud API.
// Flow: app → POST /v1/integrations/whatsapp/start → opens our hosted page in the
// browser → Facebook login + QR confirmation in the WhatsApp Business app → the
// page posts the code here → we exchange it, subscribe the app and store the token.
import { randomBytes } from "node:crypto";
import { userPk } from "../store.js";
import { IntegrationError } from "./google.js";
import { config, graph, graphVersion, ROUTES, signupReady, waKey } from "./meta.js";
import type { Services } from "./services.js";

const STATE_TTL = 30 * 60;

/** Default extras for the WhatsApp Business app onboarding flow. */
const DEFAULT_EXTRAS = { setup: {}, featureType: "whatsapp_business_app_onboarding", sessionInfoVersion: "3" };

export async function startWhatsAppSignup(svc: Services, sub: string, base: string) {
  const c = await config(svc);
  if (!signupReady(c)) throw new IntegrationError(503, "whatsapp_not_configured");
  const state = randomBytes(24).toString("base64url");
  await svc.store.putRaw(`OAUTH#${state}`, "STATE", { sub, kind: "whatsapp", at: Date.now() }, STATE_TTL);
  return `${base}/whatsapp/signup?state=${state}`;
}

const js = (v: unknown) => JSON.stringify(v).replace(/</g, "\\u003c");

/** The page Meta's Embedded Signup runs in. Only public values (app id, config id) are in it. */
export async function signupPage(svc: Services, state: string) {
  const c = await config(svc);
  const st = state ? await svc.store.getRaw(`OAUTH#${state}`, "STATE") : undefined;
  if (!signupReady(c) || !st || st.kind !== "whatsapp") return undefined;
  const opts = {
    config_id: c.es_config_id,
    response_type: "code",
    override_default_response_type: true,
    extras: c.es_extras ?? DEFAULT_EXTRAS,
  };
  return `<!doctype html><html lang="az"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Rova · WhatsApp</title>
<style>body{font-family:-apple-system,system-ui,sans-serif;background:#f5f6f8;color:#111214;display:grid;place-items:center;min-height:100vh;margin:0}
main{background:#fff;border-radius:28px;padding:32px 26px;max-width:360px;text-align:center;box-shadow:0 8px 30px #0000000f}
h1{font-size:22px;margin:0 0 10px}p{color:#6b7079;line-height:1.5;margin:0 0 14px}ol{text-align:left;color:#6b7079;line-height:1.5;padding-left:20px}
button{background:#111214;color:#fff;border:0;border-radius:999px;padding:14px 22px;font-size:16px;font-weight:600;width:100%}button:disabled{opacity:.5}
.dot{width:56px;height:56px;border-radius:50%;margin:0 auto 18px;background:linear-gradient(135deg,#b9cdf2,#d3e9dc,#f4ebcb)}</style></head>
<body><main><div class="dot"></div><h1 id="t">WhatsApp Business-i qoşun</h1>
<div id="body"><p>Nömrəniz telefondakı WhatsApp Business tətbiqində də işləməyə davam edəcək.</p>
<ol><li>Facebook hesabınızla daxil olun və biznesinizi seçin.</li><li>“WhatsApp Business tətbiqini qoş” seçin və nömrənizi yazın.</li><li>Telefonda WhatsApp Business-də göstərilən QR kodu skan edib təsdiqləyin.</li></ol>
<p style="font-size:13px">Söhbət tarixçəsini paylaşmaq soruşulsa, “paylaşma” seçə bilərsiniz: Rova yalnız yeni mesajları oxuyur.</p></div>
<button id="go" disabled>Başla</button></main>
<script>
const STATE=${js(state)}, OPTS=${js(opts)};
let session={};
const show=(t,b)=>{document.getElementById('t').textContent=t;document.getElementById('body').innerHTML='<p></p>';document.querySelector('#body p').textContent=b;document.getElementById('go').style.display='none';};
window.addEventListener('message',(ev)=>{
  let host='';try{host=new URL(ev.origin).hostname}catch(e){}
  if(!(host==='facebook.com'||host.endsWith('.facebook.com')))return;
  try{const d=typeof ev.data==='string'?JSON.parse(ev.data):ev.data;
    if(d&&d.type==='WA_EMBEDDED_SIGNUP'){
      if(String(d.event||'').startsWith('FINISH'))session=d.data||{};
      else if(d.event==='CANCEL')show('Dayandırıldı','Qoşulma yarımçıq qaldı. Rova tətbiqindən yenidən cəhd edə bilərsiniz.');
    }}catch(e){}
});
function complete(code){
  setTimeout(()=>{
    fetch('/whatsapp/signup/complete',{method:'POST',headers:{'content-type':'application/json'},
      body:JSON.stringify({state:STATE,code,waba_id:session.waba_id||'',phone_number_id:session.phone_number_id||''})})
    .then(r=>r.json().then(j=>({ok:r.ok,j})))
    .then(({ok,j})=>ok?show('WhatsApp qoşuldu',(j.display||'Nömrəniz')+' Rova-ya qoşuldu. Tətbiqə qayıdın.')
      :show('Qoşulmadı',j.message||'Bir az sonra yenidən cəhd edin.'))
    .catch(()=>show('Qoşulmadı','İnternet bağlantısını yoxlayıb yenidən cəhd edin.'));
  },800);
}
document.getElementById('go').onclick=()=>FB.login((r)=>{
  if(r&&r.authResponse&&r.authResponse.code)complete(r.authResponse.code);
  else show('Dayandırıldı','Facebook girişi tamamlanmadı. Rova tətbiqindən yenidən cəhd edin.');
},OPTS);
window.fbAsyncInit=()=>{FB.init({appId:${js(c.app_id)},autoLogAppEvents:true,xfbml:false,version:${js(graphVersion(c))}});document.getElementById('go').disabled=false;};
</script><script async defer crossorigin="anonymous" src="https://connect.facebook.net/en_US/sdk.js"></script></body></html>`;
}

/** Called by the signup page with the code from Facebook. */
export async function completeWhatsAppSignup(svc: Services, input: { state?: string; code?: string; waba_id?: string; phone_number_id?: string }) {
  const c = await config(svc);
  if (!signupReady(c)) throw new IntegrationError(503, "whatsapp_not_configured");
  const state = String(input.state ?? "");
  const st = state ? await svc.store.getRaw(`OAUTH#${state}`, "STATE") : undefined;
  if (!st || st.kind !== "whatsapp") throw new IntegrationError(400, "state_expired");
  await svc.store.deleteRaw(`OAUTH#${state}`, "STATE");
  const sub = String(st.sub);
  const v = graphVersion(c);
  const wabaId = String(input.waba_id ?? "").replace(/\D/g, "");
  if (!wabaId || !input.code) throw new IntegrationError(400, "signup_incomplete");

  const q = new URLSearchParams({ client_id: c.app_id!, client_secret: c.app_secret, code: String(input.code) });
  const tr = await svc.fetch(`https://graph.facebook.com/${v}/oauth/access_token?${q}`);
  const tok = (await tr.json().catch(() => ({}))) as { access_token?: string };
  if (!tr.ok || !tok.access_token) throw new IntegrationError(502, "meta_token_exchange_failed");
  const token = tok.access_token;

  let phoneId = String(input.phone_number_id ?? "").replace(/\D/g, "");
  if (!phoneId) {
    const list = await graph(svc, `https://graph.facebook.com/${v}/${wabaId}/phone_numbers?fields=id,display_phone_number`, token);
    phoneId = String((list.data as { id?: string }[] | undefined)?.[0]?.id ?? "");
    if (!phoneId) throw new IntegrationError(502, "phone_not_found");
  }
  await graph(svc, `https://graph.facebook.com/${v}/${wabaId}/subscribed_apps`, token, { method: "POST" });
  // A number already in the WhatsApp Business app is registered: /register must not be called.
  const info = await graph(
    svc,
    `https://graph.facebook.com/${v}/${phoneId}?fields=display_phone_number,verified_name,is_on_biz_app,platform_type`,
    token,
  );

  const prev = await svc.store.getRaw(ROUTES, `wa#${phoneId}`);
  if (prev?.sub && prev.sub !== sub) await svc.store.deleteRaw(userPk(String(prev.sub)), waKey(phoneId));
  await svc.store.putRaw(ROUTES, `wa#${phoneId}`, { sub });
  await svc.store.putRaw(ROUTES, `waba#${wabaId}`, { sub, phone: phoneId });
  const rec = {
    provider: "whatsapp",
    account: phoneId,
    wabaId,
    display: String(info.display_phone_number ?? ""),
    name: String(info.verified_name ?? ""),
    coexistence: info.is_on_biz_app === true,
    token: await svc.sealer.seal(token),
    connectedAt: new Date().toISOString(),
    status: "active",
  };
  await svc.store.putRaw(userPk(sub), waKey(phoneId), rec);
  return { display: rec.display, coexistence: rec.coexistence };
}

export const SIGNUP_ERRORS: Record<string, string> = {
  state_expired: "Bağlantının vaxtı keçib. Rova tətbiqindən yenidən “Nömrəni qoş” basın.",
  signup_incomplete: "Qoşulma axırına qədər tamamlanmadı. Yenidən cəhd edin.",
  meta_token_exchange_failed: "Meta icazəni təsdiqləmədi. Bir az sonra yenidən cəhd edin.",
  phone_not_found: "Bu biznes hesabında nömrə tapılmadı.",
};
