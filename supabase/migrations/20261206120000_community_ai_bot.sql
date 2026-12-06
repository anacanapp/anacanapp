-- Anacan AI community bot (owner approval 2026-12-06). Server side only; the bot never logs in from a client.
--
-- What this adds:
--   1. profiles.is_bot (default false) + a guard so a client can never set it (or badge_type 'ai') on itself.
--      The bot account itself is NOT created here: supabase/ops/community-ai-bot-user.mjs creates the auth user and
--      supabase/ops/community_ai_bot_link.sql links the profile (badge_type 'ai', is_bot, no country) and stores its
--      id in app_settings.community_ai.bot_user_id.
--   2. user_preferences.privacy_ai_no_replies (default false): "Anacan AI postlarıma cavab verməsin" (own-row RLS
--      and grants of user_preferences are unchanged, so the apps write it like the other privacy toggles).
--   3. app_settings.community_ai: kill switch (enabled=false), shadow mode (shadow=true), delays, caps. Not public.
--   4. community_ai_queue (one row per post), community_ai_replies (one bot reply per post, PRIMARY KEY post_id),
--      community_ai_actions (audit: post id, action, reason code, model, time; never the post text). RLS on, no
--      client grants: service_role only. All three are CDC/writer guarded like every other relation.
--   5. AFTER trigger on community_posts: when a post becomes visible (is_active, not removed, ad moderation
--      approved or legacy NULL) it is queued with a random 180-240 second delay (3-4 minutes, from the config). The trigger never
--      blocks a post write: any error is swallowed with a WARNING.
--   6. Worker RPCs for the cron-secret edge function community-ai-worker (SECURITY INVOKER, EXECUTE for
--      service_role only, so every write runs as service_role and RLS/country policies never apply):
--      community_ai_claim_v1, community_ai_finish_v1, community_ai_post_context_v1, community_ai_post_reply_v1,
--      community_ai_like_v1, community_ai_recent_posts_v1, community_ai_prune_v1.
--
-- No pg_cron, no new timer here (the timer is added on the VM, see docs/community-ai/DEPLOY.md).
-- Applied by /home/anacan-runner/run-sql.py (psql as supabase_admin, ON_ERROR_STOP, one transaction).
-- Test: supabase/tests/community_ai_bot.sql (rolls back, prints COMMUNITY_AI_OK).

BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';

DO $$
DECLARE r text;
BEGIN
  IF to_regclass('_anacan_gcp_migration.guarded_relations') IS NULL THEN
    RAISE EXCEPTION 'COMMUNITY_AI_GUARD_CATALOG_MISSING';
  END IF;
  IF to_regclass('public.community_posts') IS NULL OR to_regclass('public.post_comments') IS NULL
     OR to_regclass('public.post_likes') IS NULL OR to_regclass('public.profiles') IS NULL
     OR to_regclass('public.user_preferences') IS NULL OR to_regclass('public.app_settings') IS NULL
     OR to_regclass('public.user_roles') IS NULL THEN
    RAISE EXCEPTION 'COMMUNITY_AI_BASE_MISSING';
  END IF;
  IF (SELECT count(*) FROM information_schema.columns
       WHERE table_schema = 'public' AND table_name = 'community_posts'
         AND column_name IN ('is_active', 'moderation_removed_at', 'ad_moderation_state', 'comments_locked',
                             'blog_post_id', 'language', 'group_id', 'media_urls', 'is_anonymous')) <> 9 THEN
    RAISE EXCEPTION 'COMMUNITY_AI_POST_COLUMNS_MISSING';
  END IF;
  -- profiles and user_preferences are already guarded; a new column is captured by the existing row trigger.
  FOREACH r IN ARRAY ARRAY['profiles', 'user_preferences', 'app_settings'] LOOP
    IF (SELECT count(*) FROM _anacan_gcp_migration.guarded_relations WHERE schema_name = 'public' AND table_name = r) <> 1 THEN
      RAISE EXCEPTION 'COMMUNITY_AI_GUARD_ENROLLMENT_MISSING %', r;
    END IF;
  END LOOP;
END $$;

-- ── 1) Bot flag on profiles ─────────────────────────────────────────────────────────────
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS is_bot boolean NOT NULL DEFAULT false;
COMMENT ON COLUMN public.profiles.is_bot IS 'Server-run account (Anacan AI). Set only by service role / admin. Excluded from counts, stats and notification targeting.';
CREATE INDEX IF NOT EXISTS profiles_is_bot_idx ON public.profiles (user_id) WHERE is_bot;

-- A separate guard (the live prevent_profile_privilege_escalation is left as it is): a signed-in non-admin can
-- never set is_bot, and can never give itself the 'ai' badge on insert (updates of badge_type are already blocked).
CREATE OR REPLACE FUNCTION public.community_ai_protect_bot_flag()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
BEGIN
  IF auth.uid() IS NULL OR public.has_role(auth.uid(), 'admin') THEN
    RETURN NEW;
  END IF;
  IF TG_OP = 'INSERT' THEN
    NEW.is_bot := false;
    IF NEW.badge_type = 'ai' THEN NEW.badge_type := 'user'; END IF;
  ELSE
    IF NEW.is_bot IS DISTINCT FROM OLD.is_bot THEN NEW.is_bot := OLD.is_bot; END IF;
    IF NEW.badge_type = 'ai' AND OLD.badge_type IS DISTINCT FROM 'ai' THEN NEW.badge_type := OLD.badge_type; END IF;
  END IF;
  RETURN NEW;
END
$function$;
DROP TRIGGER IF EXISTS community_ai_protect_bot_flag ON public.profiles;
CREATE TRIGGER community_ai_protect_bot_flag BEFORE INSERT OR UPDATE OF is_bot, badge_type ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.community_ai_protect_bot_flag();

-- ── 2) Opt-out on user_preferences ──────────────────────────────────────────────────────
ALTER TABLE public.user_preferences ADD COLUMN IF NOT EXISTS privacy_ai_no_replies boolean NOT NULL DEFAULT false;
COMMENT ON COLUMN public.user_preferences.privacy_ai_no_replies IS 'true = Anacan AI does not reply to or like this user''s community posts.';

-- ── 3) Config ───────────────────────────────────────────────────────────────────────────
INSERT INTO public.app_settings (key, value, description)
SELECT 'community_ai', jsonb_build_object(
         'enabled', false,                -- kill switch: false = the worker does nothing at all
         'shadow', true,                  -- true = drafts are generated and stored in community_ai_actions, nothing is posted
         'bot_user_id', null,             -- written by supabase/ops/community_ai_bot_link.sql
         'reply_enabled', true,           -- model replies (safety templates follow "enabled" only)
         'like_enabled', true,
         'min_delay_seconds', 180,        -- each post gets a random delay in [min, max] after it becomes visible
         'max_delay_seconds', 240,
         'daily_reply_cap', 150,          -- model replies per Baku day
         'daily_like_cap', 300,
         'per_author_daily_cap', 2,       -- model replies to one author per Baku day
         'batch_size', 10,
         'max_post_age_hours', 24,        -- older queued posts are skipped (e.g. after a long kill-switch pause)
         'members_answered_threshold', 3, -- this many top-level comments by other members: like only
         'reply_in_groups', false,        -- group posts are skipped by default
         'languages', '[]'::jsonb,        -- empty = every app language
         'verify', true,                  -- second, independent model check of each reply
         'model', 'gemini-2.5-flash',
         'fallback_model', 'gemini-2.5-flash-lite'),
       'Anacan AI community bot (kill switch, shadow mode, delays, caps). docs/community-ai/DEPLOY.md'
 WHERE NOT EXISTS (SELECT 1 FROM public.app_settings WHERE key = 'community_ai');

-- Config as an object (the admin panel may store app_settings values as a JSON string).
CREATE OR REPLACE FUNCTION public.community_ai_config_v1()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE v jsonb;
BEGIN
  SELECT value INTO v FROM public.app_settings WHERE key = 'community_ai';
  IF v IS NULL THEN RETURN '{}'::jsonb; END IF;
  IF jsonb_typeof(v) = 'string' THEN
    BEGIN v := (v #>> '{}')::jsonb; EXCEPTION WHEN OTHERS THEN RETURN '{}'::jsonb; END;
  END IF;
  RETURN CASE WHEN jsonb_typeof(v) = 'object' THEN v ELSE '{}'::jsonb END;
END
$function$;

-- ── 4) Tables ───────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.community_ai_queue (
  post_id uuid PRIMARY KEY REFERENCES public.community_posts(id) ON DELETE CASCADE,
  state text NOT NULL DEFAULT 'pending' CHECK (state IN ('pending', 'processing', 'done', 'skipped', 'failed')),
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts BETWEEN 0 AND 20),
  visible_at timestamptz NOT NULL DEFAULT now(),
  not_before timestamptz NOT NULL DEFAULT now(), -- reply/like not before this time (visible_at + 180-240 s)
  lease_until timestamptz,
  reason text CHECK (reason IS NULL OR length(reason) <= 60),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS community_ai_queue_due_idx ON public.community_ai_queue (not_before) WHERE state IN ('pending', 'processing');

CREATE TABLE IF NOT EXISTS public.community_ai_replies (
  post_id uuid PRIMARY KEY REFERENCES public.community_posts(id) ON DELETE CASCADE,
  comment_id uuid,
  kind text NOT NULL CHECK (kind IN ('reply', 'red_flag', 'crisis', 'loss')),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.community_ai_actions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  post_id uuid NOT NULL,
  action text NOT NULL CHECK (action IN ('reply', 'red_flag', 'crisis', 'loss', 'like_only', 'skip', 'error')),
  reason_code text NOT NULL CHECK (length(reason_code) BETWEEN 1 AND 60),
  model text CHECK (model IS NULL OR length(model) <= 60),
  language text CHECK (language IS NULL OR length(language) <= 8),
  shadow boolean NOT NULL DEFAULT false,
  liked boolean NOT NULL DEFAULT false,
  comment_id uuid,
  bot_text text CHECK (bot_text IS NULL OR length(bot_text) <= 600), -- the bot's own reply/draft; never the post text
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS community_ai_actions_created_idx ON public.community_ai_actions (created_at DESC);
CREATE INDEX IF NOT EXISTS community_ai_actions_post_idx ON public.community_ai_actions (post_id);

ALTER TABLE public.community_ai_queue ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_ai_replies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_ai_actions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.community_ai_queue, public.community_ai_replies, public.community_ai_actions FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.community_ai_queue, public.community_ai_replies, public.community_ai_actions TO service_role;

-- ── 5) Enqueue trigger ──────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.community_ai_enqueue_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE
  cfg jsonb;
  v_min double precision;
  v_max double precision;
BEGIN
  IF NOT (NEW.is_active IS TRUE AND NEW.moderation_removed_at IS NULL AND coalesce(NEW.ad_moderation_state, 'approved') = 'approved') THEN
    RETURN NULL;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.is_active IS TRUE AND OLD.moderation_removed_at IS NULL
     AND coalesce(OLD.ad_moderation_state, 'approved') = 'approved' THEN
    RETURN NULL; -- it was already visible
  END IF;
  BEGIN
    cfg := public.community_ai_config_v1();
    IF NEW.user_id::text = coalesce(cfg->>'bot_user_id', '') THEN RETURN NULL; END IF;
    v_min := least(greatest(coalesce((cfg->>'min_delay_seconds')::double precision, 180), 0), 86400);
    v_max := least(greatest(coalesce((cfg->>'max_delay_seconds')::double precision, 240), v_min), 86400);
    INSERT INTO public.community_ai_queue (post_id, visible_at, not_before)
    VALUES (NEW.id, now(), now() + make_interval(secs => v_min + random() * (v_max - v_min)))
    ON CONFLICT (post_id) DO UPDATE
      SET state = 'pending', attempts = 0, visible_at = EXCLUDED.visible_at, not_before = EXCLUDED.not_before,
          lease_until = NULL, reason = NULL, updated_at = now()
      WHERE public.community_ai_queue.state = 'skipped' AND public.community_ai_queue.reason = 'not_visible';
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'community_ai_enqueue_failed %', SQLSTATE; -- never block the post write
  END;
  RETURN NULL;
END
$function$;
DROP TRIGGER IF EXISTS community_ai_enqueue ON public.community_posts;
CREATE TRIGGER community_ai_enqueue
  AFTER INSERT OR UPDATE OF is_active, moderation_removed_at, ad_moderation_state ON public.community_posts
  FOR EACH ROW EXECUTE FUNCTION public.community_ai_enqueue_v1();

-- ── 6) Worker RPCs (service_role) ───────────────────────────────────────────────────────

-- Claims due posts with a lease (FOR UPDATE SKIP LOCKED); an expired lease is claimable again, at most 3 attempts.
CREATE OR REPLACE FUNCTION public.community_ai_claim_v1(p_limit integer DEFAULT 10, p_lease_seconds integer DEFAULT 240)
RETURNS TABLE (post_id uuid, attempts integer, visible_at timestamptz)
LANGUAGE plpgsql
SET search_path = public
AS $function$
BEGIN
  RETURN QUERY
  WITH c AS (
    SELECT q.post_id FROM public.community_ai_queue q
     WHERE q.not_before <= now() AND q.attempts < 3
       AND (q.state = 'pending' OR (q.state = 'processing' AND q.lease_until < now()))
     ORDER BY q.not_before
     LIMIT greatest(1, least(coalesce(p_limit, 10), 50))
     FOR UPDATE SKIP LOCKED
  )
  UPDATE public.community_ai_queue q
     SET state = 'processing', attempts = q.attempts + 1, updated_at = now(),
         lease_until = now() + make_interval(secs => greatest(30, least(coalesce(p_lease_seconds, 240), 900)))
    FROM c WHERE q.post_id = c.post_id
  RETURNING q.post_id, q.attempts, q.visible_at;
END
$function$;

-- Ends a claim: done | skipped | failed, or retry (back to pending in 2 minutes; failed after the third attempt).
CREATE OR REPLACE FUNCTION public.community_ai_finish_v1(p_post uuid, p_outcome text, p_reason text DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql
SET search_path = public
AS $function$
BEGIN
  IF p_outcome NOT IN ('done', 'skipped', 'failed', 'retry') THEN RAISE EXCEPTION 'COMMUNITY_AI_OUTCOME_INVALID'; END IF;
  UPDATE public.community_ai_queue q
     SET state = CASE WHEN p_outcome <> 'retry' THEN p_outcome WHEN q.attempts >= 3 THEN 'failed' ELSE 'pending' END,
         not_before = CASE WHEN p_outcome = 'retry' THEN now() + interval '2 minutes' ELSE q.not_before END,
         lease_until = NULL, reason = left(p_reason, 60), updated_at = now()
   WHERE q.post_id = p_post;
END
$function$;

-- Everything the worker needs about one post, in one call. The author's identity is never sent to the model;
-- the worker only uses these facts for eligibility, caps and the emergency number.
CREATE OR REPLACE FUNCTION public.community_ai_post_context_v1(p_post uuid, p_bot uuid, p_shadow boolean DEFAULT false)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SET search_path = public
AS $function$
DECLARE
  p public.community_posts%ROWTYPE;
  v_day timestamptz := date_trunc('day', now() AT TIME ZONE 'Asia/Baku') AT TIME ZONE 'Asia/Baku';
  v_brand boolean := false;
BEGIN
  SELECT * INTO p FROM public.community_posts WHERE id = p_post;
  IF NOT FOUND THEN RETURN jsonb_build_object('found', false); END IF;
  IF to_regclass('public.ad_brand_members') IS NOT NULL THEN
    EXECUTE 'SELECT EXISTS (SELECT 1 FROM public.ad_brand_members WHERE user_id = $1 AND is_active)' INTO v_brand USING p.user_id;
  END IF;
  RETURN jsonb_build_object(
    'found', true,
    'post', jsonb_build_object(
      'id', p.id, 'user_id', p.user_id, 'content', p.content, 'language', p.language, 'group_id', p.group_id,
      'media_count', coalesce(cardinality(p.media_urls), 0), 'blog_post_id', p.blog_post_id,
      'is_active', coalesce(p.is_active, false), 'comments_locked', coalesce(p.comments_locked, false),
      'removed', p.moderation_removed_at IS NOT NULL, 'ad_state', p.ad_moderation_state,
      'created_at', p.created_at, 'is_anonymous', coalesce(p.is_anonymous, false)),
    'author', coalesce((SELECT jsonb_build_object('is_bot', pr.is_bot, 'badge_type', pr.badge_type, 'country_code', pr.country_code)
                          FROM public.profiles pr WHERE pr.user_id = p.user_id LIMIT 1), '{}'::jsonb),
    'author_staff', EXISTS (SELECT 1 FROM public.user_roles r WHERE r.user_id = p.user_id AND r.role::text IN ('admin', 'moderator')),
    'author_brand', coalesce(v_brand, false),
    'author_opted_out', coalesce((SELECT up.privacy_ai_no_replies FROM public.user_preferences up WHERE up.user_id = p.user_id LIMIT 1), false),
    'human_comments', (SELECT count(*) FROM public.post_comments c
                        WHERE c.post_id = p.id AND c.parent_comment_id IS NULL AND coalesce(c.is_active, true)
                          AND c.user_id <> p.user_id AND c.user_id IS DISTINCT FROM p_bot),
    'already_replied', EXISTS (SELECT 1 FROM public.community_ai_replies r WHERE r.post_id = p.id)
                       OR EXISTS (SELECT 1 FROM public.post_comments c WHERE c.post_id = p.id AND c.user_id = p_bot),
    'already_liked', EXISTS (SELECT 1 FROM public.post_likes l WHERE l.post_id = p.id AND l.user_id = p_bot),
    'counts', jsonb_build_object(
      'replies_today', (SELECT count(*) FROM public.community_ai_actions a
                         WHERE a.created_at >= v_day AND a.shadow = coalesce(p_shadow, false) AND a.action = 'reply'),
      'likes_today', (SELECT count(*) FROM public.community_ai_actions a
                       WHERE a.created_at >= v_day AND a.shadow = coalesce(p_shadow, false) AND a.liked),
      'author_replies_today', (SELECT count(*) FROM public.community_ai_actions a JOIN public.community_posts cp ON cp.id = a.post_id
                                WHERE a.created_at >= v_day AND a.shadow = coalesce(p_shadow, false) AND a.action = 'reply'
                                  AND cp.user_id = p.user_id)));
END
$function$;

-- Posts the one bot reply of a post (top level, as the bot), atomically with its claim. NULL = not posted
-- (already replied, post hidden/removed/locked, or the post is the bot's own).
CREATE OR REPLACE FUNCTION public.community_ai_post_reply_v1(p_post uuid, p_bot uuid, p_content text, p_kind text)
RETURNS uuid
LANGUAGE plpgsql
SET search_path = public
AS $function$
DECLARE
  v_post public.community_posts%ROWTYPE;
  v_id uuid;
  v_text text := btrim(coalesce(p_content, ''));
BEGIN
  IF p_kind NOT IN ('reply', 'red_flag', 'crisis', 'loss') THEN RAISE EXCEPTION 'COMMUNITY_AI_KIND_INVALID'; END IF;
  IF length(v_text) NOT BETWEEN 1 AND 400 THEN RAISE EXCEPTION 'COMMUNITY_AI_CONTENT_INVALID'; END IF;
  IF p_bot IS NULL OR NOT EXISTS (SELECT 1 FROM public.profiles WHERE user_id = p_bot AND is_bot) THEN
    RAISE EXCEPTION 'COMMUNITY_AI_BOT_INVALID';
  END IF;
  SELECT * INTO v_post FROM public.community_posts WHERE id = p_post FOR SHARE;
  IF NOT FOUND OR v_post.is_active IS NOT TRUE OR coalesce(v_post.comments_locked, false)
     OR v_post.moderation_removed_at IS NOT NULL OR coalesce(v_post.ad_moderation_state, 'approved') <> 'approved'
     OR v_post.user_id = p_bot THEN
    RETURN NULL;
  END IF;
  INSERT INTO public.community_ai_replies (post_id, kind) VALUES (p_post, p_kind) ON CONFLICT (post_id) DO NOTHING;
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF EXISTS (SELECT 1 FROM public.post_comments WHERE post_id = p_post AND user_id = p_bot) THEN
    RETURN NULL; -- leaves the claim: a bot comment already exists
  END IF;
  INSERT INTO public.post_comments (post_id, user_id, parent_comment_id, content, is_anonymous)
  VALUES (p_post, p_bot, NULL, v_text, false)
  RETURNING id INTO v_id;
  UPDATE public.community_ai_replies SET comment_id = v_id WHERE post_id = p_post;
  RETURN v_id;
END
$function$;

-- The bot's like. Same visibility checks; true only when a new like row was written (no push is ever sent for it).
CREATE OR REPLACE FUNCTION public.community_ai_like_v1(p_post uuid, p_bot uuid)
RETURNS boolean
LANGUAGE plpgsql
SET search_path = public
AS $function$
DECLARE v_post public.community_posts%ROWTYPE;
BEGIN
  IF p_bot IS NULL OR NOT EXISTS (SELECT 1 FROM public.profiles WHERE user_id = p_bot AND is_bot) THEN
    RAISE EXCEPTION 'COMMUNITY_AI_BOT_INVALID';
  END IF;
  SELECT * INTO v_post FROM public.community_posts WHERE id = p_post;
  IF NOT FOUND OR v_post.is_active IS NOT TRUE OR v_post.moderation_removed_at IS NOT NULL
     OR coalesce(v_post.ad_moderation_state, 'approved') <> 'approved' OR v_post.user_id = p_bot THEN
    RETURN false;
  END IF;
  INSERT INTO public.post_likes (post_id, user_id) VALUES (p_post, p_bot) ON CONFLICT DO NOTHING;
  RETURN FOUND;
END
$function$;

-- Dry run: the most recent visible posts (ids only).
CREATE OR REPLACE FUNCTION public.community_ai_recent_posts_v1(p_limit integer DEFAULT 10)
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SET search_path = public
AS $function$
  SELECT id FROM public.community_posts
   WHERE is_active IS TRUE AND moderation_removed_at IS NULL AND coalesce(ad_moderation_state, 'approved') = 'approved'
   ORDER BY created_at DESC
   LIMIT greatest(1, least(coalesce(p_limit, 10), 50));
$function$;

-- Housekeeping: finished queue rows after 30 days, audit rows after 180 days.
CREATE OR REPLACE FUNCTION public.community_ai_prune_v1()
RETURNS jsonb
LANGUAGE plpgsql
SET search_path = public
AS $function$
DECLARE q integer; a integer;
BEGIN
  DELETE FROM public.community_ai_queue WHERE state IN ('done', 'skipped', 'failed') AND updated_at < now() - interval '30 days';
  GET DIAGNOSTICS q = ROW_COUNT;
  DELETE FROM public.community_ai_actions WHERE created_at < now() - interval '180 days';
  GET DIAGNOSTICS a = ROW_COUNT;
  RETURN jsonb_build_object('queue', q, 'actions', a);
END
$function$;

REVOKE ALL ON FUNCTION public.community_ai_protect_bot_flag() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.community_ai_enqueue_v1() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.community_ai_config_v1() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.community_ai_claim_v1(integer, integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.community_ai_finish_v1(uuid, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.community_ai_post_context_v1(uuid, uuid, boolean) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.community_ai_post_reply_v1(uuid, uuid, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.community_ai_like_v1(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.community_ai_recent_posts_v1(integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.community_ai_prune_v1() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.community_ai_config_v1() TO service_role;
GRANT EXECUTE ON FUNCTION public.community_ai_claim_v1(integer, integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.community_ai_finish_v1(uuid, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.community_ai_post_context_v1(uuid, uuid, boolean) TO service_role;
GRANT EXECUTE ON FUNCTION public.community_ai_post_reply_v1(uuid, uuid, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.community_ai_like_v1(uuid, uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.community_ai_recent_posts_v1(integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.community_ai_prune_v1() TO service_role;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'pgadmin') THEN
    ALTER TABLE public.community_ai_queue OWNER TO pgadmin;
    ALTER TABLE public.community_ai_replies OWNER TO pgadmin;
    ALTER TABLE public.community_ai_actions OWNER TO pgadmin;
    ALTER FUNCTION public.community_ai_protect_bot_flag() OWNER TO pgadmin;
    ALTER FUNCTION public.community_ai_enqueue_v1() OWNER TO pgadmin;
    ALTER FUNCTION public.community_ai_config_v1() OWNER TO pgadmin;
    ALTER FUNCTION public.community_ai_claim_v1(integer, integer) OWNER TO pgadmin;
    ALTER FUNCTION public.community_ai_finish_v1(uuid, text, text) OWNER TO pgadmin;
    ALTER FUNCTION public.community_ai_post_context_v1(uuid, uuid, boolean) OWNER TO pgadmin;
    ALTER FUNCTION public.community_ai_post_reply_v1(uuid, uuid, text, text) OWNER TO pgadmin;
    ALTER FUNCTION public.community_ai_like_v1(uuid, uuid) OWNER TO pgadmin;
    ALTER FUNCTION public.community_ai_recent_posts_v1(integer) OWNER TO pgadmin;
    ALTER FUNCTION public.community_ai_prune_v1() OWNER TO pgadmin;
  END IF;
END $$;

-- ── CDC and writer-guard enrollment of the three new relations ─────────────────────────
INSERT INTO _anacan_gcp_migration.guarded_relations (schema_name, table_name, primary_key)
VALUES ('public', 'community_ai_queue', ARRAY['post_id']),
       ('public', 'community_ai_replies', ARRAY['post_id']),
       ('public', 'community_ai_actions', ARRAY['id'])
ON CONFLICT DO NOTHING;

DO $$
DECLARE r text;
BEGIN
  FOREACH r IN ARRAY ARRAY['community_ai_queue', 'community_ai_replies', 'community_ai_actions'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS anacan_gcp_writer_guard ON public.%I', r);
    EXECUTE format('DROP TRIGGER IF EXISTS anacan_gcp_change ON public.%I', r);
    EXECUTE format('DROP TRIGGER IF EXISTS anacan_gcp_truncate ON public.%I', r);
    EXECUTE format('CREATE TRIGGER anacan_gcp_writer_guard BEFORE INSERT OR DELETE OR UPDATE OR TRUNCATE ON public.%I FOR EACH STATEMENT EXECUTE FUNCTION _anacan_gcp_migration.guard_write()', r);
    EXECUTE format('CREATE TRIGGER anacan_gcp_change AFTER INSERT OR DELETE OR UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION _anacan_gcp_migration.capture_change()', r);
    EXECUTE format('CREATE TRIGGER anacan_gcp_truncate AFTER TRUNCATE ON public.%I FOR EACH STATEMENT EXECUTE FUNCTION _anacan_gcp_migration.capture_change()', r);
    IF (SELECT count(*) FROM _anacan_gcp_migration.guarded_relations WHERE schema_name = 'public' AND table_name = r) <> 1
       OR (SELECT count(*) FROM pg_trigger tg JOIN pg_class c ON c.oid = tg.tgrelid JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE n.nspname = 'public' AND c.relname = r
              AND tg.tgname IN ('anacan_gcp_writer_guard', 'anacan_gcp_change', 'anacan_gcp_truncate')) <> 3 THEN
      RAISE EXCEPTION 'COMMUNITY_AI_GUARD_ENROLLMENT_INCOMPLETE %', r;
    END IF;
  END LOOP;
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
