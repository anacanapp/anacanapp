import assert from "node:assert/strict";
import { createHmac } from "node:crypto";
import { test } from "node:test";
import type { APIGatewayProxyEventV2 } from "aws-lambda";
import type Anthropic from "@anthropic-ai/sdk";
import { route, type Deps } from "../lambda/handler.js";
import { MemoryStore, userPk } from "../lambda/store.js";
import type { ClaudeLike } from "../lambda/ai.js";
import type { Job, MetaConfig, Services } from "../lambda/integrations/services.js";
import { runJob } from "../lambda/integrations/routes.js";
import { buildMime, parseGmailMessage } from "../lambda/integrations/google.js";

const OWNER = "owner@example.com";

type Call = { url: string; method: string; body?: string; headers: Record<string, string> };

/** Fake Google + Meta HTTP APIs. */
function fakeNet() {
  const calls: Call[] = [];
  const gmailMsgs: Record<string, unknown> = {};
  const b64 = (s: string) => Buffer.from(s).toString("base64url");
  gmailMsgs.m1 = {
    id: "m1",
    threadId: "t1",
    labelIds: ["INBOX", "CATEGORY_PERSONAL", "UNREAD"],
    internalDate: String(Date.UTC(2026, 11, 28, 7, 30)),
    payload: {
      mimeType: "multipart/alternative",
      headers: [
        { name: "From", value: '"Leyla Məmmədova" <leyla@fund.example>' },
        { name: "Subject", value: "Parla: investisiya görüşü" },
        { name: "Message-ID", value: "<abc@fund.example>" },
      ],
      parts: [{ mimeType: "text/plain", body: { data: b64("Salam, cümə 15:00-da görüşə bilərikmi?\n\nOn Mon someone wrote:\n> old") } }],
    },
  };
  gmailMsgs.m2 = {
    id: "m2",
    threadId: "t2",
    labelIds: ["INBOX", "CATEGORY_PROMOTIONS"],
    internalDate: String(Date.now()),
    payload: { headers: [{ name: "From", value: "shop@x.example" }, { name: "Subject", value: "Endirim!" }], mimeType: "text/plain", body: { data: b64("50%") } },
  };
  let historyMsgs: string[] = [];
  const f: typeof fetch = async (input, init) => {
    const url = String(input);
    const method = init?.method ?? "GET";
    const headers = Object.fromEntries(Object.entries((init?.headers ?? {}) as Record<string, string>).map(([k, v]) => [k.toLowerCase(), v]));
    calls.push({ url, method, body: init?.body as string | undefined, headers });
    const ok = (b: unknown) => new Response(JSON.stringify(b), { status: 200, headers: { "content-type": "application/json" } });
    if (url === "https://oauth2.googleapis.com/token") {
      const form = new URLSearchParams(String(init?.body));
      if (form.get("grant_type") === "authorization_code") {
        assert.equal(form.get("code"), "CODE");
        return ok({ access_token: "AT", refresh_token: "RT-secret", scope: "https://www.googleapis.com/auth/gmail.readonly https://www.googleapis.com/auth/gmail.send" });
      }
      assert.equal(form.get("refresh_token"), "RT-secret");
      return ok({ access_token: "AT2" });
    }
    if (url === "https://oauth2.googleapis.com/revoke") return ok({});
    if (url.startsWith("https://gmail.googleapis.com/gmail/v1/users/me/profile")) return ok({ emailAddress: "Owner@Example.com", historyId: "100" });
    if (url.startsWith("https://gmail.googleapis.com/gmail/v1/users/me/messages?")) return ok({ messages: [{ id: "m2" }, { id: "m1" }] });
    if (url.startsWith("https://gmail.googleapis.com/gmail/v1/users/me/history?")) {
      const r = ok({ historyId: "200", history: historyMsgs.map((id) => ({ messagesAdded: [{ message: { id } }] })) });
      historyMsgs = [];
      return r;
    }
    const m = url.match(/users\/me\/messages\/(\w+)\?format=full/);
    if (m) return gmailMsgs[m[1]] ? ok(gmailMsgs[m[1]]) : new Response("{}", { status: 404 });
    if (url.endsWith("/users/me/messages/send")) return ok({ id: "sent1" });
    if (url.includes("graph.facebook.com") && url.includes("fields=display_phone_number")) {
      return ok({ display_phone_number: "+994 10 000 00 00", verified_name: "Test Biznes" });
    }
    if (url.includes("graph.facebook.com") && url.endsWith("/messages")) return ok({ messages: [{ id: "wamid.out" }] });
    if (url.includes("graph.instagram.com")) return ok({ message_id: "ig.out" });
    return new Response("{}", { status: 500 });
  };
  return { f, calls, gmailMsgs, addHistory: (ids: string[]) => (historyMsgs = ids) };
}

/** Claude that answers every triage request with a fixed classification. */
function triageClaude(t: Record<string, unknown>) {
  const reqs: Anthropic.Beta.MessageCreateParamsNonStreaming[] = [];
  const c: ClaudeLike = {
    beta: {
      messages: {
        async create(b) {
          reqs.push(b);
          return {
            id: "x",
            type: "message",
            role: "assistant",
            model: b.model,
            stop_reason: "end_turn",
            content: [{ type: "text", text: JSON.stringify(t), citations: null }],
          } as unknown as Anthropic.Beta.BetaMessage;
        },
      },
    },
  };
  return { c, reqs };
}

const META: MetaConfig = {
  app_secret: "app-secret",
  verify_token: "verify-me",
  whatsapp: { phone_number_id: "PN1", access_token: "WA-TOKEN", owner_email: OWNER },
  instagram: [{ ig_user_id: "IG1", access_token: "IG-TOKEN", username: "parla", owner_email: OWNER }],
};

function setup(opts: { meta?: MetaConfig } = {}) {
  const store = new MemoryStore();
  const net = fakeNet();
  const jobs: Job[] = [];
  const claude = triageClaude({
    relevant: true,
    category: "investor",
    priority: "high",
    biz: "parla",
    title: "Investorla görüş təklifi",
    summary: "Leyla cümə 15:00-da görüş istəyir.",
    needsReply: true,
    dueReply: "2026-12-30",
  });
  const svc: Services = {
    store,
    fetch: net.f,
    sealer: { seal: async (v) => `sealed:${Buffer.from(v).toString("base64")}`, open: async (v) => Buffer.from(v.slice(7), "base64").toString() },
    claude: async () => claude.c,
    google: async () => ({ client_id: "CID", client_secret: "CSECRET" }),
    meta: async () => opts.meta ?? META,
    runLater: async (j) => {
      jobs.push(j);
    },
  };
  const d: Deps = {
    store,
    svc,
    async auth(t) {
      if (t === "good") return { sub: "u1", username: "u1-name" };
      if (t === "other") return { sub: "u2", username: "u2-name" };
      throw new Error("bad");
    },
    claude: svc.claude,
    async deleteLogin() {},
    async userEmail(u) {
      return u === "u1-name" ? OWNER : "someone@else.example";
    },
  };
  return { d, svc, store, net, jobs, claude };
}

function ev(method: string, path: string, o: { body?: string; token?: string; query?: Record<string, string>; headers?: Record<string, string> } = {}) {
  const token = o.token ?? "good";
  return {
    rawPath: path,
    queryStringParameters: o.query,
    headers: { ...(token ? { authorization: `Bearer ${token}` } : {}), ...(o.headers ?? {}) },
    body: o.body,
    isBase64Encoded: false,
    requestContext: { http: { method }, domainName: "abc.lambda-url.eu-central-1.on.aws" },
  } as unknown as APIGatewayProxyEventV2;
}
const body = (r: { body?: string }) => JSON.parse(r.body ?? "{}");

async function connectGmail(s: ReturnType<typeof setup>) {
  const start = body(await route(ev("POST", "/v1/integrations/google/start"), s.d));
  const u = new URL(start.url);
  assert.equal(u.searchParams.get("redirect_uri"), "https://abc.lambda-url.eu-central-1.on.aws/oauth/google/callback");
  assert.equal(u.searchParams.get("access_type"), "offline");
  assert.match(u.searchParams.get("scope")!, /gmail\.send/);
  const state = u.searchParams.get("state")!;
  const cb = await route(ev("GET", "/oauth/google/callback", { token: "", query: { code: "CODE", state } }), s.d);
  assert.equal(cb.statusCode, 200);
  assert.match(String(cb.body), /Gmail qoşuldu/);
  return state;
}

test("gmail: oauth connect stores the token sealed and starts the first sync", async () => {
  const s = setup();
  const state = await connectGmail(s);
  const rec = await s.store.getRaw(userPk("u1"), `INTEG#google#${OWNER}`);
  assert.ok(rec);
  assert.notEqual(rec.refreshToken, "RT-secret");
  assert.match(String(rec.refreshToken), /^sealed:/);
  assert.deepEqual(s.jobs, [{ kind: "gmail", sub: "u1", initial: true }]);
  // The state is single-use.
  const again = await route(ev("GET", "/oauth/google/callback", { token: "", query: { code: "CODE", state } }), s.d);
  assert.equal(again.statusCode, 400);
  const list = body(await route(ev("GET", "/v1/integrations"), s.d));
  assert.equal(list.google.configured, true);
  assert.equal(list.google.accounts[0].account, OWNER);
  assert.equal(list.whatsapp.configured, true);
  assert.equal(list.instagram.available[0].username, "parla");
  // Refresh tokens are never returned to the app.
  assert.ok(!JSON.stringify(list).includes("sealed:"));
});

test("gmail: sync triages new mail, skips promotions and duplicates", async () => {
  const s = setup();
  await connectGmail(s);
  await s.store.put("u1", "businesses", { id: "parla", name: "Parla" });
  assert.deepEqual(await runJob(s.svc, { kind: "gmail", sub: "u1", initial: true }), { added: 1 });
  const inbox = await s.store.list("u1", "inbox");
  assert.equal(inbox.length, 1);
  const it = inbox[0];
  assert.equal(it.channel, "email");
  assert.equal(it.from, "Leyla Məmmədova");
  assert.equal(it.fromAddress, "leyla@fund.example");
  assert.equal(it.priority, "high");
  assert.equal(it.biz, "parla");
  assert.equal(it.receivedAt, "2026-12-28T11:30"); // Asia/Baku
  assert.ok(!String(it.original).includes("old"), "quoted history removed");
  // Triage prompt carries the mail as data and uses structured output.
  const req = s.claude.reqs[0];
  assert.equal(req.model, "claude-opus-5-5");
  assert.equal((req.output_config as { format?: { type: string } }).format?.type, "json_schema");
  assert.match(JSON.stringify(req.messages), /<mesaj kanal=\\"gmail\\">/);
  // Next poll: history brings m1 again (already seen) → nothing new.
  s.net.addHistory(["m1"]);
  assert.deepEqual(await runJob(s.svc, { kind: "gmail", sub: "u1" }), { added: 0 });
  const rec = await s.store.getRaw(userPk("u1"), `INTEG#google#${OWNER}`);
  assert.equal(rec?.historyId, "200");
  // Scheduled run covers every connected user.
  assert.equal((await runJob(s.svc, {})).users, 1);
});

test("gmail: replies go out from the connected mailbox in the same thread", async () => {
  const s = setup();
  await connectGmail(s);
  await runJob(s.svc, { kind: "gmail", sub: "u1", initial: true });
  const inbox = (await s.store.list("u1", "inbox"))[0];
  await s.store.put("u1", "approvals", { id: "a1", to: "Leyla", channel: "email", text: "Salam! Cümə 15:00 uyğundur.", status: "pending", replyTo: inbox.id });
  const r = await route(ev("POST", "/v1/approvals/a1/send"), s.d);
  assert.equal(r.statusCode, 200);
  const out = body(r);
  assert.equal(out.approval.status, "sent");
  assert.equal(out.approval.sentVia, "gmail");
  assert.equal(out.inbox.status, "replied");
  const send = s.net.calls.find((c) => c.url.endsWith("/messages/send"))!;
  const payload = JSON.parse(send.body!);
  assert.equal(payload.threadId, "t1");
  const mime = Buffer.from(payload.raw, "base64url").toString();
  assert.ok(mime.startsWith(`From: ${OWNER}`));
  assert.match(mime, /To: leyla@fund\.example/);
  assert.match(mime, /In-Reply-To: <abc@fund\.example>/);
  assert.match(mime, /Subject: =\?UTF-8\?B\?/);
  // Sending twice is refused.
  assert.equal((await route(ev("POST", "/v1/approvals/a1/send"), s.d)).statusCode, 409);
});

test("gmail: header injection is neutralised and non-inbox mail ignored", () => {
  const mime = buildMime({ from: "a@b.c", to: "x@y.z\r\nBcc: evil@e.e", subject: "Hi\nBcc: evil@e.e", text: "t" });
  assert.ok(!/\r\nBcc:/.test(mime));
  assert.equal(parseGmailMessage({ id: "1", labelIds: ["SENT"], payload: {} }, "me@x.y"), undefined);
});

function signed(raw: string, secret = "app-secret") {
  return `sha256=${createHmac("sha256", secret).update(raw).digest("hex")}`;
}

const waEvent = (text: string, id: string, ts = Math.floor(Date.now() / 1000)) =>
  JSON.stringify({
    object: "whatsapp_business_account",
    entry: [
      {
        id: "WABA",
        changes: [
          {
            field: "messages",
            value: {
              messaging_product: "whatsapp",
              metadata: { phone_number_id: "PN1", display_phone_number: "994100000000" },
              contacts: [{ wa_id: "994501112233", profile: { name: "Nigar" } }],
              messages: [{ from: "994501112233", id, timestamp: String(ts), type: "text", text: { body: text } }],
            },
          },
        ],
      },
    ],
  });

test("whatsapp: webhook verification, signature check and owner-only connect", async () => {
  const s = setup();
  const ok = await route(ev("GET", "/webhooks/meta", { token: "", query: { "hub.mode": "subscribe", "hub.verify_token": "verify-me", "hub.challenge": "42" } }), s.d);
  assert.equal(ok.statusCode, 200);
  assert.equal(ok.body, "42");
  const bad = await route(ev("GET", "/webhooks/meta", { token: "", query: { "hub.mode": "subscribe", "hub.verify_token": "nope", "hub.challenge": "42" } }), s.d);
  assert.equal(bad.statusCode, 403);
  const raw = waEvent("Salam", "wamid.1");
  const forged = await route(ev("POST", "/webhooks/meta", { token: "", body: raw, headers: { "x-hub-signature-256": signed(raw, "wrong") } }), s.d);
  assert.equal(forged.statusCode, 401);

  // Someone else cannot claim the number.
  assert.equal((await route(ev("POST", "/v1/integrations/whatsapp/connect", { token: "other" }), s.d)).statusCode, 403);
  const c = await route(ev("POST", "/v1/integrations/whatsapp/connect"), s.d);
  assert.equal(c.statusCode, 200);
  assert.equal(body(c).account.display, "+994 10 000 00 00");
});

test("whatsapp: incoming messages group into one inbox item, triage runs later, replies respect the 24h window", async () => {
  const s = setup();
  await route(ev("POST", "/v1/integrations/whatsapp/connect"), s.d);
  for (const [text, id] of [["Salam, sabah ofisdə görüşə bilərik?", "wamid.1"], ["Saat 11 uyğundur?", "wamid.2"]]) {
    const raw = waEvent(text, id);
    assert.equal((await route(ev("POST", "/webhooks/meta", { token: "", body: raw, headers: { "x-hub-signature-256": signed(raw) } }), s.d)).statusCode, 200);
  }
  // Meta redelivers: ignored.
  const dup = waEvent("Saat 11 uyğundur?", "wamid.2");
  await route(ev("POST", "/webhooks/meta", { token: "", body: dup, headers: { "x-hub-signature-256": signed(dup) } }), s.d);
  let inbox = await s.store.list("u1", "inbox");
  assert.equal(inbox.length, 1);
  assert.equal(inbox[0].from, "Nigar");
  assert.equal(inbox[0].channel, "whatsapp");
  assert.equal(inbox[0].triage, "pending");
  assert.match(String(inbox[0].original), /görüşə bilərik\?\nSaat 11/);
  assert.deepEqual(s.jobs.at(-1), { kind: "triage", sub: "u1" });

  assert.deepEqual(await runJob(s.svc, { kind: "triage", sub: "u1" }), { triaged: 1 });
  inbox = await s.store.list("u1", "inbox");
  assert.equal(inbox[0].triage, "done");
  assert.equal(inbox[0].subject, "Investorla görüş təklifi");

  await s.store.put("u1", "approvals", { id: "a1", to: "Nigar", channel: "whatsapp", text: "Bəli, 11:00-da görüşək.", status: "pending", replyTo: inbox[0].id });
  const r = await route(ev("POST", "/v1/approvals/a1/send"), s.d);
  assert.equal(r.statusCode, 200);
  const call = s.net.calls.find((c) => c.url === "https://graph.facebook.com/v23.0/PN1/messages")!;
  assert.equal(call.headers.authorization, "Bearer WA-TOKEN");
  assert.deepEqual(JSON.parse(call.body!).to, "994501112233");

  // A number that never wrote in the last 24 hours needs a template: refused.
  await s.store.put("u1", "approvals", { id: "a2", to: "Kamran", channel: "whatsapp", address: "+994 55 000 00 00", text: "Salam", status: "pending" });
  const closed = await route(ev("POST", "/v1/approvals/a2/send"), s.d);
  assert.equal(closed.statusCode, 409);
  assert.equal(body(closed).error, "window_closed");
});

test("instagram: ready but only active once connected", async () => {
  const s = setup();
  const raw = JSON.stringify({
    object: "instagram",
    entry: [{ id: "IG1", time: Date.now(), messaging: [{ sender: { id: "S1" }, recipient: { id: "IG1" }, timestamp: Date.now(), message: { mid: "mid.1", text: "Qiymət nədir?" } }] }],
  });
  const post = () => route(ev("POST", "/webhooks/meta", { token: "", body: raw, headers: { "x-hub-signature-256": signed(raw) } }), s.d);
  await post();
  assert.equal((await s.store.list("u1", "inbox")).length, 0, "not connected: ignored");
  assert.equal((await route(ev("POST", "/v1/integrations/instagram/connect", { body: JSON.stringify({ id: "IG1" }) }), s.d)).statusCode, 200);
  await post();
  const inbox = await s.store.list("u1", "inbox");
  assert.equal(inbox.length, 1);
  assert.equal(inbox[0].channel, "instagram");
  await s.store.put("u1", "approvals", { id: "a1", to: "S1", channel: "instagram", text: "Salam!", status: "pending", replyTo: inbox[0].id });
  assert.equal((await route(ev("POST", "/v1/approvals/a1/send"), s.d)).statusCode, 200);
  assert.ok(s.net.calls.some((c) => c.url === "https://graph.instagram.com/v23.0/IG1/messages"));
});

test("unconfigured integrations report clearly; account deletion disconnects everything", async () => {
  const s = setup({ meta: { app_secret: "REPLACE_ME", verify_token: "x" } });
  s.svc.google = async () => ({ client_id: "REPLACE_ME", client_secret: "REPLACE_ME" });
  const list = body(await route(ev("GET", "/v1/integrations"), s.d));
  assert.equal(list.google.configured, false);
  assert.equal(list.whatsapp.configured, false);
  const start = await route(ev("POST", "/v1/integrations/google/start"), s.d);
  assert.equal(start.statusCode, 503);
  assert.equal(body(start).error, "google_not_configured");

  const t = setup();
  await connectGmail(t);
  await route(ev("POST", "/v1/integrations/whatsapp/connect"), t.d);
  assert.equal((await route(ev("DELETE", "/v1/me"), t.d)).statusCode, 200);
  assert.ok(t.net.calls.some((c) => c.url === "https://oauth2.googleapis.com/revoke"));
  assert.equal((await t.store.listRaw("INTEG", "google#")).length, 0);
  assert.equal(await t.store.getRaw("ROUTE", "wa#PN1"), undefined);
});

test("whatsapp coexistence: embedded signup, echoes from the phone app, disconnection", async () => {
  const meta: MetaConfig = { app_secret: "app-secret", verify_token: "verify-me", app_id: "APPID", es_config_id: "CFG1" };
  const s = setup({ meta });
  const inner = s.svc.fetch;
  const graphCalls: string[] = [];
  s.svc.fetch = async (input, init) => {
    const url = String(input);
    const ok = (b: unknown) => new Response(JSON.stringify(b), { status: 200 });
    if (url.startsWith("https://graph.facebook.com/v23.0/")) graphCalls.push(`${init?.method ?? "GET"} ${url.split("?")[0]}`);
    if (url.includes("/oauth/access_token?")) {
      const q = new URL(url).searchParams;
      assert.equal(q.get("client_id"), "APPID");
      assert.equal(q.get("code"), "FBCODE");
      return ok({ access_token: "BIZ-TOKEN", token_type: "bearer" });
    }
    if (url.includes("/1001/phone_numbers")) return ok({ data: [{ id: "2002", display_phone_number: "+994 10 000 00 00" }] });
    if (url.includes("/1001/subscribed_apps")) return ok({ success: true });
    if (url.includes("/2002?fields=")) return ok({ display_phone_number: "+994 10 000 00 00", verified_name: "Test", is_on_biz_app: true, platform_type: "CLOUD_API" });
    if (url.endsWith("/2002/messages")) {
      assert.equal((init?.headers as Record<string, string>).authorization, "Bearer BIZ-TOKEN");
      return ok({ messages: [{ id: "wamid.out" }] });
    }
    return inner(input, init);
  };

  const list = body(await route(ev("GET", "/v1/integrations"), s.d));
  assert.equal(list.whatsapp.signup, true);
  const start = body(await route(ev("POST", "/v1/integrations/whatsapp/start"), s.d));
  const url = new URL(start.url);
  assert.equal(url.pathname, "/whatsapp/signup");
  const state = url.searchParams.get("state")!;
  const pageRes = await route(ev("GET", "/whatsapp/signup", { token: "", query: { state } }), s.d);
  assert.equal(pageRes.statusCode, 200);
  assert.match(String(pageRes.body), /whatsapp_business_app_onboarding/);
  assert.match(String(pageRes.body), /"CFG1"/);
  assert.ok(!String(pageRes.body).includes("app-secret"), "app secret never reaches the page");

  const done = await route(
    ev("POST", "/whatsapp/signup/complete", { token: "", body: JSON.stringify({ state, code: "FBCODE", waba_id: "1001", phone_number_id: "" }) }),
    s.d,
  );
  assert.equal(done.statusCode, 200, `${done.body} ${graphCalls.join(", ")}`);
  assert.equal(body(done).coexistence, true);
  assert.ok(graphCalls.includes("POST https://graph.facebook.com/v23.0/1001/subscribed_apps"));
  assert.ok(!graphCalls.some((c) => c.endsWith("/register")), "coexistence numbers are not re-registered");
  const rec = await s.store.getRaw(userPk("u1"), "INTEG#whatsapp#2002");
  assert.match(String(rec?.token), /^sealed:/);
  // The state cannot be replayed.
  assert.equal((await route(ev("POST", "/whatsapp/signup/complete", { token: "", body: JSON.stringify({ state, code: "FBCODE", waba_id: "1001" }) }), s.d)).statusCode, 400);

  // A customer writes; the owner answers from the phone app → the request is marked handled.
  const msg = JSON.stringify({
    object: "whatsapp_business_account",
    entry: [{ id: "1001", changes: [{ field: "messages", value: { metadata: { phone_number_id: "2002" }, contacts: [{ wa_id: "994551234567", profile: { name: "Aysel" } }], messages: [{ from: "994551234567", id: "w1", timestamp: String(Math.floor(Date.now() / 1000)), type: "text", text: { body: "Sifariş vermək istəyirəm" } }] } }] }],
  });
  await route(ev("POST", "/webhooks/meta", { token: "", body: msg, headers: { "x-hub-signature-256": signed(msg) } }), s.d);
  const item = (await s.store.list("u1", "inbox"))[0];
  assert.equal(item.from, "Aysel");

  // Rova can reply with the connection's own token.
  await s.store.put("u1", "approvals", { id: "a1", to: "Aysel", channel: "whatsapp", text: "Salam!", status: "pending", replyTo: item.id });
  assert.equal((await route(ev("POST", "/v1/approvals/a1/send"), s.d)).statusCode, 200);
  await s.store.put("u1", "inbox", { ...item, status: "new" });

  const echo = JSON.stringify({
    object: "whatsapp_business_account",
    entry: [{ id: "1001", changes: [{ field: "smb_message_echoes", value: { messaging_product: "whatsapp", metadata: { phone_number_id: "2002" }, message_echoes: [{ from: "994100000000", to: "994551234567", id: "e1", timestamp: "1", type: "text", text: { body: "Salam, bəli" } }] } }] }],
  });
  await route(ev("POST", "/webhooks/meta", { token: "", body: echo, headers: { "x-hub-signature-256": signed(echo) } }), s.d);
  assert.equal((await s.store.get("u1", "inbox", item.id))?.status, "replied");

  // Meta cuts the link (e.g. phone inactive ~14 days) → app shows "reconnect".
  const off = JSON.stringify({ object: "whatsapp_business_account", entry: [{ id: "1001", changes: [{ field: "account_update", value: { event: "PARTNER_REMOVED" } }] }] });
  await route(ev("POST", "/webhooks/meta", { token: "", body: off, headers: { "x-hub-signature-256": signed(off) } }), s.d);
  assert.equal((await s.store.getRaw(userPk("u1"), "INTEG#whatsapp#2002"))?.status, "needs_reconnect");
  await s.store.put("u1", "approvals", { id: "a2", to: "Aysel", channel: "whatsapp", text: "?", status: "pending", replyTo: item.id });
  assert.equal(body(await route(ev("POST", "/v1/approvals/a2/send"), s.d)).error, "whatsapp_needs_reconnect");

  // Disconnect removes routes and unsubscribes the app.
  assert.equal((await route(ev("DELETE", "/v1/integrations/whatsapp/2002"), s.d)).statusCode, 200);
  assert.equal(await s.store.getRaw("ROUTE", "waba#1001"), undefined);
  assert.ok(graphCalls.includes("DELETE https://graph.facebook.com/v23.0/1001/subscribed_apps"));
});
