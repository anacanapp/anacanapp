-- Links the Anacan AI bot user (created by supabase/ops/community-ai-bot-user.mjs) to its profile and to
-- app_settings.community_ai.bot_user_id. Idempotent; run with /home/anacan-runner/run-sql.py after migration
-- 20261206120000_community_ai_bot.sql. Changes nothing in the kill switch or shadow flag.
--
--   * profile: name "Anacan AI", badge_type 'ai' (label "Süni Zəka - AI Bələdçi" in the apps), is_bot true,
--     country_code NULL (no country; the worker writes with the service role, so country policies never apply),
--     not premium, not verified. The profile row is created if the sign-up trigger did not create one.
--   * user_preferences: push and every notification channel off, device tokens removed (the bot never receives
--     notifications); privacy_allow_messages off (nobody can DM the bot). Community visibility is left on.
--   * a partial unique index: at most one top-level bot comment per post (backs community_ai_replies' primary key).
--   * app_settings.community_ai.bot_user_id = the bot's id (other keys kept).
-- Prints COMMUNITY_AI_BOT_LINKED <uuid>.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';

DO $$
DECLARE
  v_bot uuid;
  v_cfg jsonb;
BEGIN
  IF to_regclass('public.community_ai_replies') IS NULL THEN
    RAISE EXCEPTION 'COMMUNITY_AI_MIGRATION_MISSING (apply 20261206120000_community_ai_bot.sql first)';
  END IF;
  SELECT id INTO v_bot FROM auth.users WHERE lower(email) = 'ai@anacan.az';
  IF v_bot IS NULL THEN
    RAISE EXCEPTION 'COMMUNITY_AI_BOT_USER_MISSING (run supabase/ops/community-ai-bot-user.mjs first)';
  END IF;
  -- Confirmed e-mail (no confirmation mail is ever needed).
  UPDATE auth.users SET email_confirmed_at = now() WHERE id = v_bot AND email_confirmed_at IS NULL;

  -- guard_partner_profile_fields only lets service roles write profiles without a JWT (supabase_admin is not one).
  SET LOCAL ROLE postgres;
  IF EXISTS (SELECT 1 FROM public.profiles WHERE user_id = v_bot) THEN
    UPDATE public.profiles
       SET name = 'Anacan AI', badge_type = 'ai', is_bot = true, country_code = NULL,
           is_premium = false, is_verified = false, verified_until = NULL, updated_at = now()
     WHERE user_id = v_bot;
  ELSE
    INSERT INTO public.profiles (user_id, name, badge_type, is_bot, country_code, is_premium, email)
    VALUES (v_bot, 'Anacan AI', 'ai', true, NULL, false, 'ai@anacan.az');
  END IF;

  IF EXISTS (SELECT 1 FROM public.user_preferences WHERE user_id = v_bot) THEN
    UPDATE public.user_preferences
       SET push_enabled = false, notifications_enabled = false, daily_push_enabled = false,
           push_messages = false, push_likes = false, push_comments = false, push_community = false,
           privacy_allow_messages = false, updated_at = now()
     WHERE user_id = v_bot;
  ELSE
    INSERT INTO public.user_preferences (user_id, push_enabled, notifications_enabled, daily_push_enabled,
                                         push_messages, push_likes, push_comments, push_community, privacy_allow_messages)
    VALUES (v_bot, false, false, false, false, false, false, false, false);
  END IF;
  DELETE FROM public.device_tokens WHERE user_id = v_bot;
  RESET ROLE;

  EXECUTE format('CREATE UNIQUE INDEX IF NOT EXISTS post_comments_one_ai_reply ON public.post_comments (post_id) WHERE user_id = %L::uuid AND parent_comment_id IS NULL', v_bot);

  v_cfg := public.community_ai_config_v1();
  UPDATE public.app_settings
     SET value = v_cfg || jsonb_build_object('bot_user_id', v_bot::text), updated_at = now()
   WHERE key = 'community_ai';
  IF NOT FOUND THEN RAISE EXCEPTION 'COMMUNITY_AI_SETTINGS_MISSING'; END IF;

  IF (public.community_ai_config_v1()->>'bot_user_id') IS DISTINCT FROM v_bot::text
     OR NOT EXISTS (SELECT 1 FROM public.profiles WHERE user_id = v_bot AND is_bot AND badge_type = 'ai' AND country_code IS NULL) THEN
    RAISE EXCEPTION 'COMMUNITY_AI_BOT_LINK_INCOMPLETE';
  END IF;
  RAISE NOTICE 'COMMUNITY_AI_BOT_LINKED %', v_bot;
END $$;

COMMIT;
