-- Group list, new-posts check and PostgREST plan choice (applied to production on 2026-12-12).
--
-- * chat_groups_v4 looked for each group's last message by testing
--   chat_message_visible_v2 on every message, newest first. For a member who joined
--   recently none of the history is visible, so it read the whole group (up to 20 s).
--   The same visibility lower bound (members from joined_at, owners all) is now part
--   of the scan; the per-row check stays. 90/90 production comparisons identical.
-- * The Flutter new-posts check orders by created_at DESC NULLS LAST; it gets its own
--   partial index.
-- * PostgREST runs prepared statements. Once Postgres switched them to a generic plan
--   it no longer knew the LIMIT and scanned and sorted every post of a language with
--   row security on each (about 8 s). Custom plans use the matching index (about 5 ms).

CREATE INDEX IF NOT EXISTS community_posts_live_lang_created_nl_idx ON public.community_posts
  (language, created_at DESC NULLS LAST) WHERE is_active AND group_id IS NULL;

ALTER ROLE authenticator SET plan_cache_mode = 'force_custom_plan';

CREATE OR REPLACE FUNCTION public.chat_groups_v4(p_language text, p_scope text DEFAULT 'all'::text, p_group uuid DEFAULT NULL::uuid, p_search text DEFAULT ''::text)
 RETURNS SETOF jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
  IF auth.uid() IS NULL OR p_scope IS NULL OR p_scope NOT IN ('all','mine','public','private') OR length(coalesce(p_search,''))>100 THEN RAISE EXCEPTION 'CHAT_INVALID_GROUP_QUERY'; END IF;
  IF NOT public.community_language_valid_v1(p_language) THEN RAISE EXCEPTION 'COMMUNITY_INVALID_LANGUAGE' USING ERRCODE='22023'; END IF;
  RETURN QUERY SELECT to_jsonb(g)||jsonb_build_object('is_member',m.user_id IS NOT NULL,'member_role',m.role,
    'is_owner',g.created_by=auth.uid(),'can_manage',public.chat_group_admin_v2(g.id),'access_state',a.state,
    'pending_count',CASE WHEN g.created_by=auth.uid() THEN (SELECT count(*) FROM public.group_chat_access WHERE group_id=g.id AND state='requested') ELSE 0 END,
    'unread_count',CASE WHEN m.user_id IS NULL THEN 0 ELSE (SELECT count(*) FROM public.group_messages x WHERE x.group_id=g.id AND x.sender_id<>auth.uid() AND x.deleted_at IS NULL
      AND x.created_at>=m.joined_at AND x.created_at>coalesce(m.last_read_at,m.joined_at)) END,
    'last_message',last.content,'last_message_type',last.message_type,'last_message_at',last.created_at)
    FROM public.community_groups g LEFT JOIN public.group_memberships m ON m.group_id=g.id AND m.user_id=auth.uid()
    LEFT JOIN public.group_chat_access a ON a.group_id=g.id AND a.user_id=auth.uid()
    LEFT JOIN LATERAL(SELECT x.content,x.message_type,x.created_at FROM public.group_messages x WHERE x.group_id=g.id AND m.user_id IS NOT NULL AND x.deleted_at IS NULL
      -- Lower bound of chat_message_visible_v2 (members from joined_at, owners all), so the
      -- scan for the last message skips history the reader cannot see.
      AND x.created_at>=CASE WHEN public.chat_group_owner_v3(g.id) THEN '-infinity'::timestamptz ELSE m.joined_at END
      AND public.chat_message_visible_v2('group',x.id) ORDER BY x.created_at DESC,x.id DESC LIMIT 1) last ON true
    WHERE g.is_active=true AND g.chat_visibility IN ('public','private') AND g.discovery_language=p_language AND (p_group IS NULL OR g.id=p_group)
      AND (a.state IS DISTINCT FROM 'blocked' OR p_group IS NOT NULL)
      AND (p_scope='all' OR p_scope='mine' AND (m.user_id IS NOT NULL OR a.state IN ('invited','requested')) OR g.chat_visibility=p_scope)
      AND (coalesce(p_search,'')='' OR position(lower(p_search) IN lower(g.name))>0)
    ORDER BY (m.user_id IS NOT NULL) DESC,coalesce(last.created_at,g.created_at) DESC,g.id LIMIT 300;
END $function$
;

