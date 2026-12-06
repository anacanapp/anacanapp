-- Anacan AI community bot, fix after 20261206120000_community_ai_bot.sql.
-- community_ai_post_context_v1 runs as service_role (SECURITY INVOKER), and on production service_role has no SELECT
-- on public.ad_brand_members, so the dry run failed with "permission denied for table ad_brand_members".
-- Instead of widening grants on that table, one narrow SECURITY DEFINER helper answers only "is this user an
-- active brand member" (boolean), EXECUTE for service_role only; post_context_v1 calls it. Nothing else changes.
-- Applied by /home/anacan-runner/run-sql.py. Idempotent.
BEGIN;

CREATE OR REPLACE FUNCTION public.community_ai_is_brand_member_v1(p_user uuid)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE v boolean := false;
BEGIN
  IF p_user IS NULL OR to_regclass('public.ad_brand_members') IS NULL THEN RETURN false; END IF;
  EXECUTE 'SELECT EXISTS (SELECT 1 FROM public.ad_brand_members WHERE user_id = $1 AND is_active)' INTO v USING p_user;
  RETURN coalesce(v, false);
END
$function$;

REVOKE ALL ON FUNCTION public.community_ai_is_brand_member_v1(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.community_ai_is_brand_member_v1(uuid) TO service_role;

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
  v_brand := public.community_ai_is_brand_member_v1(p.user_id);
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


REVOKE ALL ON FUNCTION public.community_ai_post_context_v1(uuid, uuid, boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.community_ai_post_context_v1(uuid, uuid, boolean) TO service_role;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'pgadmin') THEN
    ALTER FUNCTION public.community_ai_is_brand_member_v1(uuid) OWNER TO pgadmin;
    ALTER FUNCTION public.community_ai_post_context_v1(uuid, uuid, boolean) OWNER TO pgadmin;
  END IF;
END $$;

COMMIT;
