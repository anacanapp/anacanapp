// Meta webhooks and sending: WhatsApp Business Platform (Cloud API) and Instagram
// messaging. One Meta app serves both; numbers/accounts are listed in the
// rova/meta secret and claimed by their owner's Rova account.
import { createHmac, timingSafeEqual } from "node:crypto";
import type { Item } from "../collections.js";
import { userPk } from "../store.js";
import { IntegrationError, triageSafely } from "./google.js";
import { type InstagramConfig, isSet, type MetaConfig, type Services, type WhatsAppConfig } from "./services.js";
import { toInboxItem, type Incoming } from "./triage.js";

export const ROUTES = "ROUTE";
const SEEN_TTL = 45 * 86400;
const WINDOW_MS = 24 * 3600 * 1000; // Meta's customer-service window
/** Messages from the same person within this time join one inbox item. */
const GROUP_MS = 6 * 3600 * 1000;

export const waKey = (phoneNumberId: string) => `INTEG#whatsapp#${phoneNumberId}`;
export const igKey = (igUserId: string) => `INTEG#instagram#${igUserId}`;

export const graphVersion = (c: MetaConfig) => c.graph_version || "v23.0";

export async function config(svc: Services) {
  const c = await svc.meta().catch(() => undefined);
  return c && isSet(c.app_secret) ? c : undefined;
}

export const waUsable = (c?: MetaConfig): c is MetaConfig & { whatsapp: WhatsAppConfig } =>
  !!c?.whatsapp && isSet(c.whatsapp.phone_number_id) && isSet(c.whatsapp.access_token);

/** Embedded Signup (needed for numbers that stay in the WhatsApp Business app). */
export const signupReady = (c?: MetaConfig): c is MetaConfig & { app_id: string; es_config_id: string } => !!c && isSet(c.app_secret) && isSet(c.app_id) && isSet(c.es_config_id);

export const igAccounts = (c?: MetaConfig) =>
  (c?.instagram ?? []).filter((a) => isSet(a.ig_user_id) && isSet(a.access_token));

const owns = (owner: string, email: string) =>
  owner
    .split(",")
    .map((x) => x.trim().toLowerCase())
    .filter(Boolean)
    .includes(email.toLowerCase());

// ---- webhook ----

/** GET handshake Meta does when the webhook URL is saved. */
export async function verifyWebhook(svc: Services, q: Record<string, string | undefined>) {
  const c = await config(svc);
  if (c && q["hub.mode"] === "subscribe" && isSet(c.verify_token) && q["hub.verify_token"] === c.verify_token) {
    return q["hub.challenge"] ?? "";
  }
  return undefined;
}

export function validSignature(appSecret: string, raw: string, header: string | undefined) {
  if (!header?.startsWith("sha256=")) return false;
  const want = Buffer.from(createHmac("sha256", appSecret).update(raw, "utf8").digest("hex"));
  const got = Buffer.from(header.slice(7));
  return want.length === got.length && timingSafeEqual(want, got);
}

interface Parsed {
  route: string; // wa#<phone_number_id> | ig#<ig_user_id>
  msg: Incoming;
}

type WaValue = {
  metadata?: { phone_number_id?: string };
  contacts?: { wa_id?: string; profile?: { name?: string } }[];
  messages?: {
    from: string;
    id: string;
    timestamp: string;
    type: string;
    text?: { body?: string };
    button?: { text?: string };
    interactive?: { button_reply?: { title?: string }; list_reply?: { title?: string } };
    image?: { caption?: string };
    video?: { caption?: string };
    document?: { caption?: string; filename?: string };
    location?: { name?: string; address?: string };
  }[];
};

const MEDIA_LABEL: Record<string, string> = {
  image: "[şəkil]",
  video: "[video]",
  audio: "[səsli mesaj]",
  voice: "[səsli mesaj]",
  document: "[sənəd]",
  sticker: "[stiker]",
  location: "[məkan]",
  contacts: "[kontakt]",
};

function waText(m: NonNullable<WaValue["messages"]>[number]) {
  if (m.type === "text") return m.text?.body ?? "";
  if (m.type === "button") return m.button?.text ?? "";
  if (m.type === "interactive") return m.interactive?.button_reply?.title ?? m.interactive?.list_reply?.title ?? "";
  const label = MEDIA_LABEL[m.type] ?? `[${m.type}]`;
  const extra = m.image?.caption ?? m.video?.caption ?? m.document?.caption ?? m.document?.filename ?? m.location?.name ?? m.location?.address;
  return extra ? `${label} ${extra}` : label;
}

export function parseMetaEvent(body: Record<string, unknown>): Parsed[] {
  const out: Parsed[] = [];
  const entries = (body.entry as Record<string, unknown>[] | undefined) ?? [];
  if (body.object === "whatsapp_business_account") {
    for (const e of entries) {
      for (const ch of (e.changes as { field?: string; value?: WaValue }[] | undefined) ?? []) {
        const v = ch.value;
        if (ch.field !== "messages" || !v?.messages?.length) continue; // statuses etc.
        const phoneId = v.metadata?.phone_number_id ?? "";
        for (const m of v.messages) {
          const name = v.contacts?.find((c) => c.wa_id === m.from)?.profile?.name;
          out.push({
            route: `wa#${phoneId}`,
            msg: {
              source: "whatsapp",
              account: phoneId,
              externalId: m.id,
              from: name || `+${m.from}`,
              fromAddress: m.from,
              subject: "",
              text: waText(m),
              receivedAt: new Date(Number(m.timestamp) * 1000 || Date.now()),
            },
          });
        }
      }
    }
  } else if (body.object === "instagram") {
    for (const e of entries) {
      const igId = String(e.id ?? "");
      type IgEvent = {
        sender?: { id?: string };
        timestamp?: number;
        message?: { mid?: string; text?: string; is_echo?: boolean; attachments?: { type?: string }[] };
      };
      for (const ev of (e.messaging as IgEvent[] | undefined) ?? []) {
        const m = ev.message;
        const sender = ev.sender?.id ?? "";
        if (!m?.mid || m.is_echo || !sender || sender === igId) continue;
        const att = m.attachments?.[0]?.type;
        out.push({
          route: `ig#${igId}`,
          msg: {
            source: "instagram",
            account: igId,
            externalId: m.mid,
            from: `Instagram istifadəçisi`,
            fromAddress: sender,
            subject: "",
            text: m.text || (att ? (MEDIA_LABEL[att] ?? `[${att}]`) : ""),
            receivedAt: new Date(ev.timestamp || Date.now()),
          },
        });
      }
    }
  }
  return out;
}

/** POST from Meta. Stores the messages right away; triage runs in the background. */
export async function receiveWebhook(svc: Services, raw: string, signature: string | undefined) {
  const c = await config(svc);
  if (!c || !validSignature(c.app_secret, raw, signature)) throw new IntegrationError(401, "bad_signature");
  let body: Record<string, unknown>;
  try {
    body = JSON.parse(raw);
  } catch {
    throw new IntegrationError(400, "invalid JSON");
  }
  const users = new Set<string>();
  await handleCoexistence(svc, body);
  for (const { route, msg } of parseMetaEvent(body)) {
    const r = await svc.store.getRaw(ROUTES, route);
    if (!r?.sub) continue; // number/account not claimed by anyone
    const sub = String(r.sub);
    if (!(await svc.store.putRawIfAbsent(userPk(sub), `SEEN#${msg.source}#${msg.externalId}`, { at: Date.now() }, SEEN_TTL))) continue;
    await svc.store.putRaw(userPk(sub), contactKey(msg.source, msg.account, msg.fromAddress), {
      name: msg.from,
      lastInboundAt: msg.receivedAt.getTime(),
    });
    await storeConversation(svc, sub, msg);
    users.add(sub);
  }
  for (const sub of users) await svc.runLater({ kind: "triage", sub }).catch((e) => console.error("triage enqueue failed", e));
  return users.size;
}

/**
 * Coexistence (number also in the WhatsApp Business app):
 * - smb_message_echoes: the owner answered from the phone → that request is handled.
 * - account_update PARTNER_REMOVED / ACCOUNT_OFFBOARDED: the link was cut → ask to reconnect.
 */
async function handleCoexistence(svc: Services, body: Record<string, unknown>) {
  if (body.object !== "whatsapp_business_account") return;
  for (const e of (body.entry as Record<string, unknown>[] | undefined) ?? []) {
    type Change = {
      field?: string;
      value?: {
        metadata?: { phone_number_id?: string };
        message_echoes?: { to?: string; id?: string; timestamp?: string; type?: string; text?: { body?: string } }[];
        event?: string;
      };
    };
    for (const ch of (e.changes as Change[] | undefined) ?? []) {
      const v = ch.value ?? {};
      if (ch.field === "smb_message_echoes") {
        const phoneId = v.metadata?.phone_number_id ?? "";
        const r = await svc.store.getRaw(ROUTES, `wa#${phoneId}`);
        if (!r?.sub) continue;
        const sub = String(r.sub);
        const inbox = await svc.store.list(sub, "inbox");
        for (const echo of v.message_echoes ?? []) {
          if (!echo.to) continue;
          for (const it of inbox) {
            if (it.source === "whatsapp" && it.account === phoneId && it.fromAddress === echo.to && (it.status === "new" || it.status === "waiting")) {
              const now = new Date().toISOString();
              await svc.store.put(sub, "inbox", { ...it, status: "replied", repliedAt: now, repliedVia: "phone", updatedAt: now });
            }
          }
        }
      } else if (ch.field === "account_update" && (v.event === "PARTNER_REMOVED" || v.event === "ACCOUNT_OFFBOARDED")) {
        const r = await svc.store.getRaw(ROUTES, `waba#${String(e.id ?? "")}`);
        if (!r?.sub || !r.phone) continue;
        const key = waKey(String(r.phone));
        const rec = await svc.store.getRaw(userPk(String(r.sub)), key);
        if (rec) await svc.store.putRaw(userPk(String(r.sub)), key, { ...rec, status: "needs_reconnect", lastError: v.event });
      }
    }
  }
}

const contactKey = (source: string, account: string, from: string) => `CONTACT#${source}#${account}#${from}`;

async function storeConversation(svc: Services, sub: string, msg: Incoming) {
  const profile = await svc.store.getProfile(sub);
  const inbox = await svc.store.list(sub, "inbox");
  const open = inbox.find(
    (i) =>
      i.source === msg.source &&
      i.fromAddress === msg.fromAddress &&
      i.account === msg.account &&
      (i.status === "new" || i.status === "waiting") &&
      msg.receivedAt.getTime() - Number(i.lastAt ?? 0) < GROUP_MS,
  );
  if (open) {
    const original = `${String(open.original ?? "")}\n${msg.text}`.slice(-4000);
    await svc.store.put(sub, "inbox", {
      ...open,
      original,
      body: original.slice(-220),
      externalId: msg.externalId,
      lastAt: msg.receivedAt.getTime(),
      triage: "pending",
      updatedAt: new Date().toISOString(),
    });
    return;
  }
  const item = toInboxItem(
    msg,
    { relevant: true, category: "other", priority: "normal", biz: "", title: msg.text.slice(0, 60), summary: msg.text.slice(0, 220), needsReply: true, dueReply: "" },
    profile,
    true,
  );
  await svc.store.put(sub, "inbox", { ...item, lastAt: msg.receivedAt.getTime() });
}

/** Background: classify WhatsApp/Instagram items stored by the webhook. */
export async function triagePending(svc: Services, sub: string) {
  const pending = (await svc.store.list(sub, "inbox")).filter((i) => i.triage === "pending");
  if (!pending.length) return 0;
  const profile = await svc.store.getProfile(sub);
  const businesses = await svc.store.list(sub, "businesses");
  for (const it of pending) {
    const msg: Incoming = {
      source: it.source as Incoming["source"],
      account: String(it.account ?? ""),
      externalId: String(it.externalId ?? ""),
      from: String(it.from ?? ""),
      fromAddress: String(it.fromAddress ?? ""),
      subject: "",
      text: String(it.original ?? ""),
      receivedAt: new Date(Number(it.lastAt) || Date.now()),
    };
    const t = await triageSafely(svc, msg, profile, businesses);
    const latest = await svc.store.get(sub, "inbox", it.id);
    if (!latest || latest.original !== it.original) continue; // a newer message arrived; it will be triaged again
    await svc.store.put(sub, "inbox", {
      ...latest,
      subject: t.title,
      body: t.summary,
      biz: t.biz || latest.biz,
      category: t.category,
      // A real person wrote to a business number: never hide it, only rank it.
      priority: t.relevant ? t.priority : "low",
      needsReply: t.needsReply,
      dueReply: t.dueReply || latest.dueReply,
      triage: "done",
      updatedAt: new Date().toISOString(),
    });
  }
  return pending.length;
}

// ---- connecting ----

export async function graph(svc: Services, url: string, token: string, init?: RequestInit) {
  const r = await svc.fetch(url, {
    ...init,
    headers: { authorization: `Bearer ${token}`, "content-type": "application/json", ...(init?.headers ?? {}) },
  });
  const body = (await r.json().catch(() => ({}))) as Record<string, unknown>;
  if (!r.ok) {
    const err = (body.error ?? {}) as { code?: number; message?: string };
    console.error("graph error", r.status, err.code, err.message);
    // 131047: re-engagement message — the 24-hour window has closed.
    if (err.code === 131047) throw new IntegrationError(409, "window_closed");
    throw new IntegrationError(502, `meta_${r.status}`);
  }
  return body;
}

export async function connectWhatsApp(svc: Services, sub: string, email: string) {
  const c = await config(svc);
  if (!waUsable(c)) throw new IntegrationError(503, "whatsapp_not_configured");
  if (!owns(c.whatsapp.owner_email, email)) throw new IntegrationError(403, "whatsapp_not_owner");
  const id = c.whatsapp.phone_number_id;
  const info = await graph(
    svc,
    `https://graph.facebook.com/${graphVersion(c)}/${id}?fields=display_phone_number,verified_name`,
    c.whatsapp.access_token,
  );
  const existing = await svc.store.getRaw(ROUTES, `wa#${id}`);
  if (existing?.sub && existing.sub !== sub) {
    await svc.store.deleteRaw(userPk(String(existing.sub)), waKey(id));
  }
  await svc.store.putRaw(ROUTES, `wa#${id}`, { sub });
  const rec = {
    provider: "whatsapp",
    account: id,
    display: String(info.display_phone_number ?? ""),
    name: String(info.verified_name ?? ""),
    connectedAt: new Date().toISOString(),
    status: "active",
  };
  await svc.store.putRaw(userPk(sub), waKey(id), rec);
  return rec;
}

export async function connectInstagram(svc: Services, sub: string, email: string, igUserId: string) {
  const c = await config(svc);
  const acc = igAccounts(c).find((a) => a.ig_user_id === igUserId);
  if (!acc) throw new IntegrationError(404, "instagram_not_configured");
  if (!owns(acc.owner_email, email)) throw new IntegrationError(403, "instagram_not_owner");
  await svc.store.putRaw(ROUTES, `ig#${igUserId}`, { sub });
  const rec = { provider: "instagram", account: igUserId, display: acc.username ? `@${acc.username}` : igUserId, connectedAt: new Date().toISOString(), status: "active" };
  await svc.store.putRaw(userPk(sub), igKey(igUserId), rec);
  return rec;
}

export async function disconnectMeta(svc: Services, sub: string, provider: "whatsapp" | "instagram", account: string) {
  const route = `${provider === "whatsapp" ? "wa" : "ig"}#${account}`;
  const r = await svc.store.getRaw(ROUTES, route);
  if (r?.sub === sub) await svc.store.deleteRaw(ROUTES, route);
  const rec = provider === "whatsapp" ? await svc.store.getRaw(userPk(sub), waKey(account)) : undefined;
  if (rec?.wabaId) {
    const w = await svc.store.getRaw(ROUTES, `waba#${String(rec.wabaId)}`);
    if (w?.sub === sub) await svc.store.deleteRaw(ROUTES, `waba#${String(rec.wabaId)}`);
    const c = await config(svc);
    if (c && rec.token) {
      // Stop webhooks for this account. The phone app keeps working; the owner can also
      // remove the link in WhatsApp Business → Settings → Account → Business Platform.
      try {
        await graph(svc, `https://graph.facebook.com/${graphVersion(c)}/${String(rec.wabaId)}/subscribed_apps`, await svc.sealer.open(String(rec.token)), { method: "DELETE" });
      } catch (e) {
        console.warn("unsubscribe failed", (e as Error).message);
      }
    }
  }
  await svc.store.deleteRaw(userPk(sub), provider === "whatsapp" ? waKey(account) : igKey(account));
}

// ---- sending ----

async function windowOpen(svc: Services, sub: string, source: string, account: string, to: string) {
  const c = await svc.store.getRaw(userPk(sub), contactKey(source, account, to));
  return !!c && Date.now() - Number(c.lastInboundAt ?? 0) < WINDOW_MS;
}

export async function sendWhatsApp(svc: Services, sub: string, approval: Item, replyTo?: Item) {
  const c = await config(svc);
  if (!c) throw new IntegrationError(503, "whatsapp_not_configured");
  const recs = await svc.store.listRaw(userPk(sub), "INTEG#whatsapp#");
  const rec = (recs.find((r) => r.data.account === replyTo?.account) ?? recs[0])?.data;
  if (!rec) throw new IntegrationError(409, "whatsapp_not_connected");
  if (rec.status === "needs_reconnect") throw new IntegrationError(409, "whatsapp_needs_reconnect");
  const id = String(rec.account);
  // Embedded Signup connections carry their own token; manual setup uses the system-user token.
  const token = rec.token ? await svc.sealer.open(String(rec.token)) : waUsable(c) && c.whatsapp.phone_number_id === id ? c.whatsapp.access_token : "";
  if (!token) throw new IntegrationError(409, "whatsapp_not_connected");
  const to = String(replyTo?.source === "whatsapp" ? replyTo.fromAddress : approval.address || "").replace(/\D/g, "");
  if (!to) throw new IntegrationError(400, "phone_missing");
  // Outside 24 hours after the person's last message only approved templates may be sent.
  if (!(await windowOpen(svc, sub, "whatsapp", id, to))) throw new IntegrationError(409, "window_closed");
  const r = await graph(svc, `https://graph.facebook.com/${graphVersion(c)}/${id}/messages`, token, {
    method: "POST",
    body: JSON.stringify({
      messaging_product: "whatsapp",
      recipient_type: "individual",
      to,
      type: "text",
      text: { body: String(approval.text ?? ""), preview_url: false },
    }),
  });
  const msgId = (r.messages as { id?: string }[] | undefined)?.[0]?.id ?? "";
  return { via: "whatsapp", account: id, externalId: msgId };
}

export async function sendInstagram(svc: Services, sub: string, approval: Item, replyTo?: Item) {
  const c = await config(svc);
  if (replyTo?.source !== "instagram") throw new IntegrationError(400, "instagram_reply_only");
  const acc: InstagramConfig | undefined = igAccounts(c).find((a) => a.ig_user_id === replyTo.account);
  if (!c || !acc || !(await svc.store.getRaw(userPk(sub), igKey(acc.ig_user_id)))) {
    throw new IntegrationError(409, "instagram_not_connected");
  }
  const to = String(replyTo.fromAddress);
  if (!(await windowOpen(svc, sub, "instagram", acc.ig_user_id, to))) throw new IntegrationError(409, "window_closed");
  const r = await graph(svc, `https://graph.instagram.com/${graphVersion(c)}/${acc.ig_user_id}/messages`, acc.access_token, {
    method: "POST",
    body: JSON.stringify({ recipient: { id: to }, message: { text: String(approval.text ?? "") } }),
  });
  return { via: "instagram", account: acc.ig_user_id, externalId: String(r.message_id ?? "") };
}
