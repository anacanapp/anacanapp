import assert from "node:assert/strict";
import { test } from "node:test";
import type { APIGatewayProxyEventV2 } from "aws-lambda";
import type Anthropic from "@anthropic-ai/sdk";
import { route, type Deps } from "../lambda/handler.js";
import { MemoryStore } from "../lambda/store.js";
import { bizForecast, personalForecast } from "../lambda/forecast.js";
import type { ClaudeLike } from "../lambda/ai.js";

function ev(method: string, path: string, body?: unknown, token = "good"): APIGatewayProxyEventV2 {
  return {
    rawPath: path,
    headers: token ? { authorization: `Bearer ${token}` } : {},
    body: body === undefined ? undefined : JSON.stringify(body),
    isBase64Encoded: false,
    requestContext: { http: { method } },
  } as unknown as APIGatewayProxyEventV2;
}

function deps(claude?: ClaudeLike) {
  const store = new MemoryStore();
  const deleted: string[] = [];
  const d: Deps = {
    store,
    async auth(t) {
      if (t === "good") return { sub: "u1", username: "u1-name" };
      if (t === "other") return { sub: "u2", username: "u2-name" };
      throw new Error("bad");
    },
    claude: async () => claude ?? fakeClaude([]),
    async deleteLogin(u) {
      deleted.push(u);
    },
  };
  return { d, store, deleted };
}

const body = (r: { body?: string }) => JSON.parse(r.body ?? "{}");

test("rejects missing and bad tokens", async () => {
  const { d } = deps();
  assert.equal((await route(ev("GET", "/v1/me", undefined, ""), d)).statusCode, 401);
  assert.equal((await route(ev("GET", "/v1/me", undefined, "bad"), d)).statusCode, 401);
  assert.equal((await route(ev("GET", "/health", undefined, ""), d)).statusCode, 200);
});

test("profile round trip and validation", async () => {
  const { d } = deps();
  const r = await route(ev("PUT", "/v1/me", { name: "Türkan", address: "Türkan xanım", budget: 3800, hacked: true }), d);
  assert.equal(r.statusCode, 200);
  const p = body(r).profile;
  assert.equal(p.address, "Türkan xanım");
  assert.equal(p.budget, 3800);
  assert.equal(p.hacked, undefined);
  assert.equal((await route(ev("PUT", "/v1/me", { budget: "lots" }), d)).statusCode, 400);
});

test("items are per user and validated", async () => {
  const { d } = deps();
  assert.equal((await route(ev("PUT", "/v1/items/tasks/t1", { title: "A" }), d)).statusCode, 200);
  assert.equal((await route(ev("PUT", "/v1/items/nope/t1", { title: "A" }), d)).statusCode, 404);
  assert.equal((await route(ev("PUT", "/v1/items/tasks/bad id", { title: "A" }), d)).statusCode, 400);
  assert.equal((await route(ev("PUT", "/v1/items/tasks/t2", [1, 2]), d)).statusCode, 400);
  const mine = body(await route(ev("GET", "/v1/items/tasks"), d)).items;
  assert.equal(mine.length, 1);
  const theirs = body(await route(ev("GET", "/v1/items/tasks", undefined, "other"), d)).items;
  assert.equal(theirs.length, 0);
  const sync = body(await route(ev("GET", "/v1/sync"), d));
  assert.equal(sync.items.tasks.length, 1);
  assert.ok(Array.isArray(sync.items.people));
  assert.equal((await route(ev("DELETE", "/v1/items/tasks/t1"), d)).statusCode, 200);
  assert.equal(body(await route(ev("GET", "/v1/items/tasks"), d)).items.length, 0);
});

test("account deletion removes data and login", async () => {
  const { d, store, deleted } = deps();
  await route(ev("PUT", "/v1/items/tasks/t1", { title: "A" }), d);
  await route(ev("PUT", "/v1/me", { name: "X" }), d);
  const r = await route(ev("DELETE", "/v1/me"), d);
  assert.equal(r.statusCode, 200);
  assert.deepEqual(deleted, ["u1-name"]);
  assert.equal((await store.list("u1", "tasks")).length, 0);
});

function fakeClaude(script: Anthropic.Beta.BetaMessage["content"][]): ClaudeLike & { calls: unknown[] } {
  const calls: unknown[] = [];
  let i = 0;
  return {
    calls,
    beta: {
      messages: {
        async create(b) {
          calls.push(JSON.parse(JSON.stringify(b)));
          const content = script[i++] ?? [{ type: "text", text: "Hazırdır.", citations: null }];
          const usesTool = content.some((c) => c.type === "tool_use");
          return {
            id: `m${i}`,
            type: "message",
            role: "assistant",
            model: "x",
            content,
            stop_reason: usesTool ? "tool_use" : "end_turn",
          } as unknown as Anthropic.Beta.BetaMessage;
        },
      },
    },
  };
}

test("chat runs tools, queues drafts for approval and reports changes", async () => {
  const claude = fakeClaude([
    [
      { type: "tool_use", id: "a", name: "add_event", input: { title: "Investor zəngi", start: "2026-12-22T10:00" } },
      { type: "tool_use", id: "b", name: "draft_message", input: { to: "Dayə", channel: "whatsapp", text: "Salam!" } },
    ] as Anthropic.Beta.BetaMessage["content"],
    [{ type: "text", text: "Görüşü qoydum, qaralamanı təsdiqinizə qoydum.", citations: null }] as Anthropic.Beta.BetaMessage["content"],
  ]);
  const { d, store } = deps(claude);
  await store.putProfile("u1", { ...(await store.getProfile("u1")), name: "Türkan", address: "Türkan xanım" });
  const r = await route(ev("POST", "/v1/chat", { messages: [{ role: "user", text: "Bazar ertəsi 10-da investor zəngi qoy, dayəyə də yaz" }] }), d);
  assert.equal(r.statusCode, 200, r.body);
  const out = body(r);
  assert.match(out.reply, /təsdiqinizə/);
  assert.deepEqual(out.changed.sort(), ["approvals", "events"]);
  const events = await store.list("u1", "events");
  assert.equal(events[0].end, "2026-12-22T10:30");
  const approvals = await store.list("u1", "approvals");
  assert.equal(approvals[0].status, "pending");
  // second request carries the tool results back in one user message
  const second = claude.calls[1] as { messages: { role: string; content: { type: string }[] }[]; tools: unknown[]; fallbacks: string };
  const last = second.messages[second.messages.length - 1];
  assert.equal(last.role, "user");
  assert.equal(last.content.filter((c) => c.type === "tool_result").length, 2);
  assert.equal(second.fallbacks, "default");
  // context block reaches the model with the address form
  const first = claude.calls[0] as { messages: { content: { text: string }[] }[] };
  assert.match(first.messages[0].content[0].text, /Türkan xanım/);
});

test("chat rejects bad input and enforces the daily limit", async () => {
  const { d, store } = deps();
  assert.equal((await route(ev("POST", "/v1/chat", { messages: [] }), d)).statusCode, 400);
  assert.equal((await route(ev("POST", "/v1/chat", { messages: [{ role: "assistant", text: "x" }] }), d)).statusCode, 400);
  const day = new Date().toISOString().slice(0, 10);
  store.usage.set(`u1|${day}`, 10_000);
  assert.equal((await route(ev("POST", "/v1/chat", { messages: [{ role: "user", text: "salam" }] }), d)).statusCode, 429);
});

test("personal forecast", () => {
  const txns = [
    { id: "1", date: "2026-12-05", amount: 300, category: "groceries" },
    { id: "2", date: "2026-12-10", amount: 600, category: "child" },
    { id: "3", date: "2026-11-25", amount: 300, category: "restaurant" },
    { id: "4", date: "2026-12-12", amount: 17, category: "subscription" },
    { id: "5", date: "2026-12-12", amount: 5000, income: true },
  ];
  const subs = [
    { id: "s1", name: "Netflix", amount: 26, day: 23, active: true },
    { id: "s2", name: "Canva", amount: 22, day: 27, active: true, used: false },
    { id: "s3", name: "Old", amount: 99, day: 25, active: false },
    { id: "s4", name: "Past", amount: 10, day: 3, active: true },
  ];
  const bills = [{ id: "b1", name: "Dayə", amount: 400, day: 25, active: true }];
  const f = personalForecast("2026-12-20", 3800, txns, subs, bills);
  assert.equal(f.spent, 917);
  assert.equal(f.daysLeft, 11);
  assert.equal(f.subsRest, 48);
  assert.equal(f.billsRest, 400);
  assert.equal(f.avgDaily, 40); // (300+600+300)/30
  assert.equal(f.need, 48 + 400 + 440);
  assert.equal(f.projected, 917 + 888);
  assert.equal(f.overBudget, 917 + 888 - 3800);
  assert.deepEqual(f.unusedSubs, [{ name: "Canva", amount: 22 }]);
  assert.equal(f.nextMonth, Math.round((58 + 400 + 40 * 31) / 10) * 10);
});

test("business forecast with scenarios and low point", () => {
  const biz = [{ id: "parla", name: "Parla", cash: 10000 }];
  const flows = [
    { id: "1", biz: "parla", date: "2026-12-22", amount: 12000, dir: "out" },
    { id: "2", biz: "parla", date: "2026-12-28", amount: 8000, dir: "in", sure: false, note: "Grant" },
  ];
  const base = bizForecast("2026-12-20", biz, flows, "base");
  assert.equal(base.items[0].endCash, 10000 - 12000 + 6800);
  assert.deepEqual(base.items[0].lowPoint, { date: "2026-12-22", cash: -2000 });
  assert.ok(base.items[0].risks.some((r) => r.includes("mənfiyə")));
  const cautious = bizForecast("2026-12-20", biz, flows, "cautious");
  assert.equal(cautious.items[0].endCash, 10000 - 12000 + 4000);
  assert.equal(base.total.cash, 10000);
  assert.equal(base.total.daily.length, 12);
});
