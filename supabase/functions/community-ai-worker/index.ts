// community-ai-worker: the Anacan AI community bot (POST, header x-cron-secret = CRON_SECRET only).
//
//   {}                              one run: claims due posts (visible for 180-240 s), decides, acts; the 1-minute timer
//   {"mode":"dry-run","limit":10}   shadow preview of the most recent visible posts; writes nothing, ignores the kill switch
//   {"mode":"status"}               config (without secrets) + queue counts
//
// Writes run with the service role as the bot user id (author = bot); the bot never signs in from a client.
// Only the post text and its language go to the model (no ids, names or profile data). Logs hold counts and
// reason codes only, never post text. Config: app_settings.community_ai (docs/community-ai/DEPLOY.md).
import { createClient } from 'npm:@supabase/supabase-js@2';
import { callGeminiSmart } from '../_shared/vertex-ai.ts';
import { handleInteractionPush } from '../_shared/interaction-push.ts';
import { parseConfig, type PostContext } from './policy.ts';
import { dryRun, type GenerateRequest, runWorker, type WorkerDeps } from './worker.ts';

const headers = { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' };
const json = (status: number, body: Record<string, unknown>) => new Response(JSON.stringify(body), { status, headers });

/** Only the timer's secret header (constant-time compare), like web-premium-renew. */
function authorized(req: Request): boolean {
  const expected = Deno.env.get('CRON_SECRET') ?? '';
  const got = req.headers.get('x-cron-secret') ?? '';
  if (expected.length < 16 || got.length !== expected.length) return false;
  let diff = 0;
  for (let i = 0; i < expected.length; i++) diff |= expected.charCodeAt(i) ^ got.charCodeAt(i);
  return diff === 0;
}

const SAFETY = ['HARM_CATEGORY_HARASSMENT', 'HARM_CATEGORY_HATE_SPEECH', 'HARM_CATEGORY_SEXUALLY_EXPLICIT', 'HARM_CATEGORY_DANGEROUS_CONTENT']
  .map((category) => ({ category, threshold: 'BLOCK_LOW_AND_ABOVE' }));

async function generate(req: GenerateRequest, models: string[]) {
  for (const model of models) {
    try {
      const resp = await callGeminiSmart(model, {
        ...(req.system ? { systemInstruction: { parts: [{ text: req.system }] } } : {}),
        contents: [{ role: 'user', parts: [{ text: req.user }] }],
        generationConfig: {
          temperature: req.temperature, maxOutputTokens: req.maxTokens, responseMimeType: 'application/json', responseSchema: req.schema,
          ...(model === 'gemini-2.5-flash' ? { thinkingConfig: { thinkingBudget: 0 } } : {}),
        },
        safetySettings: SAFETY,
      });
      if (!resp.ok) { await resp.body?.cancel(); continue; }
      const data = await resp.json();
      const text = data?.candidates?.[0]?.content?.parts?.[0]?.text;
      if (typeof text === 'string') return { data: JSON.parse(text), model };
    } catch { /* next model */ }
  }
  return null;
}

function deps(): WorkerDeps {
  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    { auth: { persistSession: false, autoRefreshToken: false } });
  const rpc = async <T>(name: string, args: Record<string, unknown>): Promise<T> => {
    const { data, error } = await admin.rpc(name, args);
    if (error) throw new Error(`rpc_${name}`);
    return data as T;
  };
  return {
    loadConfig: () => rpc<unknown>('community_ai_config_v1', {}),
    claim: async (limit) => (await rpc<{ post_id: string }[]>('community_ai_claim_v1', { p_limit: limit, p_lease_seconds: 240 })) ?? [],
    context: (postId, botId, shadow) => rpc<PostContext>('community_ai_post_context_v1', { p_post: postId, p_bot: botId, p_shadow: shadow }),
    generate,
    postReply: (postId, botId, text, kind) => rpc<string | null>('community_ai_post_reply_v1', { p_post: postId, p_bot: botId, p_content: text, p_kind: kind }),
    like: async (postId, botId) => (await rpc<boolean>('community_ai_like_v1', { p_post: postId, p_bot: botId })) === true,
    // The app's own comment notification (send-push-notification pipeline: preferences, durable claim, in-app row,
    // FCM, send log), called in-process with the bot as the verified caller. It finds the bot's comment of the last
    // 2 minutes on the post. Likes never call this, so bot likes send no notification.
    notify: async (authorId, postId, botId) => {
      const request = new Request('http://internal/send-push-notification', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ userId: authorId, title: 'Anacan AI', body: 'Anacan AI', data: { context: 'community_post', type: 'community_comment', postId } }),
      });
      const res = await handleInteractionPush(request, {
        requireUser: () => Promise.resolve({ user: { id: botId }, error: null }),
        serviceClient: () => admin,
        env: (name) => Deno.env.get(name),
      });
      const body = await res.json().catch(() => ({}));
      return res.ok ? (typeof body.skipped === 'string' ? body.skipped : 'sent') : `http_${res.status}`;
    },
    alert: async (postId, botId, reason) => {
      // Existing moderation queue (Admin → Moderasiya, post_reports pending). One open AI report per post.
      const { data: open } = await admin.from('post_reports').select('id').eq('post_id', postId).eq('reporter_id', botId).eq('status', 'pending').limit(1);
      if (open?.length) return;
      const { error } = await admin.from('post_reports').insert({
        post_id: postId, reporter_id: botId, reason, status: 'pending',
        description: reason === 'ai_crisis'
          ? 'Anacan AI: possible self-harm / crisis post. The fixed crisis line was posted. Please check.'
          : 'Anacan AI: possible urgent health warning sign. The fixed "contact your doctor / emergency" line was posted. Please check.',
      });
      if (error) throw new Error('alert_failed');
    },
    audit: async (row) => {
      const { error } = await admin.from('community_ai_actions').insert(row);
      if (error) throw new Error('audit_failed');
    },
    finish: async (postId, outcome, reason) => { await rpc('community_ai_finish_v1', { p_post: postId, p_outcome: outcome, p_reason: reason }); },
    recentPosts: async (limit) => ((await rpc<unknown[]>('community_ai_recent_posts_v1', { p_limit: limit })) ?? [])
      .map((r) => typeof r === 'string' ? r : (r as Record<string, string>)?.community_ai_recent_posts_v1).filter(Boolean),
    prune: async () => { await rpc('community_ai_prune_v1', {}); },
    now: () => new Date(),
    log: (event) => console.log(JSON.stringify(event)),
  };
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json(405, { error: 'method_not_allowed' });
  if (!authorized(req)) return json(401, { error: 'unauthorized' });
  const body = await req.json().catch(() => ({})) as Record<string, unknown>;
  try {
    const d = deps();
    if (body.mode === 'dry-run') {
      const limit = typeof body.limit === 'number' ? body.limit : 10;
      const result = await dryRun(d, limit);
      console.log(JSON.stringify({ event: 'community_ai_dry_run', items: result.items.length }));
      return json(200, { mode: 'dry-run', ...result });
    }
    if (body.mode === 'status') {
      const cfg = parseConfig(await d.loadConfig());
      const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
      const counts: Record<string, number | null> = {};
      for (const state of ['pending', 'processing', 'done', 'skipped', 'failed']) {
        const { count } = await admin.from('community_ai_queue').select('post_id', { count: 'exact', head: true }).eq('state', state);
        counts[state] = count ?? null;
      }
      return json(200, { mode: 'status', enabled: cfg.enabled, shadow: cfg.shadow, bot_configured: cfg.botUserId !== null,
        delay_seconds: [cfg.minDelaySeconds, cfg.maxDelaySeconds], caps: { replies: cfg.dailyReplyCap, likes: cfg.dailyLikeCap, per_author: cfg.perAuthorDailyCap }, queue: counts });
    }
    const summary = await runWorker(d);
    console.log(JSON.stringify({ event: 'community_ai_run', ...summary }));
    return json(200, { ...summary });
  } catch (error) {
    console.error('[community-ai-worker] failed', String((error as Error)?.message ?? '').slice(0, 60));
    return json(503, { error: 'worker_unavailable' });
  }
});
