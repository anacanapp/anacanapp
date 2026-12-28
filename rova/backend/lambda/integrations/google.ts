// Gmail: OAuth connection, inbox sync (history API, polled), and sending replies.
import { randomBytes } from "node:crypto";
import type { Item } from "../collections.js";
import { userPk } from "../store.js";
import { type GoogleConfig, isSet, type Services } from "./services.js";
import { fallbackTriage, localStamp, toInboxItem, triage, type Incoming } from "./triage.js";

export const GOOGLE_SCOPES = [
  "https://www.googleapis.com/auth/gmail.readonly",
  "https://www.googleapis.com/auth/gmail.send",
];
const AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth";
const TOKEN_URL = "https://oauth2.googleapis.com/token";
const REVOKE_URL = "https://oauth2.googleapis.com/revoke";
const GMAIL = "https://gmail.googleapis.com/gmail/v1/users/me";

const STATE_TTL = 15 * 60;
const SEEN_TTL = 45 * 86400;
const MAX_PER_RUN = 25;
const SKIP_LABELS = ["SENT", "DRAFT", "SPAM", "TRASH", "CATEGORY_PROMOTIONS", "CATEGORY_SOCIAL", "CATEGORY_UPDATES", "CATEGORY_FORUMS"];

export const googleKey = (email: string) => `INTEG#google#${email}`;
export const REGISTRY = "INTEG";

export class IntegrationError extends Error {
  constructor(
    public status: number,
    public code: string,
  ) {
    super(code);
  }
}

async function config(svc: Services): Promise<GoogleConfig> {
  const c = await svc.google();
  if (!c || !isSet(c.client_id) || !isSet(c.client_secret)) throw new IntegrationError(503, "google_not_configured");
  return c;
}

export async function googleConfigured(svc: Services) {
  const c = await svc.google().catch(() => undefined);
  return !!c && isSet(c.client_id) && isSet(c.client_secret);
}

/** Step 1: the app asks for a consent URL; the state ties the callback to this user. */
export async function startGoogle(svc: Services, sub: string, redirectUri: string) {
  const c = await config(svc);
  const state = randomBytes(24).toString("base64url");
  await svc.store.putRaw(`OAUTH#${state}`, "STATE", { sub, redirectUri, at: Date.now() }, STATE_TTL);
  const q = new URLSearchParams({
    client_id: c.client_id,
    redirect_uri: redirectUri,
    response_type: "code",
    scope: GOOGLE_SCOPES.join(" "),
    access_type: "offline",
    prompt: "consent",
    include_granted_scopes: "true",
    state,
  });
  return `${AUTH_URL}?${q}`;
}

async function postForm(svc: Services, url: string, form: Record<string, string>) {
  const r = await svc.fetch(url, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams(form).toString(),
  });
  const body = (await r.json().catch(() => ({}))) as Record<string, unknown>;
  return { ok: r.ok, status: r.status, body };
}

/** Step 2: Google redirects back with a code; exchange it and store the refresh token sealed. */
export async function finishGoogle(svc: Services, state: string, code: string) {
  const st = await svc.store.getRaw(`OAUTH#${state}`, "STATE");
  if (!st) throw new IntegrationError(400, "state_expired");
  await svc.store.deleteRaw(`OAUTH#${state}`, "STATE");
  const sub = String(st.sub);
  const c = await config(svc);
  const t = await postForm(svc, TOKEN_URL, {
    code,
    client_id: c.client_id,
    client_secret: c.client_secret,
    redirect_uri: String(st.redirectUri),
    grant_type: "authorization_code",
  });
  if (!t.ok) throw new IntegrationError(502, "google_token_exchange_failed");
  const access = String(t.body.access_token ?? "");
  const refresh = String(t.body.refresh_token ?? "");
  if (!refresh) throw new IntegrationError(502, "google_no_refresh_token");
  const granted = String(t.body.scope ?? "");
  if (!GOOGLE_SCOPES.every((s) => granted.includes(s))) throw new IntegrationError(400, "google_scopes_missing");

  const prof = await gmail(svc, access, "/profile");
  const email = String(prof.emailAddress ?? "").toLowerCase();
  if (!email) throw new IntegrationError(502, "google_profile_failed");

  await svc.store.putRaw(userPk(sub), googleKey(email), {
    provider: "google",
    account: email,
    refreshToken: await svc.sealer.seal(refresh),
    historyId: undefined,
    connectedAt: new Date().toISOString(),
    status: "active",
  });
  await svc.store.putRaw(REGISTRY, `google#${sub}#${email}`, { sub, account: email });
  return { sub, email };
}

export async function disconnectGoogle(svc: Services, sub: string, email: string) {
  const rec = await svc.store.getRaw(userPk(sub), googleKey(email));
  if (rec?.refreshToken) {
    try {
      const token = await svc.sealer.open(String(rec.refreshToken));
      await postForm(svc, REVOKE_URL, { token });
    } catch (e) {
      console.warn("google revoke failed", (e as Error).message);
    }
  }
  await svc.store.deleteRaw(userPk(sub), googleKey(email));
  await svc.store.deleteRaw(REGISTRY, `google#${sub}#${email}`);
}

async function accessToken(svc: Services, sub: string, rec: Record<string, unknown>) {
  const c = await config(svc);
  const t = await postForm(svc, TOKEN_URL, {
    client_id: c.client_id,
    client_secret: c.client_secret,
    refresh_token: await svc.sealer.open(String(rec.refreshToken)),
    grant_type: "refresh_token",
  });
  if (!t.ok) {
    if (t.body.error === "invalid_grant") {
      // Revoked in Google account settings or password changed: ask the user to reconnect.
      await svc.store.putRaw(userPk(sub), googleKey(String(rec.account)), { ...rec, status: "needs_reconnect" });
      throw new IntegrationError(409, "google_needs_reconnect");
    }
    throw new IntegrationError(502, "google_refresh_failed");
  }
  return String(t.body.access_token);
}

async function gmail(svc: Services, token: string, path: string, init?: RequestInit) {
  const r = await svc.fetch(`${GMAIL}${path}`, {
    ...init,
    headers: { authorization: `Bearer ${token}`, "content-type": "application/json", ...(init?.headers ?? {}) },
  });
  if (r.status === 404) throw new IntegrationError(404, "gmail_not_found");
  if (!r.ok) throw new IntegrationError(502, `gmail_${r.status}`);
  return (await r.json()) as Record<string, unknown>;
}

// ---- message parsing ----

type Part = { mimeType?: string; body?: { data?: string }; parts?: Part[]; headers?: { name: string; value: string }[] };

const b64url = (s: string) => Buffer.from(s.replace(/-/g, "+").replace(/_/g, "/"), "base64").toString("utf8");

function findText(p: Part, type: string): string | undefined {
  if (p.mimeType === type && p.body?.data) return b64url(p.body.data);
  for (const c of p.parts ?? []) {
    const t = findText(c, type);
    if (t) return t;
  }
  return undefined;
}

export function htmlToText(html: string) {
  return html
    .replace(/<(style|script)[\s\S]*?<\/\1>/gi, " ")
    .replace(/<br\s*\/?>|<\/p>|<\/div>/gi, "\n")
    .replace(/<[^>]+>/g, " ")
    .replace(/&nbsp;/g, " ")
    .replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/[ \t]+/g, " ")
    .replace(/\n\s*\n+/g, "\n\n")
    .trim();
}

/** Drops quoted history ("On ... wrote:" and "> " lines) so only the new text is triaged. */
function stripQuoted(text: string) {
  const cut = text.search(/\n(On .{5,200} wrote:|.{0,80} tarixində .{0,200} yazdı:|-{2,} ?Original Message)/i);
  const body = cut > 0 ? text.slice(0, cut) : text;
  return body
    .split("\n")
    .filter((l) => !l.startsWith(">"))
    .join("\n")
    .trim();
}

export function parseAddress(v: string) {
  const m = v.match(/^\s*"?([^"<]*?)"?\s*<([^>]+)>\s*$/);
  if (m) return { name: m[1].trim() || m[2], email: m[2].trim().toLowerCase() };
  return { name: v.trim(), email: v.trim().toLowerCase() };
}

export function parseGmailMessage(m: Record<string, unknown>, account: string): Incoming | undefined {
  const labels = (m.labelIds as string[] | undefined) ?? [];
  if (!labels.includes("INBOX") || labels.some((l) => SKIP_LABELS.includes(l))) return undefined;
  const payload = (m.payload ?? {}) as Part;
  const h = (name: string) => payload.headers?.find((x) => x.name.toLowerCase() === name.toLowerCase())?.value ?? "";
  const from = parseAddress(h("From"));
  if (!from.email || from.email === account) return undefined;
  if (h("List-Unsubscribe") || /no-?reply|mailer-daemon/i.test(from.email)) return undefined; // bulk / automated mail
  const plain = findText(payload, "text/plain");
  const html = plain ? undefined : findText(payload, "text/html");
  const text = stripQuoted(plain ?? (html ? htmlToText(html) : String(m.snippet ?? "")));
  const replyTo = h("Reply-To") ? parseAddress(h("Reply-To")).email : from.email;
  return {
    source: "gmail",
    account,
    externalId: String(m.id),
    threadId: String(m.threadId ?? ""),
    messageIdHeader: h("Message-ID") || h("Message-Id") || undefined,
    from: from.name,
    fromAddress: replyTo,
    subject: h("Subject"),
    text,
    receivedAt: new Date(Number(m.internalDate) || Date.now()),
  };
}

// ---- sync ----

/** Adds new inbox messages for every Gmail account the user connected. Returns how many were added. */
export async function syncGmail(svc: Services, sub: string, opts: { initial?: boolean } = {}) {
  const recs = await svc.store.listRaw(userPk(sub), "INTEG#google#");
  let added = 0;
  for (const { data: rec } of recs) {
    if (rec.status === "needs_reconnect") continue;
    try {
      added += await syncAccount(svc, sub, rec, opts.initial || !rec.historyId);
    } catch (e) {
      console.error("gmail sync failed", (e as Error).message);
      const fresh = await svc.store.getRaw(userPk(sub), googleKey(String(rec.account)));
      if (fresh) await svc.store.putRaw(userPk(sub), googleKey(String(rec.account)), { ...fresh, lastError: (e as Error).message });
    }
  }
  return added;
}

async function syncAccount(svc: Services, sub: string, rec: Record<string, unknown>, initial: boolean) {
  const account = String(rec.account);
  const token = await accessToken(svc, sub, rec);
  let ids: string[] = [];
  let historyId = rec.historyId ? String(rec.historyId) : "";

  if (!initial && historyId) {
    try {
      let page = "";
      for (let i = 0; i < 5; i++) {
        const q = new URLSearchParams({ startHistoryId: historyId, historyTypes: "messageAdded", labelId: "INBOX" });
        if (page) q.set("pageToken", page);
        const h = await gmail(svc, token, `/history?${q}`);
        for (const entry of (h.history as { messagesAdded?: { message: { id: string } }[] }[] | undefined) ?? []) {
          for (const a of entry.messagesAdded ?? []) ids.push(a.message.id);
        }
        if (h.historyId) historyId = String(h.historyId);
        page = String(h.nextPageToken ?? "");
        if (!page) break;
      }
    } catch (e) {
      if (!(e instanceof IntegrationError && e.status === 404)) throw e;
      initial = true; // history too old: fall back to a recent window
    }
  }
  if (initial || !historyId) {
    const prof = await gmail(svc, token, "/profile");
    historyId = String(prof.historyId ?? "");
    const q = new URLSearchParams({ q: "in:inbox newer_than:2d -category:promotions -category:social -category:updates -category:forums", maxResults: "15" });
    const list = await gmail(svc, token, `/messages?${q}`);
    ids = ((list.messages as { id: string }[] | undefined) ?? []).map((m) => m.id).reverse();
  }

  ids = [...new Set(ids)].slice(-MAX_PER_RUN);
  const profile = await svc.store.getProfile(sub);
  const businesses = await svc.store.list(sub, "businesses");
  let added = 0;
  for (const id of ids) {
    const seenKey = `SEEN#gmail#${id}`;
    if (await svc.store.getRaw(userPk(sub), seenKey)) continue;
    const m = await gmail(svc, token, `/messages/${id}?format=full`).catch((e) => {
      if (e instanceof IntegrationError && e.status === 404) return undefined; // deleted meanwhile
      throw e;
    });
    const msg = m && parseGmailMessage(m, account);
    if (msg) {
      const t = await triageSafely(svc, msg, profile, businesses);
      if (t.relevant) {
        await svc.store.put(sub, "inbox", toInboxItem(msg, t, profile));
        added++;
      }
    }
    await svc.store.putRaw(userPk(sub), seenKey, { at: Date.now() }, SEEN_TTL);
  }

  const fresh = (await svc.store.getRaw(userPk(sub), googleKey(account))) ?? rec;
  await svc.store.putRaw(userPk(sub), googleKey(account), {
    ...fresh,
    historyId,
    lastSyncAt: new Date().toISOString(),
    lastError: undefined,
  });
  return added;
}

export async function triageSafely(
  svc: Services,
  msg: Incoming,
  profile: Awaited<ReturnType<Services["store"]["getProfile"]>>,
  businesses: Item[],
) {
  try {
    return await triage(await svc.claude(), msg, profile, businesses, localStamp(new Date(), profile.timezone).slice(0, 10));
  } catch (e) {
    console.warn("triage unavailable", (e as Error).message);
    return fallbackTriage(msg);
  }
}

// ---- sending ----

const encodeHeader = (v: string) => (/^[\x20-\x7e]*$/.test(v) ? v : `=?UTF-8?B?${Buffer.from(v, "utf8").toString("base64")}?=`);
const cleanHeader = (v: string) => v.replace(/[\r\n]+/g, " ").trim();

export function buildMime(o: { from: string; to: string; subject: string; text: string; inReplyTo?: string }) {
  const lines = [
    `From: ${cleanHeader(o.from)}`,
    `To: ${cleanHeader(o.to)}`,
    `Subject: ${encodeHeader(cleanHeader(o.subject))}`,
    "MIME-Version: 1.0",
    'Content-Type: text/plain; charset="UTF-8"',
    "Content-Transfer-Encoding: base64",
  ];
  if (o.inReplyTo) lines.push(`In-Reply-To: ${cleanHeader(o.inReplyTo)}`, `References: ${cleanHeader(o.inReplyTo)}`);
  const body = Buffer.from(o.text.replace(/\r?\n/g, "\r\n"), "utf8")
    .toString("base64")
    .replace(/.{76}/g, "$&\r\n");
  return `${lines.join("\r\n")}\r\n\r\n${body}`;
}

const EMAIL_RE = /^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/;

export async function sendGmail(svc: Services, sub: string, approval: Item, replyTo?: Item) {
  const recs = await svc.store.listRaw(userPk(sub), "INTEG#google#");
  const wanted = String(replyTo?.account ?? approval.account ?? "");
  const rec = (recs.find((r) => r.data.account === wanted) ?? recs[0])?.data;
  if (!rec) throw new IntegrationError(409, "google_not_connected");
  const to = String(approval.address || replyTo?.fromAddress || "").trim();
  if (!EMAIL_RE.test(to)) throw new IntegrationError(400, "email_address_missing");
  let subject = String(approval.subject || "");
  if (!subject && replyTo) subject = `Re: ${String(replyTo.originalSubject || replyTo.subject || "")}`;
  const raw = buildMime({
    from: String(rec.account),
    to,
    subject,
    text: String(approval.text ?? ""),
    inReplyTo: replyTo?.messageIdHeader ? String(replyTo.messageIdHeader) : undefined,
  });
  const token = await accessToken(svc, sub, rec);
  const body: Record<string, string> = { raw: Buffer.from(raw, "utf8").toString("base64url") };
  if (replyTo?.threadId && replyTo.account === rec.account) body.threadId = String(replyTo.threadId);
  const sent = await gmail(svc, token, "/messages/send", { method: "POST", body: JSON.stringify(body) });
  return { via: "gmail", account: String(rec.account), externalId: String(sent.id ?? "") };
}
