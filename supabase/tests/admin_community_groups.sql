-- Checks for 20261212200000_admin_community_groups.sql: admin-only access, group list with founder and live
-- counts, member list with access state and community/app restrictions, group block/unblock/remove/demote
-- (founder block closes the group, founder remove hands over or closes), activation, audit rows and request replay.
-- Runs in one transaction and rolls back:
--   psql -v ON_ERROR_STOP=1 -f supabase/tests/admin_community_groups.sql   (ends with ADMIN_COMMUNITY_GROUPS_OK; any broken rule raises)
BEGIN;
INSERT INTO auth.users (id, email) VALUES
  ('a7000000-0000-4000-8000-00000000000a', 'qa-acg-admin@example.test'),
  ('a7000000-0000-4000-8000-0000000000f1', 'qa-acg-founder@example.test'),
  ('a7000000-0000-4000-8000-0000000000f2', 'qa-acg-founder2@example.test'),
  ('a7000000-0000-4000-8000-0000000000b1', 'qa-acg-groupadmin@example.test'),
  ('a7000000-0000-4000-8000-0000000000b2', 'qa-acg-member2@example.test'),
  ('a7000000-0000-4000-8000-0000000000b3', 'qa-acg-member3@example.test'),
  ('a7000000-0000-4000-8000-0000000000c1', 'qa-acg-requester@example.test'),
  ('a7000000-0000-4000-8000-0000000000d1', 'qa-acg-outsider@example.test');
-- As postgres: the production profile guard lets only service roles write protected fields.
SET LOCAL ROLE postgres;
INSERT INTO public.profiles (user_id, name, email)
  SELECT id, 'QA ' || split_part(email, '@', 1), email FROM auth.users WHERE email LIKE 'qa-acg-%@example.test'
  ON CONFLICT (user_id) DO UPDATE SET name = EXCLUDED.name, email = EXCLUDED.email;
RESET ROLE;
INSERT INTO public.user_roles (user_id, role) VALUES ('a7000000-0000-4000-8000-00000000000a', 'admin');

CREATE OR REPLACE FUNCTION pg_temp.act(u text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', coalesce(u, ''), true);
  PERFORM set_config('request.jwt.claims', CASE WHEN u IS NULL THEN '' ELSE json_build_object('sub', u, 'role', 'authenticated')::text END, true);
END $$;
CREATE OR REPLACE FUNCTION pg_temp.expect_fail(sql text, code text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN EXECUTE sql; EXCEPTION WHEN others THEN
    IF SQLERRM NOT LIKE '%' || code || '%' AND SQLSTATE <> code THEN RAISE EXCEPTION 'expected % got % %', code, SQLSTATE, SQLERRM; END IF; RETURN; END;
  RAISE EXCEPTION 'expected failure % for %', code, sql;
END $$;
CREATE OR REPLACE FUNCTION pg_temp.ok(cond boolean, label text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN IF cond IS NOT TRUE THEN RAISE EXCEPTION 'check failed: %', label; END IF; END $$;
GRANT EXECUTE ON FUNCTION pg_temp.act(text), pg_temp.expect_fail(text, text), pg_temp.ok(boolean, text) TO authenticated, anon, service_role;

-- Fixtures (as the migration owner).
--   G1 public chat group (az): founder F1 (admin), B1 group admin, B2 and B3 members, C1 requested to join.
--   G2 legacy inactive group without founder or language.  G3 private chat group whose founder F2 is its only member.
INSERT INTO public.community_groups (id, name, icon_emoji, chat_visibility, discovery_language, is_active, created_by, member_count) VALUES
  ('a7000000-0000-4000-8000-0000000000e1', 'QA ACG söhbət', '💬', 'public', 'az', true, 'a7000000-0000-4000-8000-0000000000f1', 0),
  ('a7000000-0000-4000-8000-0000000000e2', 'QA ACG köhnə', '🌿', NULL, NULL, false, NULL, 0),
  ('a7000000-0000-4000-8000-0000000000e3', 'QA ACG gizli', '🔒', 'private', 'az', true, 'a7000000-0000-4000-8000-0000000000f2', 0);
INSERT INTO public.group_memberships (group_id, user_id, role, joined_at) VALUES
  ('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000f1', 'admin', now() - interval '10 days'),
  ('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b1', 'admin', now() - interval '9 days'),
  ('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b2', 'member', now() - interval '8 days'),
  ('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b3', 'member', now() - interval '7 days'),
  ('a7000000-0000-4000-8000-0000000000e3', 'a7000000-0000-4000-8000-0000000000f2', 'admin', now() - interval '5 days');
INSERT INTO public.group_chat_access (group_id, user_id, state, actor_id, owner_id) VALUES
  ('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000c1', 'requested', 'a7000000-0000-4000-8000-0000000000c1', 'a7000000-0000-4000-8000-0000000000f1');
-- Stored counter drifts on purpose; the admin list must show the live count.
UPDATE public.community_groups SET member_count = 999 WHERE id = 'a7000000-0000-4000-8000-0000000000e1';
-- A legacy app-wide block (user_blocks only) for B3.
INSERT INTO public.user_blocks (user_id, blocked_by, reason, block_type, is_active)
  VALUES ('a7000000-0000-4000-8000-0000000000b3', 'a7000000-0000-4000-8000-00000000000a', 'QA', 'full', true);

SET LOCAL ROLE authenticated;
-- 1. Only admins: a member, an outsider and anon are refused with 42501.
SELECT pg_temp.act('a7000000-0000-4000-8000-0000000000d1');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_groups_v1('', 'all', '', 50, 0)$$, '42501');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_group_members_v1('a7000000-0000-4000-8000-0000000000e1', '', 'all', 50, 0)$$, '42501');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b2', 'block', 'spam', gen_random_uuid())$$, '42501');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_group_set_active_v1('a7000000-0000-4000-8000-0000000000e1', false, 'other', gen_random_uuid())$$, '42501');
SELECT pg_temp.act('a7000000-0000-4000-8000-0000000000f1');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b2', 'block', 'spam', gen_random_uuid())$$, 'ADMIN_REQUIRED');
SELECT pg_temp.act(NULL);
SELECT pg_temp.expect_fail($$SELECT public.admin_community_groups_v1('', 'all', '', 50, 0)$$, '42501');

-- 2. Group list: search, live counts, founder, filters.
SELECT pg_temp.act('a7000000-0000-4000-8000-00000000000a');
CREATE TEMP TABLE t_list ON COMMIT DROP AS SELECT public.admin_community_groups_v1('QA ACG', 'all', '', 50, 0) AS v;
SELECT pg_temp.ok((SELECT (v->>'total')::int FROM t_list) = 3, 'search finds the three fixture groups');
SELECT pg_temp.ok((SELECT (v->'items'->0->>'is_active')::boolean FROM t_list), 'active groups first');
SELECT pg_temp.ok((SELECT (i->>'member_count')::int = 4 AND (i->>'stored_member_count')::int = 999 AND (i->>'admin_count')::int = 2
  AND (i->>'pending_count')::int = 1 AND (i->>'message_count')::int = 0 AND i->'founder'->>'email' = 'qa-acg-founder@example.test'
  AND (i->'founder'->>'is_member')::boolean AND i->>'chat_visibility' = 'public' AND i->>'discovery_language' = 'az'
  FROM t_list, jsonb_array_elements(v->'items') i WHERE i->>'id' = 'a7000000-0000-4000-8000-0000000000e1'), 'live counts and founder');
SELECT pg_temp.ok((SELECT i->'founder' = 'null'::jsonb FROM t_list, jsonb_array_elements(v->'items') i WHERE i->>'id' = 'a7000000-0000-4000-8000-0000000000e2'), 'no founder');
SELECT pg_temp.ok((public.admin_community_groups_v1('qa-acg-founder2', 'all', '', 50, 0)->'items'->0->>'id') = 'a7000000-0000-4000-8000-0000000000e3', 'search by founder email');
SELECT pg_temp.ok((SELECT array_agg(i->>'id') FROM jsonb_array_elements(public.admin_community_groups_v1('QA ACG', 'inactive', '', 50, 0)->'items') i)
  = ARRAY['a7000000-0000-4000-8000-0000000000e2'], 'inactive filter');
SELECT pg_temp.ok((SELECT array_agg(i->>'id') FROM jsonb_array_elements(public.admin_community_groups_v1('QA ACG', 'all', 'none', 50, 0)->'items') i)
  = ARRAY['a7000000-0000-4000-8000-0000000000e2'], 'groups without a language');
SELECT pg_temp.ok((public.admin_community_groups_v1('QA ACG', 'active', 'az', 1, 1)->>'total')::int = 2
  AND jsonb_array_length(public.admin_community_groups_v1('QA ACG', 'active', 'az', 1, 1)->'items') = 1, 'paging');
SELECT pg_temp.ok(public.admin_community_groups_v1('', 'all', '', 1, 0)->'languages' ? 'az', 'language list');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_groups_v1('', 'deleted', '', 50, 0)$$, 'ADMIN_INVALID_QUERY');

-- 3. Members: founder first, requester listed with its access state, restrictions shown.
SELECT public.moderator_user_action_v1('a7000000-0000-4000-8000-0000000000b2', 'restrict', 'spam', '',
  jsonb_build_object('scope', 'community', 'seconds', 86400), 'a7000000-0000-4000-8000-000000000101');
CREATE TEMP TABLE t_members ON COMMIT DROP AS SELECT public.admin_community_group_members_v1('a7000000-0000-4000-8000-0000000000e1', '', 'all', 50, 0) AS v;
SELECT pg_temp.ok((SELECT (v->>'total')::int FROM t_members) = 5, 'four members and one requester');
SELECT pg_temp.ok((SELECT v->'items'->0->>'user_id' = 'a7000000-0000-4000-8000-0000000000f1' AND (v->'items'->0->>'is_founder')::boolean FROM t_members), 'founder first');
SELECT pg_temp.ok((SELECT v->'items'->1->>'user_id' = 'a7000000-0000-4000-8000-0000000000b1' AND v->'items'->1->>'role' = 'admin' FROM t_members), 'group admin next');
SELECT pg_temp.ok((SELECT i->>'access_state' = 'requested' AND NOT (i->>'is_member')::boolean FROM t_members, jsonb_array_elements(v->'items') i
  WHERE i->>'user_id' = 'a7000000-0000-4000-8000-0000000000c1'), 'requester');
SELECT pg_temp.ok((SELECT i->'restrictions'->0->>'id' = 'a7000000-0000-4000-8000-000000000101' AND i->'restrictions'->0->>'scope' = 'community'
  AND NOT (i->'restrictions'->0->>'legacy')::boolean AND jsonb_array_length(i->'restrictions') = 1
  FROM t_members, jsonb_array_elements(v->'items') i WHERE i->>'user_id' = 'a7000000-0000-4000-8000-0000000000b2'), 'community restriction, legacy twin not repeated');
SELECT pg_temp.ok((SELECT i->'restrictions'->0->>'scope' = 'full' AND (i->'restrictions'->0->>'legacy')::boolean
  FROM t_members, jsonb_array_elements(v->'items') i WHERE i->>'user_id' = 'a7000000-0000-4000-8000-0000000000b3'), 'legacy app block');
SELECT pg_temp.ok((SELECT v->'group'->>'founder' IS NOT NULL AND (v->'group'->>'member_count')::int = 4 FROM t_members), 'header');
SELECT pg_temp.ok((public.admin_community_group_members_v1('a7000000-0000-4000-8000-0000000000e1', '', 'restricted', 50, 0)->>'total')::int = 2, 'restricted filter');
SELECT pg_temp.ok((public.admin_community_group_members_v1('a7000000-0000-4000-8000-0000000000e1', '', 'admins', 50, 0)->>'total')::int = 2, 'admins filter');
SELECT pg_temp.ok((public.admin_community_group_members_v1('a7000000-0000-4000-8000-0000000000e1', '', 'pending', 50, 0)->>'total')::int = 1, 'pending filter');
SELECT pg_temp.ok((public.admin_community_group_members_v1('a7000000-0000-4000-8000-0000000000e1', 'member2', 'all', 50, 0)->'items'->0->>'user_id')
  = 'a7000000-0000-4000-8000-0000000000b2', 'search by email');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_group_members_v1('a7000000-0000-4000-8000-0000000000ff', '', 'all', 50, 0)$$, 'ADMIN_GROUP_UNAVAILABLE');

-- 4. Block from the group: membership removed, access 'blocked' owned by the founder, audited, replay-safe.
SELECT public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b2', 'block', 'spam',
  'a7000000-0000-4000-8000-000000000201');
SELECT pg_temp.ok((public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b2', 'block', 'spam',
  'a7000000-0000-4000-8000-000000000201')->>'state') = 'blocked', 'replay returns the stored response');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b3', 'block', 'spam',
  'a7000000-0000-4000-8000-000000000201')$$, 'MODERATOR_REQUEST_CONFLICT');
SELECT pg_temp.ok((SELECT i->>'access_state' = 'blocked' AND NOT (i->>'is_member')::boolean
  FROM jsonb_array_elements(public.admin_community_group_members_v1('a7000000-0000-4000-8000-0000000000e1', '', 'blocked', 50, 0)->'items') i), 'blocked user still listed');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-00000000000a', 'block', 'other', gen_random_uuid())$$, 'ADMIN_SELF_ACTION');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b2', 'ban', 'other', gen_random_uuid())$$, 'ADMIN_INVALID_ACTION');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b2', 'unblock', 'nonsense', gen_random_uuid())$$, 'MODERATOR_INVALID_ACTION');
RESET ROLE;
SELECT pg_temp.ok(NOT EXISTS(SELECT 1 FROM public.group_memberships WHERE group_id = 'a7000000-0000-4000-8000-0000000000e1' AND user_id = 'a7000000-0000-4000-8000-0000000000b2'), 'membership removed');
SELECT pg_temp.ok((SELECT state = 'blocked' AND actor_id = 'a7000000-0000-4000-8000-00000000000a' AND owner_id = 'a7000000-0000-4000-8000-0000000000f1'
  FROM public.group_chat_access WHERE group_id = 'a7000000-0000-4000-8000-0000000000e1' AND user_id = 'a7000000-0000-4000-8000-0000000000b2'), 'access blocked');
SELECT pg_temp.ok((SELECT count(*) = 1 AND bool_and(subject_kind = 'group' AND subject_id = 'a7000000-0000-4000-8000-0000000000e1' AND action = 'group_block'
  AND user_id = 'a7000000-0000-4000-8000-0000000000b2' AND response->>'state' = 'blocked' AND (before_data->>'is_member')::boolean)
  FROM public.moderator_actions WHERE id = 'a7000000-0000-4000-8000-000000000201'), 'audit row');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act('a7000000-0000-4000-8000-00000000000a');

-- 5. Unblock: 'blocked' -> 'removed'; community restriction lifted through the existing moderator RPC.
SELECT pg_temp.ok((public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b2', 'unblock', 'other',
  gen_random_uuid())->>'state') = 'removed', 'unblocked');
SELECT public.moderator_user_action_v1('a7000000-0000-4000-8000-0000000000b2', 'unrestrict', 'other', '',
  jsonb_build_object('restriction_id', 'a7000000-0000-4000-8000-000000000101'), gen_random_uuid());
SELECT pg_temp.ok((public.admin_community_group_members_v1('a7000000-0000-4000-8000-0000000000e1', '', 'restricted', 50, 0)->>'total')::int = 1, 'restriction lifted');

-- 6. Demote: group admin -> member; founder role cannot be demoted; non-members cannot be demoted.
SELECT pg_temp.ok((public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b1', 'demote', 'other',
  gen_random_uuid())->>'changed')::boolean, 'demoted');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000f1', 'demote', 'other', gen_random_uuid())$$, 'ADMIN_GROUP_FOUNDER_ROLE');
SELECT pg_temp.expect_fail($$SELECT public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b2', 'demote', 'other', gen_random_uuid())$$, 'ADMIN_GROUP_MEMBERSHIP_REQUIRED');

-- 7. Remove (not block) B3: access 'removed'.
SELECT pg_temp.ok((public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000b3', 'remove', 'other',
  gen_random_uuid())->>'state') = 'removed', 'removed');

-- 8. Block the founder while members remain: the group closes, nobody takes it over.
SELECT pg_temp.ok((SELECT (r->>'group_closed')::boolean AND r->>'new_founder' IS NULL FROM (SELECT public.admin_community_group_member_action_v1(
  'a7000000-0000-4000-8000-0000000000e1', 'a7000000-0000-4000-8000-0000000000f1', 'block', 'harassment', gen_random_uuid()) AS r) x), 'founder block closes group');
-- 9. Remove (not block) the only member and founder of G3: nobody to hand over to, the group closes.
SELECT pg_temp.ok((public.admin_community_group_member_action_v1('a7000000-0000-4000-8000-0000000000e3', 'a7000000-0000-4000-8000-0000000000f2', 'remove', 'spam',
  gen_random_uuid())->>'group_closed')::boolean, 'group closed');
-- 10. Activate the legacy group.
SELECT pg_temp.ok((public.admin_community_group_set_active_v1('a7000000-0000-4000-8000-0000000000e2', true, 'other', 'a7000000-0000-4000-8000-000000000301')->>'changed')::boolean, 'activated');
RESET ROLE;
SELECT pg_temp.ok((SELECT created_by = 'a7000000-0000-4000-8000-0000000000f1' AND NOT is_active FROM public.community_groups WHERE id = 'a7000000-0000-4000-8000-0000000000e1'), 'G1 closed, founder kept');
SELECT pg_temp.ok((SELECT count(*) = 0 FROM public.community_groups WHERE created_by = 'a7000000-0000-4000-8000-0000000000b1'), 'no member promoted to founder');
SELECT pg_temp.ok((SELECT count(*) = 1 FROM public.group_memberships WHERE group_id = 'a7000000-0000-4000-8000-0000000000e1'), 'only B1 remains');
SELECT pg_temp.ok((SELECT state = 'blocked' AND owner_id = 'a7000000-0000-4000-8000-0000000000f1' FROM public.group_chat_access
  WHERE group_id = 'a7000000-0000-4000-8000-0000000000e1' AND user_id = 'a7000000-0000-4000-8000-0000000000f1'), 'old founder blocked');
SELECT pg_temp.ok((SELECT state = 'removed' FROM public.group_chat_access
  WHERE group_id = 'a7000000-0000-4000-8000-0000000000e1' AND user_id = 'a7000000-0000-4000-8000-0000000000b3'), 'B3 removed');
SELECT pg_temp.ok((SELECT NOT is_active AND created_by IS NULL FROM public.community_groups WHERE id = 'a7000000-0000-4000-8000-0000000000e3'), 'G3 inactive');
SELECT pg_temp.ok((SELECT state = 'removed' FROM public.group_chat_access
  WHERE group_id = 'a7000000-0000-4000-8000-0000000000e3' AND user_id = 'a7000000-0000-4000-8000-0000000000f2'), 'G3 founder removed');
SELECT pg_temp.ok((SELECT is_active FROM public.community_groups WHERE id = 'a7000000-0000-4000-8000-0000000000e2'), 'G2 active');
SELECT pg_temp.ok((SELECT action = 'group_activate' AND user_id IS NULL AND subject_kind = 'group' FROM public.moderator_actions
  WHERE id = 'a7000000-0000-4000-8000-000000000301'), 'activation audited');

DO $$ BEGIN RAISE NOTICE 'ADMIN_COMMUNITY_GROUPS_OK'; END $$;
ROLLBACK;
