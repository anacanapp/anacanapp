import type { APIGatewayProxyEventV2, APIGatewayProxyStructuredResultV2 } from "aws-lambda";
import { CognitoJwtVerifier } from "aws-jwt-verify";
import {
  AdminDeleteUserCommand,
  AdminGetUserCommand,
  CognitoIdentityProviderClient,
} from "@aws-sdk/client-cognito-identity-provider";
import { chat, type ChatTurn, type ClaudeLike } from "./ai.js";
import { COLLECTIONS, cleanItem, cleanProfile, HttpError, isCollection, validId } from "./collections.js";
import type { Store } from "./store.js";
import { IntegrationError } from "./integrations/google.js";
import { disconnectAll, publicRoute, userRoute } from "./integrations/routes.js";
import type { Services } from "./integrations/services.js";
import { liveServices } from "./live.js";

const CHAT_DAILY_LIMIT = Number(process.env.CHAT_DAILY_LIMIT || 300);

export interface Deps {
  store: Store;
  /** Resolves the bearer token to the user's id (Cognito sub) and username. */
  auth(token: string): Promise<{ sub: string; username: string }>;
  claude(): Promise<ClaudeLike>;
  deleteLogin(username: string): Promise<void>;
  /** The verified e-mail of the login; connecting WhatsApp/Instagram checks it. */
  userEmail?(username: string): Promise<string>;
  /** Integrations (Gmail, WhatsApp, Instagram). Missing in tests that don't need them. */
  svc?: Services;
}

function servicesOf(d: Deps): Services {
  if (d.svc) return d.svc;
  const off = async () => undefined;
  return {
    store: d.store,
    claude: d.claude,
    fetch: () => Promise.reject(new Error("network disabled")),
    sealer: { seal: async (v) => v, open: async (v) => v },
    google: off,
    meta: off,
    runLater: async () => {},
  };
}

const json = (status: number, body: unknown): APIGatewayProxyStructuredResultV2 => ({
  statusCode: status,
  headers: { "content-type": "application/json; charset=utf-8" },
  body: JSON.stringify(body),
});

function parseBody(e: APIGatewayProxyEventV2): unknown {
  if (!e.body) return {};
  const raw = e.isBase64Encoded ? Buffer.from(e.body, "base64").toString("utf8") : e.body;
  if (raw.length > 200_000) throw new HttpError(413, "body too large");
  try {
    return JSON.parse(raw);
  } catch {
    throw new HttpError(400, "invalid JSON");
  }
}

function chatTurns(body: unknown): ChatTurn[] {
  const raw = (body as { messages?: unknown })?.messages;
  if (!Array.isArray(raw) || raw.length === 0) throw new HttpError(400, "messages required");
  const turns = raw.slice(-20).map((m) => {
    const role = (m as ChatTurn)?.role;
    const text = (m as ChatTurn)?.text;
    if ((role !== "user" && role !== "assistant") || typeof text !== "string" || !text.trim()) {
      throw new HttpError(400, "each message needs role and text");
    }
    return { role, text: text.slice(0, 4000) };
  });
  while (turns.length && turns[0].role !== "user") turns.shift();
  if (!turns.length || turns[turns.length - 1].role !== "user") throw new HttpError(400, "last message must be from the user");
  return turns;
}

export async function route(e: APIGatewayProxyEventV2, deps: Deps): Promise<APIGatewayProxyStructuredResultV2> {
  const method = e.requestContext.http.method;
  const path = e.rawPath.replace(/\/+$/, "") || "/";
  if (method === "OPTIONS") return { statusCode: 204 };
  if (path === "/health") return json(200, { ok: true });
  const svc = servicesOf(deps);
  const pub = await publicRoute(e, svc);
  if (pub) return pub;

  const header = e.headers?.authorization || e.headers?.Authorization || "";
  const token = header.startsWith("Bearer ") ? header.slice(7) : "";
  if (!token) return json(401, { error: "missing token" });
  let who: { sub: string; username: string };
  try {
    who = await deps.auth(token);
  } catch {
    return json(401, { error: "invalid token" });
  }
  const user = who.sub;
  const { store } = deps;

  try {
    if (path === "/v1/me" && method === "GET") return json(200, { profile: await store.getProfile(user) });
    if (path === "/v1/me" && method === "PUT") {
      const p = cleanProfile(await store.getProfile(user), parseBody(e));
      await store.putProfile(user, p);
      return json(200, { profile: p });
    }
    if (path === "/v1/me" && method === "DELETE") {
      await disconnectAll(svc, user);
      const removed = await store.deleteAll(user);
      await deps.deleteLogin(who.username);
      return json(200, { ok: true, removed });
    }
    if (path === "/v1/sync" && method === "GET") {
      const lists = await Promise.all(COLLECTIONS.map((c) => store.list(user, c)));
      return json(200, {
        profile: await store.getProfile(user),
        items: Object.fromEntries(COLLECTIONS.map((c, i) => [c, lists[i]])),
      });
    }
    if (path === "/v1/chat" && method === "POST") {
      const turns = chatTurns(parseBody(e));
      const day = new Date().toISOString().slice(0, 10);
      if ((await store.bumpUsage(user, day)) > CHAT_DAILY_LIMIT) {
        return json(429, { error: "daily chat limit reached" });
      }
      return json(200, await chat(store, user, turns, await deps.claude()));
    }

    const integ = await userRoute(
      e,
      svc,
      {
        sub: user,
        email: async () => {
          if (!deps.userEmail) throw new IntegrationError(503, "email_unavailable");
          return deps.userEmail(who.username);
        },
      },
      () => parseBody(e),
    );
    if (integ) return integ;

    const m = path.match(/^\/v1\/items\/([a-z]+)(?:\/([^/]+))?$/);
    if (m) {
      const [, col, id] = m;
      if (!isCollection(col)) return json(404, { error: "unknown collection" });
      if (!id && method === "GET") return json(200, { items: await store.list(user, col) });
      if (id && !validId(id)) return json(400, { error: "invalid id" });
      if (id && method === "GET") {
        const it = await store.get(user, col, id);
        return it ? json(200, { item: it }) : json(404, { error: "not found" });
      }
      if (id && method === "PUT") {
        const item = cleanItem(id, parseBody(e));
        await store.put(user, col, item);
        return json(200, { item });
      }
      if (id && method === "DELETE") {
        await store.remove(user, col, id);
        return json(200, { ok: true });
      }
    }
    return json(404, { error: "not found" });
  } catch (err) {
    if (err instanceof HttpError) return json(err.status, { error: err.message });
    if (err instanceof IntegrationError) {
      if (err.status >= 500) console.error("integration failed", path, err.code);
      return json(err.status, { error: err.code });
    }
    // An unusable Anthropic key surfaces as the SDK's 401/403; that is our setup, not the user's session.
    const status = (err as { status?: number }).status;
    if (path === "/v1/chat" && (status === 401 || status === 403 || (err as Error).message === "AI key is not configured")) {
      console.error("AI key rejected or missing");
      return json(503, { error: "ai_not_configured" });
    }
    console.error("request failed", method, path, err);
    return json(500, { error: "internal error" });
  }
}

let deps: Deps | undefined;
function liveDeps(): Deps {
  if (deps) return deps;
  const verifier = CognitoJwtVerifier.create({
    userPoolId: process.env.USER_POOL_ID!,
    clientId: process.env.USER_POOL_CLIENT_ID!,
    tokenUse: "access",
  });
  const cognito = new CognitoIdentityProviderClient({});
  const svc = liveServices();
  deps = {
    store: svc.store,
    svc,
    async auth(token) {
      const p = await verifier.verify(token);
      return { sub: p.sub, username: String(p.username ?? p.sub) };
    },
    claude: svc.claude,
    async deleteLogin(username) {
      await cognito.send(new AdminDeleteUserCommand({ UserPoolId: process.env.USER_POOL_ID!, Username: username }));
    },
    async userEmail(username) {
      const u = await cognito.send(new AdminGetUserCommand({ UserPoolId: process.env.USER_POOL_ID!, Username: username }));
      const attr = (n: string) => u.UserAttributes?.find((a) => a.Name === n)?.Value;
      if (attr("email_verified") !== "true") throw new IntegrationError(403, "email_not_verified");
      return String(attr("email") ?? "").toLowerCase();
    },
  };
  return deps;
}

export const handler = (e: APIGatewayProxyEventV2) => route(e, liveDeps());
