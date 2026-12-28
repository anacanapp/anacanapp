// HTTP routes for connected accounts. Public routes (OAuth callback, Meta webhook)
// are authenticated by their own means: the OAuth state and the webhook signature.
import type { APIGatewayProxyEventV2, APIGatewayProxyStructuredResultV2 } from "aws-lambda";
import type { Item } from "../collections.js";
import { userPk } from "../store.js";
import {
  disconnectGoogle,
  finishGoogle,
  googleConfigured,
  IntegrationError,
  sendGmail,
  startGoogle,
  syncGmail,
} from "./google.js";
import {
  connectInstagram,
  connectWhatsApp,
  disconnectMeta,
  igAccounts,
  receiveWebhook,
  signupReady,
  sendInstagram,
  sendWhatsApp,
  triagePending,
  verifyWebhook,
  waUsable,
} from "./meta.js";
import type { Job, Services } from "./services.js";
import { completeWhatsAppSignup, signupPage, SIGNUP_ERRORS, startWhatsAppSignup } from "./whatsapp_signup.js";

const json = (status: number, body: unknown): APIGatewayProxyStructuredResultV2 => ({
  statusCode: status,
  headers: { "content-type": "application/json; charset=utf-8" },
  body: JSON.stringify(body),
});

const esc = (s: string) => s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]!);

function page(title: string, text: string, ok: boolean): APIGatewayProxyStructuredResultV2 {
  return {
    statusCode: ok ? 200 : 400,
    headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" },
    body: `<!doctype html><html lang="az"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Rova</title>
<style>body{font-family:-apple-system,system-ui,sans-serif;background:#f5f6f8;color:#111214;display:grid;place-items:center;min-height:100vh;margin:0}
main{background:#fff;border-radius:28px;padding:32px 28px;max-width:340px;text-align:center;box-shadow:0 8px 30px #0000000f}
h1{font-size:22px;margin:0 0 10px}p{color:#6b7079;line-height:1.5;margin:0}.dot{width:56px;height:56px;border-radius:50%;margin:0 auto 18px;background:${ok ? "linear-gradient(135deg,#b9cdf2,#d3e9dc,#f4ebcb)" : "#fde2e2"}}</style></head>
<body><main><div class="dot"></div><h1>${esc(title)}</h1><p>${esc(text)}</p></main></body></html>`,
  };
}

/** The URL Google sends the user back to. It must be registered in the OAuth client. */
export const redirectUri = (e: APIGatewayProxyEventV2) => `https://${e.requestContext.domainName}/oauth/google/callback`;

function rawBody(e: APIGatewayProxyEventV2) {
  if (!e.body) return "";
  return e.isBase64Encoded ? Buffer.from(e.body, "base64").toString("utf8") : e.body;
}

/** Routes that need no Rova login. Returns undefined when the path is not one of them. */
export async function publicRoute(e: APIGatewayProxyEventV2, svc: Services) {
  const method = e.requestContext.http.method;
  const path = e.rawPath.replace(/\/+$/, "");
  const q = e.queryStringParameters ?? {};

  if (path === "/oauth/google/callback" && method === "GET") {
    if (q.error || !q.code || !q.state) {
      return page("Qoşulmadı", "Gmail icazəsi verilmədi. Rova tətbiqinə qayıdıb yenidən cəhd edə bilərsiniz.", false);
    }
    try {
      const { sub, email } = await finishGoogle(svc, q.state, q.code);
      await svc.runLater({ kind: "gmail", sub, initial: true }).catch((err) => console.error("initial sync enqueue failed", err));
      return page("Gmail qoşuldu", `${email} Rova-ya qoşuldu. Tətbiqə qayıdın: son iki günün vacib məktubları bir neçə dəqiqəyə Gələnlər bölməsində olacaq.`, true);
    } catch (err) {
      const code = err instanceof IntegrationError ? err.code : "error";
      console.error("google callback failed", code, (err as Error).message);
      const text =
        code === "state_expired"
          ? "Bağlantının vaxtı keçib. Rova tətbiqindən yenidən “Gmail-i qoş” düyməsini basın."
          : code === "google_scopes_missing"
            ? "Rova-ya məktubları oxumaq və göndərmək icazəsi lazımdır. Yenidən qoşarkən hər iki qutunu işarələyin."
            : "Gmail qoşulmadı. Bir az sonra yenidən cəhd edin.";
      return page("Qoşulmadı", text, false);
    }
  }

  if (path === "/whatsapp/signup" && method === "GET") {
    const html = await signupPage(svc, q.state ?? "");
    if (!html) return page("Bağlantının vaxtı keçib", "Rova tətbiqində Ayarlar → Bağlı hesablar → WhatsApp Business → “Nömrəni qoş” düyməsini yenidən basın.", false);
    return { statusCode: 200, headers: { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" }, body: html };
  }

  if (path === "/whatsapp/signup/complete" && method === "POST") {
    try {
      let input: Record<string, string> = {};
      try {
        input = JSON.parse(rawBody(e) || "{}");
      } catch {
        throw new IntegrationError(400, "signup_incomplete");
      }
      return json(200, await completeWhatsAppSignup(svc, input));
    } catch (err) {
      const code = err instanceof IntegrationError ? err.code : "error";
      console.error("whatsapp signup failed", code, (err as Error).message);
      const status = err instanceof IntegrationError ? err.status : 500;
      return json(status, { error: code, message: SIGNUP_ERRORS[code] ?? "WhatsApp qoşulmadı. Bir az sonra yenidən cəhd edin." });
    }
  }

  if (path === "/webhooks/meta" && method === "GET") {
    const challenge = await verifyWebhook(svc, q);
    return challenge === undefined
      ? { statusCode: 403, body: "forbidden" }
      : { statusCode: 200, headers: { "content-type": "text/plain" }, body: challenge };
  }

  if (path === "/webhooks/meta" && method === "POST") {
    try {
      await receiveWebhook(svc, rawBody(e), e.headers?.["x-hub-signature-256"]);
      return { statusCode: 200, body: "ok" };
    } catch (err) {
      if (err instanceof IntegrationError && err.status < 500) return json(err.status, { error: err.code });
      console.error("meta webhook failed", err);
      return { statusCode: 500, body: "error" }; // Meta retries
    }
  }
  return undefined;
}

export async function listIntegrations(svc: Services, sub: string) {
  const recs = await svc.store.listRaw(userPk(sub), "INTEG#");
  const of = (p: string) =>
    recs
      .filter((r) => r.data.provider === p)
      .map(({ data: d }) => ({
        account: d.account,
        display: d.display ?? d.account,
        status: d.status,
        connectedAt: d.connectedAt,
        lastSyncAt: d.lastSyncAt,
        lastError: d.lastError,
      }));
  const meta = await svc.meta().catch(() => undefined);
  const igConnected = new Set(of("instagram").map((a) => a.account));
  return {
    google: { configured: await googleConfigured(svc), accounts: of("google") },
    whatsapp: { configured: signupReady(meta) || waUsable(meta), signup: signupReady(meta), accounts: of("whatsapp") },
    instagram: {
      configured: igAccounts(meta).length > 0,
      accounts: of("instagram"),
      available: igAccounts(meta)
        .filter((a) => !igConnected.has(a.ig_user_id))
        .map((a) => ({ id: a.ig_user_id, username: a.username ?? "" })),
    },
  };
}

/** Removes every connection; used before account deletion. */
export async function disconnectAll(svc: Services, sub: string) {
  for (const { data: d } of await svc.store.listRaw(userPk(sub), "INTEG#")) {
    const account = String(d.account);
    if (d.provider === "google") await disconnectGoogle(svc, sub, account);
    else if (d.provider === "whatsapp" || d.provider === "instagram") await disconnectMeta(svc, sub, d.provider, account);
  }
}

/** Sends an approved draft through a connected account. */
export async function sendApproval(svc: Services, sub: string, id: string) {
  const a = await svc.store.get(sub, "approvals", id);
  if (!a) throw new IntegrationError(404, "not_found");
  if (a.status !== "pending") throw new IntegrationError(409, "already_handled");
  const replyTo = a.replyTo ? await svc.store.get(sub, "inbox", String(a.replyTo)) : undefined;
  let r: { via: string; account: string; externalId: string };
  if (a.channel === "email") r = await sendGmail(svc, sub, a, replyTo);
  else if (a.channel === "whatsapp") r = await sendWhatsApp(svc, sub, a, replyTo);
  else if (a.channel === "instagram") r = await sendInstagram(svc, sub, a, replyTo);
  else throw new IntegrationError(400, "send_from_phone"); // SMS goes through the phone's own app
  const now = new Date().toISOString();
  const sent: Item = { ...a, status: "sent", sentAt: now, sentVia: r.via, sentFrom: r.account, updatedAt: now };
  await svc.store.put(sub, "approvals", sent);
  let inbox: Item | undefined;
  if (replyTo) {
    inbox = { ...replyTo, status: "replied", repliedAt: now, updatedAt: now };
    await svc.store.put(sub, "inbox", inbox);
  }
  return { approval: sent, inbox };
}

/** Authenticated /v1/integrations/* and /v1/approvals/:id/send. Undefined when the path is not ours. */
export async function userRoute(
  e: APIGatewayProxyEventV2,
  svc: Services,
  who: { sub: string; email: () => Promise<string> },
  body: () => unknown,
) {
  const method = e.requestContext.http.method;
  const path = e.rawPath.replace(/\/+$/, "");
  const { sub } = who;

  const send = path.match(/^\/v1\/approvals\/([A-Za-z0-9_-]{1,64})\/send$/);
  if (send && method === "POST") return json(200, await sendApproval(svc, sub, send[1]));

  if (!path.startsWith("/v1/integrations")) return undefined;
  if (path === "/v1/integrations" && method === "GET") return json(200, await listIntegrations(svc, sub));
  if (path === "/v1/integrations/google/start" && method === "POST") {
    return json(200, { url: await startGoogle(svc, sub, redirectUri(e)) });
  }
  if (path === "/v1/integrations/sync" && method === "POST") {
    await svc.runLater({ kind: "gmail", sub });
    await svc.runLater({ kind: "triage", sub });
    return json(202, { ok: true });
  }
  if (path === "/v1/integrations/whatsapp/start" && method === "POST") {
    // Embedded Signup when configured (keeps the WhatsApp Business app); otherwise the manual number.
    const meta = await svc.meta().catch(() => undefined);
    if (signupReady(meta)) return json(200, { url: await startWhatsAppSignup(svc, sub, `https://${e.requestContext.domainName}`) });
    return json(200, { account: await connectWhatsApp(svc, sub, await who.email()) });
  }
  if (path === "/v1/integrations/whatsapp/connect" && method === "POST") {
    return json(200, { account: await connectWhatsApp(svc, sub, await who.email()) });
  }
  if (path === "/v1/integrations/instagram/connect" && method === "POST") {
    const id = String((body() as { id?: unknown })?.id ?? "");
    return json(200, { account: await connectInstagram(svc, sub, await who.email(), id) });
  }
  const del = path.match(/^\/v1\/integrations\/(google|whatsapp|instagram)\/([^/]{1,200})$/);
  if (del && method === "DELETE") {
    const account = decodeURIComponent(del[2]);
    if (del[1] === "google") await disconnectGoogle(svc, sub, account);
    else await disconnectMeta(svc, sub, del[1] as "whatsapp" | "instagram", account);
    return json(200, { ok: true });
  }
  return json(404, { error: "not found" });
}

/** Background worker entry: scheduled Gmail polling, or one user's job. */
export async function runJob(svc: Services, job: Job | Record<string, unknown>) {
  if ("kind" in job && job.kind === "gmail" && typeof job.sub === "string") {
    return { added: await syncGmail(svc, job.sub, { initial: !!job.initial }) };
  }
  if ("kind" in job && job.kind === "triage" && typeof job.sub === "string") {
    return { triaged: await triagePending(svc, job.sub) };
  }
  // Scheduled run: every connected Gmail account.
  const users = new Set((await svc.store.listRaw("INTEG", "google#")).map((r) => String(r.data.sub)));
  let added = 0;
  for (const sub of users) {
    try {
      added += await syncGmail(svc, sub);
    } catch (err) {
      console.error("scheduled gmail sync failed", (err as Error).message);
    }
  }
  return { users: users.size, added };
}
