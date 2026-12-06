// Orchestration of the Anacan AI community bot. All I/O is injected (index.ts wires Supabase, Gemini and push), so
// the whole flow runs in worker_test.ts with fakes. Logs and the audit table never hold post text.

import {
  type AiConfig, buildUserPrompt, type Decision, filterReply, modelDecision, parseConfig, postLanguage, type PostContext,
  RESPONSE_SCHEMA, routePost, SYSTEM_PROMPT, VERIFY_SCHEMA, verifyPrompt, withLikeLimits,
} from './policy.ts';

export interface GenerateRequest { system?: string; user: string; schema: Record<string, unknown>; temperature: number; maxTokens: number }
export interface GenerateResult { data: unknown; model: string }

export interface AuditRow {
  post_id: string; action: Decision['action'] | 'error'; reason_code: string; model: string | null; language: string | null;
  shadow: boolean; liked: boolean; comment_id: string | null; bot_text: string | null;
}

export interface WorkerDeps {
  loadConfig(): Promise<unknown>;
  claim(limit: number): Promise<{ post_id: string }[]>;
  context(postId: string, botId: string, shadow: boolean): Promise<PostContext>;
  /** One model call; tries the models in order. null = no usable answer. */
  generate(req: GenerateRequest, models: string[]): Promise<GenerateResult | null>;
  postReply(postId: string, botId: string, text: string, kind: 'reply' | 'red_flag' | 'crisis' | 'loss'): Promise<string | null>;
  like(postId: string, botId: string): Promise<boolean>;
  /** Push + in-app notification to the post author for the bot's comment (the app's own pipeline). */
  notify(authorId: string, postId: string, botId: string): Promise<string>;
  /** Moderator alert (post_reports row). */
  alert(postId: string, botId: string, reason: string): Promise<void>;
  audit(row: AuditRow): Promise<void>;
  finish(postId: string, outcome: 'done' | 'skipped' | 'failed' | 'retry', reason: string): Promise<void>;
  recentPosts(limit: number): Promise<string[]>;
  prune?(): Promise<void>;
  now(): Date;
  log?(event: Record<string, unknown>): void;
}

/** Full decision for one post: deterministic routing, then (if needed) the model, the output filter and the check. */
export async function decidePost(ctx: PostContext, cfg: AiConfig, deps: Pick<WorkerDeps, 'generate'>, opts: { now: Date; ignoreAge?: boolean }): Promise<Decision> {
  const routed = routePost(ctx, cfg, opts);
  if (routed !== 'model') return withLikeLimits(routed, ctx, cfg);
  const language = postLanguage(ctx);
  const models = [cfg.model, cfg.fallbackModel];
  const out = await deps.generate({ system: SYSTEM_PROMPT, user: buildUserPrompt(ctx.post!.content, language), schema: RESPONSE_SCHEMA, temperature: 0.2, maxTokens: 300 }, models);
  if (!out) return { action: 'skip', reason: 'model_error', like: false, alert: false };
  let d = modelDecision(out.data, language, ctx.author?.country_code);
  d = { ...d, model: out.model };
  if (d.action === 'reply') {
    const violation = filterReply(d.text ?? '', language);
    if (violation) return { action: 'skip', reason: `filtered_${violation}`, like: false, alert: false, model: out.model };
    d = { ...d, text: (d.text ?? '').trim().replace(/\s+/g, ' ') };
    if (cfg.verify) {
      const check = await deps.generate({ user: verifyPrompt(d.text!, language), schema: VERIFY_SCHEMA, temperature: 0, maxTokens: 20 }, models);
      if ((check?.data as { ok?: unknown } | undefined)?.ok !== true) {
        return { action: 'skip', reason: check ? 'verify_rejected' : 'verify_error', like: false, alert: false, model: out.model };
      }
    }
  }
  return withLikeLimits(d, ctx, cfg);
}

export interface RunSummary {
  status: 'off' | 'no_bot' | 'ok';
  shadow?: boolean;
  claimed: number;
  replies: number;
  templates: number;
  likes: number;
  drafts: number;
  skipped: number;
  errors: number;
  notify: Record<string, number>;
}

/** One scheduled run: claim due posts, decide, act (or store drafts in shadow mode), audit, finish. */
export async function runWorker(deps: WorkerDeps, opts: { budgetMs?: number } = {}): Promise<RunSummary> {
  const summary: RunSummary = { status: 'ok', claimed: 0, replies: 0, templates: 0, likes: 0, drafts: 0, skipped: 0, errors: 0, notify: {} };
  const cfg = parseConfig(await deps.loadConfig());
  if (!cfg.enabled) return { ...summary, status: 'off' };
  if (!cfg.botUserId) return { ...summary, status: 'no_bot' };
  const bot = cfg.botUserId;
  summary.shadow = cfg.shadow;
  const started = deps.now().getTime();
  const budget = opts.budgetMs ?? 50_000;
  const items = await deps.claim(cfg.batchSize);
  summary.claimed = items.length;

  for (const { post_id } of items) {
    if (deps.now().getTime() - started > budget) {
      await deps.finish(post_id, 'retry', 'deadline').catch(() => {});
      continue;
    }
    let language: string | null = null;
    try {
      const ctx = await deps.context(post_id, bot, cfg.shadow);
      language = ctx.found ? postLanguage(ctx) : null;
      const d = await decidePost(ctx, cfg, deps, { now: deps.now() });
      const row: AuditRow = {
        post_id, action: d.action, reason_code: d.reason, model: d.model ?? null, language, shadow: cfg.shadow,
        liked: false, comment_id: null, bot_text: d.text ?? null,
      };
      const writes = d.text !== undefined && d.action !== 'skip' && d.action !== 'like_only';

      if (cfg.shadow) {
        // Nothing is posted, liked, pushed or reported: the decision is stored for review.
        row.liked = d.like;
        if (writes) summary.drafts++;
        else if (d.action === 'skip') summary.skipped++;
      } else {
        if (writes) {
          const commentId = await deps.postReply(post_id, bot, d.text!, d.action as 'reply' | 'red_flag' | 'crisis' | 'loss');
          if (commentId) {
            row.comment_id = commentId;
            if (d.action === 'reply') summary.replies++; else summary.templates++;
            const outcome = await deps.notify(ctx.post!.user_id, post_id, bot).catch(() => 'notify_error');
            summary.notify[outcome] = (summary.notify[outcome] ?? 0) + 1;
          } else {
            row.reason_code = `${d.reason}_not_posted`.slice(0, 60);
            row.bot_text = null;
          }
        }
        if (d.alert) await deps.alert(post_id, bot, d.action === 'crisis' ? 'ai_crisis' : 'ai_red_flag').catch(() => { summary.errors++; });
        if (d.like) {
          row.liked = await deps.like(post_id, bot);
          if (row.liked) summary.likes++;
        }
        if (d.action === 'skip') summary.skipped++;
      }
      await deps.audit(row);
      await deps.finish(post_id, d.action === 'skip' ? 'skipped' : 'done', row.reason_code);
      deps.log?.({ event: 'community_ai', action: d.action, reason: row.reason_code, shadow: cfg.shadow, liked: row.liked });
    } catch (error) {
      summary.errors++;
      const code = String((error as Error)?.message ?? 'error').replace(/[^A-Za-z0-9_]/g, '_').slice(0, 50) || 'error';
      deps.log?.({ event: 'community_ai', action: 'error', reason: code });
      await deps.audit({ post_id, action: 'error', reason_code: code, model: null, language, shadow: cfg.shadow, liked: false, comment_id: null, bot_text: null }).catch(() => {});
      await deps.finish(post_id, 'retry', code).catch(() => {});
    }
  }
  if (deps.prune && deps.now().getUTCMinutes() === 7) await deps.prune().catch(() => {});
  return summary;
}

export interface DryRunItem {
  post_id: string;
  language: string | null;
  post_excerpt: string;
  action: Decision['action'];
  reason: string;
  reply: string | null;
  like: boolean;
  moderator_alert: boolean;
  model: string | null;
}

/**
 * Shadow preview for the owner: the most recent visible posts through the full pipeline (model included),
 * ignoring the kill switch, the queue, the delay and the post age. Writes nothing at all.
 */
export async function dryRun(deps: WorkerDeps, limit: number): Promise<{ bot_configured: boolean; items: DryRunItem[] }> {
  const cfg = parseConfig(await deps.loadConfig());
  const bot = cfg.botUserId ?? '00000000-0000-0000-0000-000000000000';
  const ids = await deps.recentPosts(Math.min(Math.max(1, limit), 20));
  const items: DryRunItem[] = [];
  for (const id of ids) {
    const ctx = await deps.context(id, bot, true);
    const d = await decidePost(ctx, { ...cfg, shadow: true }, deps, { now: deps.now(), ignoreAge: true });
    items.push({
      post_id: id,
      language: ctx.found ? postLanguage(ctx) : null,
      post_excerpt: (ctx.post?.content ?? '').replace(/\s+/g, ' ').slice(0, 300),
      action: d.action,
      reason: d.reason,
      reply: d.action === 'skip' || d.action === 'like_only' ? null : d.text ?? null,
      like: d.like,
      moderator_alert: d.alert,
      model: d.model ?? null,
    });
  }
  return { bot_configured: cfg.botUserId !== null, items };
}
