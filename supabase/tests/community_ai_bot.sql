-- Anacan AI community bot (migration 20261206120000_community_ai_bot.sql): queue trigger with the 180-240 s delay,
-- claim/lease/finish, one reply per post, like, context facts, opt-out column, the is_bot guard and grants.
-- Runs in one transaction and rolls back. Prints COMMUNITY_AI_OK on success. Safe on production (fixtures only).
BEGIN;
SET LOCAL client_min_messages = warning;

DO $$
DECLARE
  bot uuid := gen_random_uuid();
  u1 uuid := gen_random_uuid();
  u2 uuid := gen_random_uuid();
  p1 uuid; p2 uuid; p3 uuid;
  q record; c uuid; c2 uuid; n int; ctx jsonb; liked boolean; cfg jsonb;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (bot, 'ai-test-' || bot || '@anacan-test.dev'), (u1, 'cai-u1-' || u1 || '@anacan-test.dev'), (u2, 'cai-u2-' || u2 || '@anacan-test.dev');
  INSERT INTO public.profiles (user_id, name) VALUES (bot, 'Anacan AI test'), (u1, 'U1'), (u2, 'U2') ON CONFLICT DO NOTHING;
  UPDATE public.profiles SET is_bot = true, badge_type = 'ai', country_code = NULL WHERE user_id = bot;
  UPDATE public.profiles SET country_code = 'TR' WHERE user_id = u1;
  cfg := public.community_ai_config_v1();
  UPDATE public.app_settings SET value = cfg || jsonb_build_object('bot_user_id', bot::text, 'min_delay_seconds', 180, 'max_delay_seconds', 240) WHERE key = 'community_ai';

  -- defaults
  IF (cfg->>'enabled')::boolean IS NOT FALSE OR (cfg->>'shadow')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'T1 defaults: %', cfg; END IF;

  -- 1) a hidden post is not queued; it is queued with a 180-240 s delay when it becomes visible
  INSERT INTO public.community_posts (user_id, content, is_active, ad_moderation_state, language)
  VALUES (u1, 'test post one', false, 'checking', 'az') RETURNING id INTO p1;
  IF EXISTS (SELECT 1 FROM public.community_ai_queue WHERE post_id = p1) THEN RAISE EXCEPTION 'T2 hidden post queued'; END IF;
  UPDATE public.community_posts SET is_active = true, ad_moderation_state = 'approved' WHERE id = p1;
  SELECT * INTO q FROM public.community_ai_queue WHERE post_id = p1;
  IF q IS NULL OR q.state <> 'pending' OR q.not_before < now() + interval '180 seconds' OR q.not_before > now() + interval '240 seconds' THEN
    RAISE EXCEPTION 'T3 delay: %', row_to_json(q);
  END IF;
  -- a like/count update does not re-queue; a second approval does not move the time
  UPDATE public.community_posts SET likes_count = coalesce(likes_count, 0) + 1 WHERE id = p1;
  IF (SELECT not_before FROM public.community_ai_queue WHERE post_id = p1) <> q.not_before THEN RAISE EXCEPTION 'T4 requeued'; END IF;
  -- the bot's own posts are never queued
  INSERT INTO public.community_posts (user_id, content, is_active, language) VALUES (bot, 'bot post', true, 'az') RETURNING id INTO p3;
  IF EXISTS (SELECT 1 FROM public.community_ai_queue WHERE post_id = p3) THEN RAISE EXCEPTION 'T5 own post queued'; END IF;

  -- 2) not claimable before not_before; claimable after; the lease hides it from a second claim
  IF EXISTS (SELECT 1 FROM public.community_ai_claim_v1(10, 240) c WHERE c.post_id = p1) THEN RAISE EXCEPTION 'T6 claimed early'; END IF;
  UPDATE public.community_ai_queue SET not_before = now() - interval '1 second' WHERE post_id = p1;
  SELECT count(*) INTO n FROM public.community_ai_claim_v1(10, 240) c WHERE c.post_id = p1;
  IF n <> 1 THEN RAISE EXCEPTION 'T7 claim'; END IF;
  IF EXISTS (SELECT 1 FROM public.community_ai_claim_v1(10, 240) c WHERE c.post_id = p1) THEN RAISE EXCEPTION 'T8 double claim'; END IF;

  -- 3) context facts
  ctx := public.community_ai_post_context_v1(p1, bot, false);
  IF NOT (ctx->>'found')::boolean OR ctx->'post'->>'content' <> 'test post one' OR ctx->'author'->>'country_code' <> 'TR'
     OR (ctx->>'author_opted_out')::boolean OR (ctx->>'already_replied')::boolean THEN RAISE EXCEPTION 'T9 context: %', ctx; END IF;
  INSERT INTO public.user_preferences (user_id, privacy_ai_no_replies) VALUES (u1, true)
  ON CONFLICT (user_id) DO UPDATE SET privacy_ai_no_replies = true;
  IF NOT (public.community_ai_post_context_v1(p1, bot, false)->>'author_opted_out')::boolean THEN RAISE EXCEPTION 'T10 opt-out'; END IF;

  -- 4) one bot reply per post, top level, as the bot; like once
  c := public.community_ai_post_reply_v1(p1, bot, 'Salam, test cavabı.', 'reply');
  IF c IS NULL OR NOT EXISTS (SELECT 1 FROM public.post_comments WHERE id = c AND user_id = bot AND post_id = p1 AND parent_comment_id IS NULL) THEN
    RAISE EXCEPTION 'T11 reply';
  END IF;
  c2 := public.community_ai_post_reply_v1(p1, bot, 'İkinci cavab.', 'reply');
  IF c2 IS NOT NULL OR (SELECT count(*) FROM public.post_comments WHERE post_id = p1 AND user_id = bot) <> 1 THEN RAISE EXCEPTION 'T12 second reply'; END IF;
  IF NOT (public.community_ai_post_context_v1(p1, bot, false)->>'already_replied')::boolean THEN RAISE EXCEPTION 'T13 already_replied'; END IF;
  liked := public.community_ai_like_v1(p1, bot);
  IF NOT liked OR public.community_ai_like_v1(p1, bot) THEN RAISE EXCEPTION 'T14 like'; END IF;
  -- a normal user id is refused as the bot
  BEGIN
    PERFORM public.community_ai_post_reply_v1(p1, u2, 'x', 'reply');
    RAISE EXCEPTION 'T15 non-bot accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE 'COMMUNITY_AI_BOT_INVALID%' THEN RAISE; END IF;
  END;

  -- 5) locked and hidden posts get no reply
  INSERT INTO public.community_posts (user_id, content, is_active, comments_locked, language) VALUES (u2, 'locked', true, true, 'az') RETURNING id INTO p2;
  IF public.community_ai_post_reply_v1(p2, bot, 'x', 'red_flag') IS NOT NULL THEN RAISE EXCEPTION 'T16 locked'; END IF;
  UPDATE public.community_posts SET comments_locked = false, is_active = false WHERE id = p2;
  IF public.community_ai_post_reply_v1(p2, bot, 'x', 'red_flag') IS NOT NULL OR public.community_ai_like_v1(p2, bot) THEN RAISE EXCEPTION 'T17 hidden'; END IF;

  -- 6) finish / retry
  PERFORM public.community_ai_finish_v1(p1, 'retry', 'test');
  SELECT * INTO q FROM public.community_ai_queue WHERE post_id = p1;
  IF q.state <> 'pending' OR q.not_before < now() + interval '100 seconds' THEN RAISE EXCEPTION 'T18 retry: %', row_to_json(q); END IF;
  PERFORM public.community_ai_finish_v1(p1, 'done', 'model_question');
  IF (SELECT state FROM public.community_ai_queue WHERE post_id = p1) <> 'done' THEN RAISE EXCEPTION 'T19 done'; END IF;

  -- 7) counts read the audit table (shadow and live apart)
  INSERT INTO public.community_ai_actions (post_id, action, reason_code, shadow, liked) VALUES (p1, 'reply', 'model_question', false, true);
  ctx := public.community_ai_post_context_v1(p1, bot, false);
  IF (ctx->'counts'->>'replies_today')::int < 1 OR (ctx->'counts'->>'author_replies_today')::int <> 1 THEN RAISE EXCEPTION 'T20 counts: %', ctx; END IF;
  IF (public.community_ai_post_context_v1(p1, bot, true)->'counts'->>'author_replies_today')::int <> 0 THEN RAISE EXCEPTION 'T21 shadow counts'; END IF;

  -- 8) grants: clients have no access to the new relations or RPCs
  IF has_table_privilege('authenticated', 'public.community_ai_queue', 'SELECT') OR has_table_privilege('anon', 'public.community_ai_actions', 'SELECT')
     OR has_function_privilege('authenticated', 'public.community_ai_post_reply_v1(uuid, uuid, text, text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.community_ai_claim_v1(integer, integer)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.community_ai_post_reply_v1(uuid, uuid, text, text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'T22 grants';
  END IF;

  -- 9) a signed-in non-admin cannot make itself a bot or take the ai badge
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u2, 'role', 'authenticated')::text, true);
  PERFORM set_config('request.jwt.claim.sub', u2::text, true);
  UPDATE public.profiles SET is_bot = true, badge_type = 'ai' WHERE user_id = u2;
  IF EXISTS (SELECT 1 FROM public.profiles WHERE user_id = u2 AND (is_bot OR badge_type = 'ai')) THEN RAISE EXCEPTION 'T23 self-elevation'; END IF;
  PERFORM set_config('request.jwt.claims', '', true);
  PERFORM set_config('request.jwt.claim.sub', '', true);

  RAISE WARNING 'COMMUNITY_AI_OK';
END $$;

ROLLBACK;
