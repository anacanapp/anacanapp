-- Admin panel: community groups, their founders and members, and per-group blocks.
--
-- Functions only. No relation is created or altered, so the CDC/writer guarding stays as it is:
-- every write goes to existing guarded tables (community_groups, group_memberships,
-- group_chat_access, moderator_actions) with the same semantics as the owner flow
-- chat_group_action_v3 (block/remove/unblock/demote, owner hand-over on leave).
-- Community and full-app restrictions are NOT handled here: the admin UI calls the existing
-- moderator_user_action_v1 (scope 'community' / 'full'), so they keep one implementation.
--
-- Group-level admin actions are audited in moderator_actions through moderator_begin_action_v1
-- (subject_kind 'group', action 'group_<action>'), so they show in the moderation action log and are
-- idempotent per p_request. They are not listed in my_moderator_decisions_v1 (user-facing decisions).
--
-- All functions are admin-only (has_role(auth.uid(),'admin'), otherwise 42501) and SECURITY DEFINER,
-- so they read without per-row RLS. member_count on community_groups can drift; counts are live.

CREATE OR REPLACE FUNCTION public.admin_community_groups_assert_v1()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_role(auth.uid(),'admin'::public.app_role) THEN
    RAISE EXCEPTION 'ADMIN_REQUIRED' USING ERRCODE='42501';
  END IF;
  RETURN auth.uid();
END $function$;

-- List of groups (active and inactive) with founder and live counts.
-- p_status: all | active | inactive. p_language: '' = all, 'none' = groups without a discovery language.
CREATE OR REPLACE FUNCTION public.admin_community_groups_v1(p_search text DEFAULT '', p_status text DEFAULT 'all', p_language text DEFAULT '',
  p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE term text:=lower(btrim(coalesce(p_search,''))); lang text:=lower(btrim(coalesce(p_language,''))); total bigint; items jsonb; languages jsonb; summary jsonb;
BEGIN
  PERFORM public.admin_community_groups_assert_v1();
  IF p_status IS NULL OR p_status NOT IN ('all','active','inactive') OR length(term)>100 OR length(lang)>16
    OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 200 OR p_offset IS NULL OR p_offset<0 THEN
    RAISE EXCEPTION 'ADMIN_INVALID_QUERY' USING ERRCODE='22023';
  END IF;
  WITH filtered AS (
    SELECT g.id,g.is_active,g.created_at
    FROM public.community_groups g
    LEFT JOIN public.profiles f ON f.user_id=g.created_by
    LEFT JOIN auth.users u ON u.id=g.created_by
    WHERE (p_status='all' OR p_status='active' AND g.is_active IS TRUE OR p_status='inactive' AND g.is_active IS NOT TRUE)
      AND (lang='' OR lang='none' AND g.discovery_language IS NULL OR g.discovery_language=lang)
      AND (term='' OR g.id::text=term OR position(term IN lower(coalesce(g.name,'')||' '||coalesce(g.name_en,'')||' '||coalesce(f.name,'')||' '||coalesce(f.email,u.email,'')))>0)
  ), page AS (
    SELECT id FROM filtered ORDER BY is_active IS TRUE DESC,created_at DESC NULLS LAST,id LIMIT p_limit OFFSET p_offset
  )
  SELECT (SELECT count(*) FROM filtered),
    coalesce(jsonb_agg(jsonb_build_object(
      'id',g.id,'name',g.name,'name_en',g.name_en,'description',g.description,'icon_emoji',g.icon_emoji,'cover_image_url',g.cover_image_url,
      'group_type',g.group_type,'chat_visibility',g.chat_visibility,'chat_posting_policy',g.chat_posting_policy,'discovery_language',g.discovery_language,
      'is_active',coalesce(g.is_active,false),'is_auto_join',coalesce(g.is_auto_join,false),'created_at',g.created_at,'updated_at',g.updated_at,
      'stored_member_count',g.member_count,'member_count',c.members,'admin_count',c.admins,'message_count',c.messages,'last_message_at',c.last_message_at,
      'blocked_count',c.blocked,'pending_count',c.pending,
      'founder',CASE WHEN g.created_by IS NULL THEN NULL ELSE jsonb_build_object('id',g.created_by,'name',f.name,'email',coalesce(f.email,u.email),
        'avatar_url',f.avatar_url,'is_member',c.founder_member) END
    ) ORDER BY g.is_active IS TRUE DESC,g.created_at DESC NULLS LAST,g.id),'[]'::jsonb)
  INTO total,items
  FROM page p JOIN public.community_groups g ON g.id=p.id
  LEFT JOIN public.profiles f ON f.user_id=g.created_by
  LEFT JOIN auth.users u ON u.id=g.created_by
  CROSS JOIN LATERAL (SELECT
    (SELECT count(*) FROM public.group_memberships m WHERE m.group_id=g.id) members,
    (SELECT count(*) FROM public.group_memberships m WHERE m.group_id=g.id AND m.role='admin') admins,
    (SELECT count(*) FROM public.group_messages x WHERE x.group_id=g.id AND x.deleted_at IS NULL) messages,
    (SELECT max(x.created_at) FROM public.group_messages x WHERE x.group_id=g.id AND x.deleted_at IS NULL) last_message_at,
    (SELECT count(*) FROM public.group_chat_access a WHERE a.group_id=g.id AND a.state='blocked') blocked,
    (SELECT count(*) FROM public.group_chat_access a WHERE a.group_id=g.id AND a.state IN ('requested','invited')) pending,
    EXISTS(SELECT 1 FROM public.group_memberships m WHERE m.group_id=g.id AND m.user_id=g.created_by) founder_member) c;
  SELECT coalesce(jsonb_agg(l ORDER BY l),'[]'::jsonb) INTO languages
    FROM (SELECT DISTINCT discovery_language l FROM public.community_groups WHERE discovery_language IS NOT NULL) d;
  SELECT jsonb_build_object('groups',count(*),'active',count(*) FILTER (WHERE is_active IS TRUE),'inactive',count(*) FILTER (WHERE is_active IS NOT TRUE))
    INTO summary FROM public.community_groups;
  RETURN jsonb_build_object('items',items,'total',total,'limit',p_limit,'offset',p_offset,'languages',languages,'summary',summary);
END $function$;

-- One group: header (founder, counts) and its people: members, the founder, and users with a
-- blocked / requested / invited access row (blocked users are no longer members, so they are listed
-- from group_chat_access to allow unblocking). Each row carries the active community/full restrictions
-- (moderator_restrictions plus legacy user_blocks rows not linked to one) so the UI can lift them with
-- moderator_user_action_v1('unrestrict', {restriction_id}).
-- p_state: all | members | admins | blocked | pending | restricted.
CREATE OR REPLACE FUNCTION public.admin_community_group_members_v1(p_group uuid, p_search text DEFAULT '', p_state text DEFAULT 'all',
  p_limit integer DEFAULT 50, p_offset integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE term text:=lower(btrim(coalesce(p_search,''))); g public.community_groups%ROWTYPE; total bigint; items jsonb; header jsonb;
BEGIN
  PERFORM public.admin_community_groups_assert_v1();
  IF p_group IS NULL OR p_state IS NULL OR p_state NOT IN ('all','members','admins','blocked','pending','restricted') OR length(term)>100
    OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 200 OR p_offset IS NULL OR p_offset<0 THEN
    RAISE EXCEPTION 'ADMIN_INVALID_QUERY' USING ERRCODE='22023';
  END IF;
  SELECT * INTO g FROM public.community_groups WHERE id=p_group;
  IF NOT FOUND THEN RAISE EXCEPTION 'ADMIN_GROUP_UNAVAILABLE' USING ERRCODE='P0002'; END IF;

  WITH people AS (
    SELECT m.user_id FROM public.group_memberships m WHERE m.group_id=p_group
    UNION SELECT a.user_id FROM public.group_chat_access a WHERE a.group_id=p_group AND a.state IN ('blocked','requested','invited')
    UNION SELECT g.created_by WHERE g.created_by IS NOT NULL
  ), ppl AS (
    SELECT p.user_id,m.role,m.joined_at,(m.user_id IS NOT NULL) is_member,(p.user_id=g.created_by) is_founder,a.state access_state,
      a.updated_at access_updated_at,pr.name,coalesce(pr.email,u.email) email,pr.avatar_url
    FROM people p
    LEFT JOIN public.group_memberships m ON m.group_id=p_group AND m.user_id=p.user_id
    LEFT JOIN public.group_chat_access a ON a.group_id=p_group AND a.user_id=p.user_id
    LEFT JOIN public.profiles pr ON pr.user_id=p.user_id
    LEFT JOIN auth.users u ON u.id=p.user_id
  ), filtered AS (
    SELECT * FROM ppl r
    WHERE (term='' OR r.user_id::text=term OR position(term IN lower(coalesce(r.name,'')||' '||coalesce(r.email,'')))>0)
      AND (p_state='all' OR p_state='members' AND r.is_member OR p_state='admins' AND (r.is_founder OR r.role='admin')
        OR p_state='blocked' AND r.access_state='blocked' OR p_state='pending' AND r.access_state IN ('requested','invited')
        OR p_state='restricted' AND public.is_user_blocked(r.user_id,'community'))
  ), page AS (
    SELECT * FROM filtered
    ORDER BY is_founder DESC,(role='admin') DESC NULLS LAST,(access_state='blocked') DESC NULLS LAST,joined_at DESC NULLS LAST,access_updated_at DESC NULLS LAST,user_id
    LIMIT p_limit OFFSET p_offset
  )
  SELECT (SELECT count(*) FROM filtered),
    coalesce(jsonb_agg(jsonb_build_object(
      'user_id',x.user_id,'name',x.name,'email',x.email,'avatar_url',x.avatar_url,'is_member',x.is_member,'role',x.role,'joined_at',x.joined_at,
      'is_founder',x.is_founder,'access_state',x.access_state,'access_updated_at',x.access_updated_at,
      'is_app_admin',public.has_role(x.user_id,'admin'::public.app_role),'is_moderator',public.has_role(x.user_id,'moderator'::public.app_role),
      'restrictions',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',z.id,'scope',z.scope,'expires_at',z.expires_at,'created_at',z.created_at,'legacy',z.legacy)
          ORDER BY z.created_at DESC),'[]'::jsonb) FROM (
        SELECT r.id,r.scope,r.expires_at,r.created_at,false legacy FROM public.moderator_restrictions r
          WHERE r.user_id=x.user_id AND r.revoked_at IS NULL AND (r.expires_at IS NULL OR r.expires_at>now()) AND r.scope IN ('community','full')
        UNION ALL
        SELECT b.id,b.block_type,b.expires_at,b.created_at,true FROM public.user_blocks b
          WHERE b.user_id=x.user_id AND b.is_active=true AND (b.expires_at IS NULL OR b.expires_at>now()) AND b.block_type IN ('community','full')
            AND NOT EXISTS(SELECT 1 FROM public.moderator_restrictions r WHERE r.id=b.id OR r.legacy_block_id=b.id)) z)
    ) ORDER BY x.is_founder DESC,(x.role='admin') DESC NULLS LAST,(x.access_state='blocked') DESC NULLS LAST,x.joined_at DESC NULLS LAST,
      x.access_updated_at DESC NULLS LAST,x.user_id),'[]'::jsonb)
  INTO total,items FROM page x;

  SELECT jsonb_build_object('id',g.id,'name',g.name,'icon_emoji',g.icon_emoji,'chat_visibility',g.chat_visibility,'discovery_language',g.discovery_language,
    'is_active',coalesce(g.is_active,false),'created_at',g.created_at,
    'member_count',(SELECT count(*) FROM public.group_memberships m WHERE m.group_id=g.id),
    'message_count',(SELECT count(*) FROM public.group_messages x WHERE x.group_id=g.id AND x.deleted_at IS NULL),
    'founder',CASE WHEN g.created_by IS NULL THEN NULL ELSE (SELECT jsonb_build_object('id',g.created_by,'name',f.name,'email',coalesce(f.email,u.email),'avatar_url',f.avatar_url)
      FROM auth.users u LEFT JOIN public.profiles f ON f.user_id=u.id WHERE u.id=g.created_by) END)
  INTO header;
  RETURN jsonb_build_object('group',header,'items',items,'total',total,'limit',p_limit,'offset',p_offset);
END $function$;

-- Group-level action on one user, mirroring chat_group_action_v3:
--   block   remove the membership, group_chat_access state 'blocked' (cannot rejoin, request or be invited)
--   unblock 'blocked' -> 'removed' (may join or be invited again)
--   remove  remove the membership, state 'removed' (stays 'blocked' if already blocked)
--   demote  group admin -> member
-- Blocking the founder of a chat group closes the group (is_active=false; the owner chose this so a blocked
-- founder's group does not live on under someone else). Removing the founder hands the group over like the
-- owner's own 'leave': the earliest group admin, else the earliest member, becomes founder; with nobody left
-- the group closes.
-- Legacy (non-chat) groups have no chat ownership, so their created_by is left as it is.
CREATE OR REPLACE FUNCTION public.admin_community_group_member_action_v1(p_group uuid, p_user uuid, p_action text, p_reason text DEFAULT 'other',
  p_request uuid DEFAULT NULL)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE actor uuid:=public.admin_community_groups_assert_v1(); request uuid:=coalesce(p_request,gen_random_uuid()); started jsonb;
  g public.community_groups%ROWTYPE; mrow public.group_memberships%ROWTYPE; access_state text; was_member boolean; was_founder boolean;
  next_owner uuid; owner_now uuid; desired text; changed integer; before_value jsonb; response_value jsonb;
BEGIN
  IF p_group IS NULL OR p_user IS NULL OR p_action IS NULL OR p_action NOT IN ('block','unblock','remove','demote') THEN
    RAISE EXCEPTION 'ADMIN_INVALID_ACTION' USING ERRCODE='22023';
  END IF;
  IF p_action='block' AND p_user=actor THEN RAISE EXCEPTION 'ADMIN_SELF_ACTION' USING ERRCODE='42501'; END IF;
  SELECT * INTO g FROM public.community_groups WHERE id=p_group FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ADMIN_GROUP_UNAVAILABLE' USING ERRCODE='P0002'; END IF;
  IF NOT EXISTS(SELECT 1 FROM auth.users WHERE id=p_user) THEN RAISE EXCEPTION 'ADMIN_USER_UNAVAILABLE' USING ERRCODE='P0002'; END IF;

  started:=public.moderator_begin_action_v1(request,p_user,'group',p_group,'group_'||p_action,coalesce(p_reason,''),'','',
    jsonb_build_object('group',p_group,'user',p_user,'action',p_action,'reason',p_reason));
  IF (started->>'replay')::boolean THEN RETURN started->'response'; END IF;

  SELECT * INTO mrow FROM public.group_memberships WHERE group_id=p_group AND user_id=p_user;
  was_member:=FOUND;
  SELECT state INTO access_state FROM public.group_chat_access WHERE group_id=p_group AND user_id=p_user;
  was_founder:=coalesce(g.created_by=p_user,false);
  before_value:=jsonb_build_object('is_member',was_member,'role',mrow.role,'access_state',access_state,'is_founder',was_founder,'group_active',g.is_active);

  IF p_action IN ('block','remove') THEN
    IF was_founder AND g.chat_visibility IS NOT NULL AND p_action='block' THEN
      UPDATE public.community_groups SET is_active=false,updated_at=now() WHERE id=p_group;
    ELSIF was_founder AND g.chat_visibility IS NOT NULL THEN
      SELECT m.user_id INTO next_owner FROM public.group_memberships m
        WHERE m.group_id=p_group AND m.user_id<>p_user
          AND NOT EXISTS(SELECT 1 FROM public.group_chat_access a WHERE a.group_id=p_group AND a.user_id=m.user_id AND a.state='blocked')
        ORDER BY (m.role='admin') DESC,m.joined_at,m.user_id LIMIT 1;
      IF next_owner IS NULL THEN
        UPDATE public.community_groups SET is_active=false,created_by=NULL,updated_at=now() WHERE id=p_group;
      ELSE
        UPDATE public.group_memberships SET role='admin' WHERE group_id=p_group AND user_id=next_owner;
        UPDATE public.community_groups SET created_by=next_owner,updated_at=now() WHERE id=p_group;
      END IF;
    END IF;
    DELETE FROM public.group_memberships WHERE group_id=p_group AND user_id=p_user;
    desired:=CASE WHEN p_action='block' OR access_state='blocked' THEN 'blocked' ELSE 'removed' END;
    SELECT created_by INTO owner_now FROM public.community_groups WHERE id=p_group;
    INSERT INTO public.group_chat_access(group_id,user_id,state,actor_id,owner_id) VALUES(p_group,p_user,desired,actor,owner_now)
      ON CONFLICT(group_id,user_id) DO UPDATE SET state=EXCLUDED.state,actor_id=EXCLUDED.actor_id,owner_id=EXCLUDED.owner_id,updated_at=now();
    response_value:=jsonb_build_object('state',desired,'was_member',was_member,'new_founder',next_owner,
      'group_closed',was_founder AND g.chat_visibility IS NOT NULL AND (p_action='block' OR next_owner IS NULL));
  ELSIF p_action='unblock' THEN
    UPDATE public.group_chat_access SET state='removed',actor_id=actor,updated_at=now() WHERE group_id=p_group AND user_id=p_user AND state='blocked';
    GET DIAGNOSTICS changed=ROW_COUNT;
    response_value:=jsonb_build_object('state',CASE WHEN changed>0 THEN 'removed' ELSE coalesce(access_state,'none') END,'changed',changed>0);
  ELSE
    IF was_founder THEN RAISE EXCEPTION 'ADMIN_GROUP_FOUNDER_ROLE' USING ERRCODE='42501'; END IF;
    IF NOT was_member THEN RAISE EXCEPTION 'ADMIN_GROUP_MEMBERSHIP_REQUIRED' USING ERRCODE='P0002'; END IF;
    UPDATE public.group_memberships SET role='member' WHERE group_id=p_group AND user_id=p_user AND role='admin';
    GET DIAGNOSTICS changed=ROW_COUNT;
    response_value:=jsonb_build_object('state','member','changed',changed>0);
  END IF;

  UPDATE public.community_groups SET updated_at=now() WHERE id=p_group;
  response_value:=response_value||jsonb_build_object('id',request,'group_id',p_group,'user_id',p_user,'action',p_action);
  UPDATE public.moderator_actions SET before_data=before_value,after_data=response_value,response=response_value WHERE id=request;
  RETURN response_value;
END $function$;

-- Activate / deactivate a group (same column the existing community section toggles), audited.
CREATE OR REPLACE FUNCTION public.admin_community_group_set_active_v1(p_group uuid, p_active boolean, p_reason text DEFAULT 'other', p_request uuid DEFAULT NULL)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE actor uuid:=public.admin_community_groups_assert_v1(); request uuid:=coalesce(p_request,gen_random_uuid()); started jsonb;
  g public.community_groups%ROWTYPE; response_value jsonb;
BEGIN
  IF p_group IS NULL OR p_active IS NULL THEN RAISE EXCEPTION 'ADMIN_INVALID_ACTION' USING ERRCODE='22023'; END IF;
  SELECT * INTO g FROM public.community_groups WHERE id=p_group FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ADMIN_GROUP_UNAVAILABLE' USING ERRCODE='P0002'; END IF;
  started:=public.moderator_begin_action_v1(request,NULL,'group',p_group,CASE WHEN p_active THEN 'group_activate' ELSE 'group_deactivate' END,
    coalesce(p_reason,''),'','',jsonb_build_object('group',p_group,'active',p_active,'reason',p_reason));
  IF (started->>'replay')::boolean THEN RETURN started->'response'; END IF;
  UPDATE public.community_groups SET is_active=p_active,updated_at=now() WHERE id=p_group;
  response_value:=jsonb_build_object('id',request,'group_id',p_group,'is_active',p_active,'changed',coalesce(g.is_active,false)<>p_active);
  UPDATE public.moderator_actions SET before_data=jsonb_build_object('is_active',g.is_active),after_data=response_value,response=response_value WHERE id=request;
  RETURN response_value;
END $function$;

REVOKE ALL ON FUNCTION public.admin_community_groups_assert_v1() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.admin_community_groups_v1(text,text,text,integer,integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_community_group_members_v1(uuid,text,text,integer,integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_community_group_member_action_v1(uuid,uuid,text,text,uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_community_group_set_active_v1(uuid,boolean,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_community_groups_v1(text,text,text,integer,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_community_group_members_v1(uuid,text,text,integer,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_community_group_member_action_v1(uuid,uuid,text,text,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_community_group_set_active_v1(uuid,boolean,text,uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
