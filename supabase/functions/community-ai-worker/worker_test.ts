// deno-lint-ignore-file require-await no-import-prefix
import { assert, assertEquals } from 'jsr:@std/assert@1';
import type { PostContext } from './policy.ts';
import { type AuditRow, dryRun, type GenerateRequest, runWorker, type WorkerDeps } from './worker.ts';

const BOT = '11111111-1111-4111-8111-111111111111';
const AUTHOR = '22222222-2222-4222-8222-222222222222';

function post(id: string, content: string, over: Record<string, unknown> = {}): PostContext {
  return {
    found: true,
    post: { id, user_id: AUTHOR, content, language: 'az', group_id: null, media_count: 0, blog_post_id: null, is_active: true,
      comments_locked: false, removed: false, ad_state: 'approved', created_at: '2026-12-06T11:56:00Z', is_anonymous: false, ...over },
    author: { is_bot: false, badge_type: 'user', country_code: 'AZ' },
    author_staff: false, author_brand: false, author_opted_out: false, human_comments: 0, already_replied: false, already_liked: false,
    counts: { replies_today: 0, likes_today: 0, author_replies_today: 0 },
  };
}

function fake(config: Record<string, unknown>, posts: Record<string, PostContext>, model: (req: GenerateRequest) => unknown) {
  const calls = { replies: [] as string[], likes: [] as string[], notify: [] as string[], alerts: [] as string[], audit: [] as AuditRow[],
    finish: [] as string[], prompts: [] as string[] };
  const deps: WorkerDeps = {
    loadConfig: async () => config,
    claim: async () => Object.keys(posts).map((post_id) => ({ post_id })),
    context: async (id) => posts[id],
    generate: async (req) => { calls.prompts.push(req.user); const data = model(req); return data === null ? null : { data, model: 'gemini-2.5-flash' }; },
    postReply: async (id, bot, text, kind) => { calls.replies.push(`${id}:${kind}:${text}`); assertEquals(bot, BOT); return `c-${id}`; },
    like: async (id) => { calls.likes.push(id); return true; },
    notify: async (author, id) => { calls.notify.push(`${author}:${id}`); return 'sent'; },
    alert: async (id, _bot, reason) => { calls.alerts.push(`${id}:${reason}`); },
    audit: async (row) => { calls.audit.push(row); },
    finish: async (id, outcome, reason) => { calls.finish.push(`${id}:${outcome}:${reason}`); },
    recentPosts: async () => Object.keys(posts),
    now: () => new Date('2026-12-06T12:00:00Z'),
  };
  return { deps, calls };
}

const goodModel = (req: GenerateRequest) => req.schema.properties && 'ok' in (req.schema.properties as object)
  ? { ok: true }
  : { action: 'reply', reply: 'Bu dövrdə bir çox ana bunu yaşayır, burada təcrübəsini bölüşən analar olacaq.', reason_code: 'experience_request' };

Deno.test('kill switch off: nothing is claimed or written', async () => {
  const { deps, calls } = fake({ enabled: false, bot_user_id: BOT }, { p1: post('p1', 'Körpəm yatmır') }, goodModel);
  const s = await runWorker(deps);
  assertEquals(s.status, 'off');
  assertEquals([calls.replies.length, calls.likes.length, calls.audit.length, calls.finish.length], [0, 0, 0, 0]);
});

Deno.test('missing bot id: nothing runs', async () => {
  const { deps } = fake({ enabled: true, shadow: false }, { p1: post('p1', 'x') }, goodModel);
  assertEquals((await runWorker(deps)).status, 'no_bot');
});

Deno.test('live: reply + like + author notified; red flag: template, alert, no like; greeting: like only, no push', async () => {
  const { deps, calls } = fake({ enabled: true, shadow: false, bot_user_id: BOT }, {
    p1: post('p1', 'Körpəm gecələr yatmır, siz nə edirsiniz?'),
    p2: post('p2', 'Bu gün qanaxma oldu'),
    p3: post('p3', 'Salam hamıya'),
    p4: post('p4', 'Uşaq paltarı satıram', {}),
  }, (req) => req.user.includes('paltarı') ? { action: 'skip', reply: '', reason_code: 'promotion' } : goodModel(req));
  const s = await runWorker(deps);
  assertEquals([s.replies, s.templates, s.likes, s.skipped], [1, 1, 2, 1]);
  assertEquals(calls.replies.length, 2);
  assert(calls.replies[0].startsWith('p1:reply:'));
  assert(calls.replies[1].startsWith('p2:red_flag:Hər ehtimala qarşı'));
  assertEquals(calls.likes, ['p1', 'p3']); // never the red-flag post, never the promotion
  assertEquals(calls.notify, [`${AUTHOR}:p1`, `${AUTHOR}:p2`]); // comments notify; the greeting like does not
  assertEquals(calls.alerts, ['p2:ai_red_flag']);
  assertEquals(calls.finish, ['p1:done:model_experience_request', 'p2:done:red_flag', 'p3:done:greeting', 'p4:skipped:model_promotion']);
  // the model never sees ids or names, only the post text
  assert(calls.prompts.every((p) => !p.includes(AUTHOR) && !p.includes(BOT)));
  // audit rows never hold the post text
  assert(calls.audit.every((r) => !(r.bot_text ?? '').includes('gecələr yatmır')));
});

Deno.test('shadow: drafts are audited, nothing is posted, liked, pushed or reported', async () => {
  const { deps, calls } = fake({ enabled: true, bot_user_id: BOT }, {
    p1: post('p1', 'Körpəm gecələr yatmır, siz nə edirsiniz?'),
    p2: post('p2', 'Artıq yaşamaq istəmirəm'),
  }, goodModel);
  const s = await runWorker(deps);
  assertEquals([s.shadow, s.drafts], [true, 2]);
  assertEquals([calls.replies.length, calls.likes.length, calls.notify.length, calls.alerts.length], [0, 0, 0, 0]);
  assertEquals(calls.audit.map((r) => [r.action, r.shadow]), [['reply', true], ['crisis', true]]);
  assert(calls.audit[1].bot_text!.startsWith('Bu sizin günahınız deyil'));
});

Deno.test('a filtered or unverified model reply is skipped without a like', async () => {
  const bad = fake({ enabled: true, shadow: false, bot_user_id: BOT }, { p1: post('p1', 'Hansı vitamin içim?') },
    () => ({ action: 'reply', reply: 'Hər şey qaydasındadır, 400 mq fol turşusu için.', reason_code: 'medical_question' }));
  await runWorker(bad.deps);
  assertEquals([bad.calls.replies.length, bad.calls.likes.length], [0, 0]);
  assertEquals(bad.calls.audit[0].reason_code, 'filtered_digits');

  const rejected = fake({ enabled: true, shadow: false, bot_user_id: BOT }, { p1: post('p1', 'Körpəm yatmır') },
    (req) => 'ok' in (req.schema.properties as object) ? { ok: false } : goodModel(req));
  await runWorker(rejected.deps);
  assertEquals(rejected.calls.audit[0].reason_code, 'verify_rejected');
  assertEquals(rejected.calls.replies.length, 0);

  const down = fake({ enabled: true, shadow: false, bot_user_id: BOT }, { p1: post('p1', 'Körpəm yatmır') }, () => null);
  await runWorker(down.deps);
  assertEquals(down.calls.audit[0].reason_code, 'model_error');
});

Deno.test('errors retry the post and are audited without text', async () => {
  const { deps, calls } = fake({ enabled: true, shadow: false, bot_user_id: BOT }, { p1: post('p1', 'Körpəm yatmır') }, goodModel);
  deps.context = async () => { throw new Error('rpc_community_ai_post_context_v1'); };
  const s = await runWorker(deps);
  assertEquals(s.errors, 1);
  assertEquals(calls.finish, ['p1:retry:rpc_community_ai_post_context_v1']);
  assertEquals(calls.audit[0].action, 'error');
});

Deno.test('dry run ignores the kill switch and post age, writes nothing', async () => {
  const { deps, calls } = fake({ enabled: false }, {
    p1: post('p1', 'Körpəm gecələr yatmır', { created_at: '2026-11-01T00:00:00Z' }),
    p2: post('p2', 'Bebeğim az hareket ediyor', { language: 'tr' }),
  }, goodModel);
  const r = await dryRun(deps, 10);
  assertEquals(r.bot_configured, false);
  assertEquals(r.items.map((i) => i.action), ['reply', 'red_flag']);
  assert(r.items[1].reply!.includes('(103)')); // author country AZ
  assertEquals([calls.replies.length, calls.likes.length, calls.audit.length, calls.finish.length, calls.alerts.length], [0, 0, 0, 0, 0]);
});
