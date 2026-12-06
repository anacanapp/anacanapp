# Anacan AI community bot: deploy runbook (lead only)

Steps 1 to 4 and shadow mode were run on 2026-12-06 (see the deploy log below).
Every step is idempotent. The bot starts **off** (kill switch `enabled=false`) and in **shadow** mode
(`shadow=true`). In shadow mode it posts, likes, notifies and reports nothing; it only writes audit rows.

## What it does (short)

1. A trigger on `community_posts` puts a post in `community_ai_queue` when it becomes visible
   (`is_active`, not removed, ad state `approved`). `not_before` is now() plus a random 180 to 240 s
   (`min_delay_seconds` / `max_delay_seconds` in `app_settings.community_ai`).
2. A systemd timer calls the `community-ai-worker` edge function **every 1 minute**, so replies land 3 to 4 minutes
   after the post becomes visible. Likes use the same delay.
3. For each due post the worker applies these steps:
   - hard skips: hidden, comments locked, promotion/ad, image-only, group post, the author is staff/brand/bot, the author opted out, or a reply already exists;
   - fixed templates, without the model: crisis line, then red flag (emergency number by author country from the app's map in `src/lib/emergency.ts`: 103 AZ, 112 TR/EU and unknown), then loss/condolence. No like. Crisis and red flag open a `post_reports` row (`ai_crisis` / `ai_red_flag`) in Admin, Moderasiya;
   - greetings and blog shares get a like only;
   - everything else goes to Gemini (`gemini-2.5-flash`, then the fallback model, temperature 0.2, JSON schema). Only the post text and its language are sent. The output filter and a second verify call follow, and any violation means skip.
4. Bot comments notify the author through the app's normal comment push (`handleInteractionPush`, in-process).
   Bot likes send no notification.
5. Daily caps, the per-author cap, `reply_enabled`, `like_enabled`, `shadow` and `enabled` are read on each run.

## 1. Migration

```
/home/anacan-runner/run-sql.py supabase/migrations/20261206120000_community_ai_bot.sql
/home/anacan-runner/run-sql.py supabase/tests/community_ai_bot.sql      # rolled back; must print WARNING COMMUNITY_AI_OK
```

- Companion file: `supabase/migrations/20261206120000_community_ai_bot.cdc.json`.
- New relations: `community_ai_queue`, `community_ai_replies`, `community_ai_actions`. All have RLS on, service_role
  only, are enrolled in `_anacan_gcp_migration.guarded_relations` with the 3 standard triggers, and are owned by pgadmin.
- New columns: `profiles.is_bot` (default false; a signed-in non-admin cannot set it or take badge `ai`) and
  `user_preferences.privacy_ai_no_replies` (default false).
- New setting row: `app_settings.community_ai` (enabled false, shadow true, bot_user_id null).
- The test inserts fixture posts. If the production ad-moderation triggers refuse direct approval of a fixture post,
  T3 fails for that reason only. In that case, use the dry run (step 6) as the functional check.

## 2. Bot account (ops script, run once)

```
SUPABASE_URL=https://api.anacan.az SUPABASE_SERVICE_ROLE_KEY=<from the env file, not the shell history> \
  node supabase/ops/community-ai-bot-user.mjs
# prints {"created":true|false,"user_id":"..."}; the random password is never printed or stored

/home/anacan-runner/run-sql.py supabase/ops/community_ai_bot_link.sql
# must print NOTICE COMMUNITY_AI_BOT_LINKED <uuid>
```

The link SQL does all of the following, and is safe to re-run:
- confirms the email;
- sets the profile: name `Anacan AI`, `badge_type='ai'` (shown as "Süni Zəka - AI Bələdçi"), `is_bot=true`, no country, not premium, not verified;
- turns off all push and notification preferences for the bot, blocks messages to it, and deletes any device tokens it has;
- creates the unique index `post_comments_one_ai_reply` (one top-level bot comment per post);
- writes `bot_user_id` into `app_settings.community_ai`.

## 3. Functions image

Copy into `/home/deno/functions/community-ai-worker/`:

```
supabase/functions/community-ai-worker/index.ts
supabase/functions/community-ai-worker/worker.ts
supabase/functions/community-ai-worker/policy.ts
supabase/functions/community-ai-worker/keywords.ts
supabase/functions/community-ai-worker/templates.ts
supabase/functions/community-ai-worker/deno.json
```

It imports these existing shared files (already in the image; recopy if the image predates them):
`_shared/vertex-ai.ts`, `_shared/interaction-push.ts`, `_shared/fcm.ts`, `_shared/languages.ts`,
`_shared/localized-copy.ts`, `_shared/expanded-copy.ts`. The `*_test.ts` files are not needed in the image.

Route entry in `/home/deno/functions/main/catalog.mjs` (shape of `web-premium-renew`, with the Google env of
`baby-chat-reply`). The route sends push, so it needs `FIREBASE_SERVICE_ACCOUNT_JSON`:

```js
'community-ai-worker': route('cron-secret', [
  'SUPABASE_URL', 'SUPABASE_SERVICE_ROLE_KEY', 'CRON_SECRET',
  'GCP_SERVICE_ACCOUNT_JSON', 'GCP_PROJECT_ID', 'GCP_LOCATION', 'GEMINI_API_KEY',
  'FIREBASE_SERVICE_ACCOUNT_JSON',
], { provider: 'google', methods: ['POST'] }),
```

Then add `community-ai-worker` to `ENABLED_FUNCTIONS` and recreate the functions container with the usual
automatic rollback. The function itself accepts only `POST` with `x-cron-secret` (constant-time compare). No env
file changes are needed, since all the names above already exist.

## 4. Scheduler (every 1 minute)

Copy `anacan-web-premium-nudge.service` / `.timer` on `anacan-gcp-candidate` to `anacan-community-ai`, change the
URL, body and interval:

```
# /etc/systemd/system/anacan-community-ai.service  (same User=, EnvironmentFile= and curl flags as the nudge unit)
ExecStart=/usr/bin/curl -fsS -m 60 -X POST https://api.anacan.az/functions/v1/community-ai-worker \
  -H "x-cron-secret: ${CRON_SECRET}" -H "Content-Type: application/json" -d '{}'

# /etc/systemd/system/anacan-community-ai.timer
[Timer]
OnCalendar=*-*-* *:*:00
AccuracySec=5s
Persistent=false
```

```
systemctl daemon-reload && systemctl enable --now anacan-community-ai.timer
journalctl -u anacan-community-ai.service -n 20     # {"status":"off"} until the kill switch is turned on
```

A run uses a 50 s budget and leases claimed posts for 240 s, so two overlapping runs never take the same post.
Queue rows are pruned after 30 days and audit rows after 180 days (run at minute 7 of each hour).

## 5. Switches (SQL)

```sql
-- shadow: runs, writes audit rows only (posts nothing, likes nothing, no push, no reports)
UPDATE public.app_settings SET value = public.community_ai_config_v1() || '{"enabled": true, "shadow": true}'::jsonb
WHERE key = 'community_ai';

-- live
UPDATE public.app_settings SET value = public.community_ai_config_v1() || '{"enabled": true, "shadow": false}'::jsonb
WHERE key = 'community_ai';

-- kill switch (stops on the next minute; the queue keeps filling and old rows age out after max_post_age_hours)
UPDATE public.app_settings SET value = public.community_ai_config_v1() || '{"enabled": false}'::jsonb
WHERE key = 'community_ai';

-- other knobs (same pattern): reply_enabled, like_enabled, min_delay_seconds (180), max_delay_seconds (240),
-- daily_reply_cap (150), daily_like_cap (300), per_author_daily_cap (2), batch_size (10), max_post_age_hours (24),
-- members_answered_threshold (3), reply_in_groups (false), languages ([] = all), verify (true), model, fallback_model

-- review shadow drafts (no post text is stored; join community_posts to read it)
SELECT a.created_at, a.action, a.reason_code, a.language, a.bot_text, p.content
FROM public.community_ai_actions a JOIN public.community_posts p ON p.id = a.post_id
WHERE a.shadow ORDER BY a.created_at DESC LIMIT 50;
```

## 6. Dry run on the 10 most recent posts

Writes nothing and ignores the kill switch and post age. Use it before shadow, then again before live:

```
curl -sS -X POST https://api.anacan.az/functions/v1/community-ai-worker \
  -H "x-cron-secret: $CRON_SECRET" -H "Content-Type: application/json" \
  -d '{"mode":"dry-run","limit":10}' | jq .

curl -sS -X POST https://api.anacan.az/functions/v1/community-ai-worker \
  -H "x-cron-secret: $CRON_SECRET" -H "Content-Type: application/json" -d '{"mode":"status"}' | jq .
```

Each dry-run item shows `post_id`, a 300 character excerpt, the action, the reason code and the would-be reply.
The response stays on the VM, so do not paste it into chats.

## 7. Suggested rollout

1. Steps 1 to 4 with the switches left at the defaults (off, shadow).
2. Dry run (step 6). Check the red-flag, crisis and loss cases and the reply tone.
3. Shadow on for at least 2 days. A native speaker (az, tr, ru at least) reviews `community_ai_actions`.
4. Live, at first with lower caps (for example `daily_reply_cap` 30).

## Deploy log (2026-12-06)

Done on production, in this order:
- Migration `20261206120000_community_ai_bot.sql` applied. The rolled-back test printed `COMMUNITY_AI_OK` after two
  production-only fixture changes on the VM copy: `SET LOCAL ROLE postgres` around the profile writes
  (`guard_partner_profile_fields` lets only service roles write profiles without a JWT) and `ad_moderation_revision = 1`
  on the fixture post (`community_ad_post_enqueue_v1` needs a revision).
- The VM has no Node, so the bot user was created with an equivalent Python call to the GoTrue admin API (same body,
  random password never printed). `community_ai_bot_link.sql` now switches to `postgres` around the profile and
  preference writes for the same guard.
- Fix migration `20261206130000_community_ai_brand_check.sql`: `service_role` cannot read `ad_brand_members` on
  production, so the brand check moved into a narrow SECURITY DEFINER helper (`community_ai_is_brand_member_v1`).
- Functions image with the route below, `community-ai-worker` added to `ENABLED_FUNCTIONS` (/root/functions-communityai.py,
  then /root/functions-communityai2.py for the keyword update).
- Timer `anacan-community-ai.timer` (every minute) runs `/srv/anacan/runtime/jobs/community-ai.py`, which reads
  `CRON_SECRET` from functions.env and posts `{}` (same migration-phase gate as web-premium-nudge.py).
- Red-flag lists gained falls and blows to the belly or the baby's head (az, tr, ru, en, kk, uz).
- Prompt rule: no folk beliefs or myths (sex from belly shape, cravings and the like), deployed with /root/functions-communityai3.py.
- Switches: live on the owner's approval (`enabled=true`, `shadow=false`, `daily_reply_cap=30`). Reply and like RPCs checked as service_role in a rolled-back transaction first.

## 8. Open items for the team

- **Sign-off [NEEDED]:** medical and native sign-off on the fixed templates in `templates.ts` (crisis, red flag,
  loss) and on the red-flag keyword lists in `keywords.ts`. The kk and uz lists are marked `[VERIFY]`. The crisis line
  is a fixed text; confirm a local crisis phone number per country before naming one (none is named today).
- **is_bot exclusions outside this repo:** the Customer.io sync, broadcast and notification jobs, and the analytics
  exports should add `AND NOT is_bot` (or skip the bot id). The bot has no device tokens and all its notification
  preferences are off, so no push can reach it today. In-repo admin stats RPCs (for example in
  `20261106230000_admin_console_v2.sql`) still count it as 1 user. That needs a follow-up migration if exact counts matter.
- **Privacy policy:** `docs/community-ai/PRIVACY_POLICY_DRAFT.md` (draft, not published).
- **App release:** the AI badge and the opt-out toggle ship with the next Flutter build and web deploy. Until then
  older builds show the bot without a badge. The opt-out is enforced on the server either way.
