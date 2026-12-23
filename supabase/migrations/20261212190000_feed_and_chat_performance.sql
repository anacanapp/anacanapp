-- Community feed and group chat performance (applied to production on 2026-12-12).
--
-- During the 2026-12-12 signup surge the database ran out of CPU:
-- * get_community_feed_v2 ordered by CASE expressions, so no index could give the
--   order and row security ran on every post of the language (about 4.3 s a call).
--   The default 'recent' feed now has a fast path with the same rows and order,
--   served by community_posts_feed_main_idx / community_posts_feed_group_idx.
-- * chat_messages_v2 (group) tested chat_message_visible_v2 on every message older
--   than the reader's joined_at. The same rule (members from joined_at, owners all)
--   is now applied once as a lower bound; the per-row check stays the authority.
-- * The "new posts" check (is_active, language, group_id IS NULL, ORDER BY
--   created_at DESC) gets matching partial indexes.
--
-- Results were compared with the previous functions on production data inside a
-- rolled-back transaction before the switch (72/72 feed pages, 174/174 chat pages
-- identical). Indexes were created CONCURRENTLY on production; IF NOT EXISTS makes
-- this file a no-op there.

CREATE INDEX IF NOT EXISTS community_posts_feed_main_idx ON public.community_posts
  (language, (coalesce(is_pinned, false)) DESC, created_at DESC, id DESC)
  WHERE is_active = true AND group_id IS NULL;
CREATE INDEX IF NOT EXISTS community_posts_feed_group_idx ON public.community_posts
  (group_id, language, (coalesce(is_pinned, false)) DESC, created_at DESC, id DESC)
  WHERE is_active = true AND group_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS community_posts_live_lang_created_idx ON public.community_posts
  (language, created_at DESC) WHERE is_active AND group_id IS NULL;
CREATE INDEX IF NOT EXISTS community_posts_live_created_idx ON public.community_posts
  (created_at DESC) WHERE is_active AND group_id IS NULL;

CREATE OR REPLACE FUNCTION public.get_community_feed_v2(p_language text, p_view text DEFAULT 'recent'::text, p_group_id uuid DEFAULT NULL::uuid, p_author_id uuid DEFAULT NULL::uuid, p_search text DEFAULT NULL::text, p_limit integer DEFAULT 31, p_offset integer DEFAULT 0)
 RETURNS SETOF community_posts
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE actor uuid:=auth.uid(); pattern text;
BEGIN
 IF actor IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 IF NOT public.community_language_valid_v1(p_language) THEN RAISE EXCEPTION 'COMMUNITY_INVALID_LANGUAGE' USING ERRCODE='22023'; END IF;
 IF p_view IS NULL OR p_view NOT IN ('recent','popular','mine','saved','following','profile') OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100
  OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 100000 OR length(coalesce(p_search,''))>200 THEN RAISE EXCEPTION 'INVALID_FEED_FILTER' USING ERRCODE='22023'; END IF;
 pattern:=CASE WHEN nullif(btrim(p_search),'') IS NOT NULL THEN '%'||replace(replace(replace(btrim(p_search),'\','\\'),'%','\%'),'_','\_')||'%' END;
 -- Fast path for the default feed: the same rows and order as the general query below,
 -- written so the planner walks community_posts_feed_recent_idx and stops after
 -- p_offset + p_limit visible rows instead of checking row security on every post.
 IF p_view='recent' AND pattern IS NULL THEN
  IF p_group_id IS NULL THEN
   RETURN QUERY SELECT p.* FROM public.community_posts p
    WHERE p.is_active=true AND p.language=p_language AND p.group_id IS NULL
    ORDER BY coalesce(p.is_pinned,false) DESC, p.created_at DESC, p.id DESC LIMIT p_limit OFFSET p_offset;
  ELSE
   RETURN QUERY SELECT p.* FROM public.community_posts p
    WHERE p.is_active=true AND p.language=p_language AND p.group_id=p_group_id
    ORDER BY coalesce(p.is_pinned,false) DESC, p.created_at DESC, p.id DESC LIMIT p_limit OFFSET p_offset;
  END IF;
  RETURN;
 END IF;
 RETURN QUERY SELECT p.* FROM public.community_posts p LEFT JOIN public.community_post_bookmarks b ON b.post_id=p.id AND b.user_id=actor
 WHERE p.is_active=true AND p.language=p_language
  AND CASE WHEN p_view IN ('mine','saved','profile') THEN p_group_id IS NULL OR p.group_id=p_group_id ELSE p.group_id IS NOT DISTINCT FROM p_group_id END
  AND CASE p_view
   WHEN 'mine' THEN p.user_id=actor
   WHEN 'saved' THEN b.post_id IS NOT NULL
   WHEN 'following' THEN NOT coalesce(p.is_anonymous,false) AND EXISTS(SELECT 1 FROM public.community_follows f WHERE f.follower_id=actor AND f.following_id=p.user_id)
   WHEN 'profile' THEN p.user_id=p_author_id AND (p.user_id=actor OR NOT coalesce(p.is_anonymous,false) OR public.has_role(actor,'admin'::public.app_role))
   ELSE true END
  AND (pattern IS NULL OR p.content ILIKE pattern OR (NOT coalesce(p.is_anonymous,false) AND EXISTS(SELECT 1 FROM public.public_profile_cards c WHERE c.user_id=p.user_id AND c.name ILIKE pattern)))
 ORDER BY CASE WHEN p_view='recent' THEN coalesce(p.is_pinned,false)::integer ELSE 0 END DESC,
  CASE WHEN p_view='popular' THEN coalesce(p.likes_count,0)+coalesce(p.comments_count,0) ELSE 0 END DESC,
  CASE WHEN p_view='saved' THEN b.created_at ELSE p.created_at END DESC,p.id DESC
 LIMIT p_limit OFFSET p_offset;
END $function$
;
CREATE OR REPLACE FUNCTION public.chat_messages_v2(p_kind text, p_target uuid, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 60)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE actor uuid:=auth.uid(); boundary timestamptz; floor_at timestamptz;
BEGIN
  IF actor IS NULL OR p_target IS NULL OR p_limit IS NULL OR p_kind IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_kind NOT IN ('direct','partner','group') OR (p_before_at IS NULL)<>(p_before_id IS NULL) THEN RAISE EXCEPTION 'CHAT_INVALID_PAGE' USING ERRCODE='22023'; END IF;
  SELECT cleared_before INTO boundary FROM public.chat_conversation_state_v1 WHERE user_id=actor AND peer_id=p_target;
  IF p_kind='direct' THEN RETURN QUERY SELECT to_jsonb(x) FROM public.direct_messages x
    WHERE ((sender_id=actor AND receiver_id=p_target) OR (sender_id=p_target AND receiver_id=actor)) AND created_at>coalesce(boundary,'-infinity'::timestamptz)
      AND (p_before_at IS NULL OR (created_at,id)<(p_before_at,p_before_id)) ORDER BY created_at DESC,id DESC LIMIT p_limit;
  ELSIF p_kind='partner' THEN RETURN QUERY SELECT to_jsonb(x) FROM public.partner_messages x
    WHERE ((sender_id=actor AND receiver_id=p_target) OR (sender_id=p_target AND receiver_id=actor)) AND message_type IN ('text','love','image','audio','video')
      AND created_at>coalesce(boundary,'-infinity'::timestamptz) AND (p_before_at IS NULL OR (created_at,id)<(p_before_at,p_before_id)) ORDER BY created_at DESC,id DESC LIMIT p_limit;
  ELSE
    IF NOT public.chat_group_member_v2(p_target) THEN RAISE EXCEPTION 'CHAT_GROUP_MEMBERSHIP_REQUIRED' USING ERRCODE='42501'; END IF;
    -- Same visibility rule as chat_message_visible_v2 (members see messages from their
    -- joined_at, owners see all), computed once so the index scan skips older rows
    -- instead of testing each one. The per-row check stays as the authority.
    floor_at:=CASE WHEN public.chat_group_owner_v3(p_target) THEN '-infinity'::timestamptz
      ELSE (SELECT m.joined_at FROM public.group_memberships m WHERE m.group_id=p_target AND m.user_id=actor) END;
    RETURN QUERY SELECT to_jsonb(x) FROM public.group_messages x WHERE group_id=p_target AND x.created_at>=floor_at AND public.chat_message_visible_v2('group',id)
      AND (p_before_at IS NULL OR (created_at,id)<(p_before_at,p_before_id)) ORDER BY created_at DESC,id DESC LIMIT p_limit;
  END IF;
END $function$
;

