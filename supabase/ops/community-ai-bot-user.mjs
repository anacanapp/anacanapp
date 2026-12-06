#!/usr/bin/env node
// Creates the Anacan AI bot auth user ai@anacan.az (Node 22, no dependencies). Idempotent. Run by the lead once,
// after migration 20261206120000_community_ai_bot.sql, then run supabase/ops/community_ai_bot_link.sql.
//
//   SUPABASE_URL=https://api.anacan.az SUPABASE_SERVICE_ROLE_KEY=... node supabase/ops/community-ai-bot-user.mjs
//
// * The password is 48 random bytes, generated here and sent only to GoTrue's admin API. It is never printed,
//   logged or written anywhere: nobody logs in as the bot. The worker writes as the bot user id with the service role.
// * email_confirm = true, so no confirmation e-mail is sent and the address is marked confirmed.
// * If the user already exists (422 email_exists / already registered) nothing is changed; the id is looked up.
// * Prints only the user id and whether it was created. The service-role key is read from the environment only.
import { randomBytes } from 'node:crypto';

const EMAIL = 'ai@anacan.az';
const base = (process.env.SUPABASE_URL ?? '').replace(/\/+$/, '');
const key = process.env.SUPABASE_SERVICE_ROLE_KEY ?? '';
if (!/^https:\/\//.test(base) || key.length < 20) {
  console.error('Set SUPABASE_URL (https://...) and SUPABASE_SERVICE_ROLE_KEY in the environment.');
  process.exit(2);
}
const headers = { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' };

async function findExisting() {
  // GoTrue admin list (paged); the bot is looked up by exact e-mail. Stops after 100 pages.
  for (let page = 1; page <= 100; page++) {
    const res = await fetch(`${base}/auth/v1/admin/users?page=${page}&per_page=1000`, { headers, signal: AbortSignal.timeout(30_000) });
    if (!res.ok) throw new Error(`admin_list_failed_${res.status}`);
    const body = await res.json();
    const users = Array.isArray(body?.users) ? body.users : [];
    const hit = users.find((u) => String(u?.email ?? '').toLowerCase() === EMAIL);
    if (hit) return hit;
    if (users.length < 1000) return null;
  }
  return null;
}

const res = await fetch(`${base}/auth/v1/admin/users`, {
  method: 'POST',
  headers,
  signal: AbortSignal.timeout(30_000),
  body: JSON.stringify({
    email: EMAIL,
    password: randomBytes(48).toString('base64url'),
    email_confirm: true,
    user_metadata: { name: 'Anacan AI', full_name: 'Anacan AI' },
    app_metadata: { anacan_bot: 'community_ai' },
  }),
});
if (res.ok) {
  const user = await res.json();
  console.log(JSON.stringify({ created: true, user_id: user?.id ?? user?.user?.id ?? null }));
  process.exit(0);
}
const text = await res.text().catch(() => '');
if (res.status === 422 || /already|exists|registered/i.test(text)) {
  const user = await findExisting();
  if (!user) {
    console.error('The e-mail is taken but the user was not found in the admin list.');
    process.exit(1);
  }
  console.log(JSON.stringify({ created: false, user_id: user.id, email_confirmed: Boolean(user.email_confirmed_at ?? user.confirmed_at) }));
  process.exit(0);
}
// Never echo the request (it holds the password); the response body has no secrets but is shortened anyway.
console.error(`create_failed ${res.status} ${text.slice(0, 200)}`);
process.exit(1);
