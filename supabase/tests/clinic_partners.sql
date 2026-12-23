-- Checks for 20261223100000_clinic_partners.sql: clinic labels for doctors of active clinics only (signed in, at most
-- 200 ids), admin-only clinic writes, and the sponsor fields of a clinic QR campaign (saved, cleared, returned by
-- promo_campaign_public_v1 / promo_reserve_v1, counted in promo_admin_list_v1). Runs in one transaction, rolls back:
--   psql -v ON_ERROR_STOP=1 -f supabase/tests/clinic_partners.sql      (ends with CLINIC_PARTNERS_OK)
BEGIN;
CREATE TEMP TABLE t_ids (k text PRIMARY KEY, v text);
GRANT ALL ON t_ids TO authenticated, anon, service_role;
INSERT INTO auth.users (id, email) VALUES
  ('a3000000-0000-4000-8000-00000000000a', 'qa-clinic-admin@example.test'),
  ('b3000000-0000-4000-8000-00000000000b', 'qa-clinic-doctor@example.test'),
  ('c3000000-0000-4000-8000-00000000000c', 'qa-clinic-doctor2@example.test'),
  ('d3000000-0000-4000-8000-00000000000d', 'qa-clinic-mum@example.test');
INSERT INTO public.user_roles (user_id, role) VALUES ('a3000000-0000-4000-8000-00000000000a', 'admin');

CREATE OR REPLACE FUNCTION pg_temp.act(u text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', coalesce(u, ''), true);
  PERFORM set_config('request.jwt.claims', CASE WHEN u IS NULL THEN '' ELSE json_build_object('sub', u, 'role', 'authenticated')::text END, true);
END $$;
CREATE OR REPLACE FUNCTION pg_temp.expect_fail(sql text, code text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN EXECUTE sql; EXCEPTION WHEN others THEN
    IF SQLERRM NOT LIKE '%' || code || '%' THEN RAISE EXCEPTION 'expected % got %', code, SQLERRM; END IF; RETURN; END;
  RAISE EXCEPTION 'expected failure % for %', code, sql;
END $$;
CREATE OR REPLACE FUNCTION pg_temp.ok(cond boolean, label text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN IF cond IS NOT TRUE THEN RAISE EXCEPTION 'check failed: %', label; END IF; END $$;
GRANT EXECUTE ON FUNCTION pg_temp.act(text), pg_temp.expect_fail(text, text), pg_temp.ok(boolean, text) TO authenticated, anon, service_role;

SET LOCAL ROLE authenticated;
-- A mother cannot manage clinics or read the tables.
SELECT pg_temp.act('d3000000-0000-4000-8000-00000000000d');
SELECT pg_temp.expect_fail($$SELECT public.clinic_admin_save_v1(NULL, '{"name":"X Klinika","logo_url":"https://x.test/l.png"}')$$, 'ADMIN_ONLY');
SELECT pg_temp.expect_fail($$SELECT count(*) FROM public.partner_clinics$$, 'permission denied');

-- The admin adds Sağlam Ailə with two doctors.
SELECT pg_temp.act('a3000000-0000-4000-8000-00000000000a');
INSERT INTO t_ids VALUES ('clinic', public.clinic_admin_save_v1(NULL, '{"name":"Sağlam Ailə","logo_url":"https://saglamaile.az/logo.png"}')::text);
SELECT pg_temp.expect_fail($$SELECT public.clinic_admin_save_v1(NULL, '{"name":"Bad","logo_url":"http://x.test/l.png"}')$$, 'check');
SELECT public.clinic_admin_set_doctor_v1((SELECT v FROM t_ids WHERE k = 'clinic')::uuid, 'b3000000-0000-4000-8000-00000000000b', true);
SELECT public.clinic_admin_set_doctor_v1((SELECT v FROM t_ids WHERE k = 'clinic')::uuid, 'c3000000-0000-4000-8000-00000000000c', true);
SELECT pg_temp.expect_fail($$SELECT public.clinic_admin_set_doctor_v1((SELECT v FROM t_ids WHERE k = 'clinic')::uuid, 'e3000000-0000-4000-8000-00000000000e', true)$$, 'CLINIC_USER');
SELECT pg_temp.ok(jsonb_array_length(public.clinic_admin_list_v1()->0->'doctors') = 2, 'two doctors listed');

-- Any signed-in person sees the label of the doctors, not of others.
SELECT pg_temp.act('d3000000-0000-4000-8000-00000000000d');
SELECT pg_temp.ok(jsonb_array_length(public.community_clinic_labels_v1(ARRAY['b3000000-0000-4000-8000-00000000000b', 'd3000000-0000-4000-8000-00000000000d']::uuid[])) = 1, 'one label');
SELECT pg_temp.ok(public.community_clinic_labels_v1(ARRAY['b3000000-0000-4000-8000-00000000000b']::uuid[])->0->>'clinic' = 'Sağlam Ailə', 'clinic name');
SELECT pg_temp.ok(public.community_clinic_labels_v1(ARRAY['b3000000-0000-4000-8000-00000000000b']::uuid[])->0->>'logo_url' = 'https://saglamaile.az/logo.png', 'logo');
SELECT pg_temp.ok(public.community_clinic_labels_v1((SELECT array_agg(gen_random_uuid()) FROM generate_series(1, 201))) = '[]'::jsonb, 'over 200 ids answers nothing');
SELECT pg_temp.act(NULL);
SELECT pg_temp.ok(public.community_clinic_labels_v1(ARRAY['b3000000-0000-4000-8000-00000000000b']::uuid[]) = '[]'::jsonb, 'signed out answers nothing');

-- Removing a doctor and pausing the clinic hide the labels.
SELECT pg_temp.act('a3000000-0000-4000-8000-00000000000a');
SELECT public.clinic_admin_set_doctor_v1((SELECT v FROM t_ids WHERE k = 'clinic')::uuid, 'c3000000-0000-4000-8000-00000000000c', false);
SELECT public.clinic_admin_save_v1((SELECT v FROM t_ids WHERE k = 'clinic')::uuid, '{"is_active":false}');
SELECT pg_temp.act('d3000000-0000-4000-8000-00000000000d');
SELECT pg_temp.ok(public.community_clinic_labels_v1(ARRAY['b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-00000000000c']::uuid[]) = '[]'::jsonb, 'paused clinic shows no label');

-- A clinic gift campaign carries its sponsor.
SELECT pg_temp.act('a3000000-0000-4000-8000-00000000000a');
INSERT INTO t_ids VALUES ('camp', public.promo_admin_save_v1(NULL, '{"code":"QA-SAGLAM-12","title":"Sağlam Ailə 12 ay","duration":"yearly","eligibility":"everyone","max_uses":100,"sponsor_name":"Sağlam Ailə","sponsor_logo_url":"https://saglamaile.az/logo.png"}')::text);
SELECT pg_temp.expect_fail($$SELECT public.promo_admin_save_v1(NULL, '{"code":"QA-BAD-LOGO","title":"x","duration":"yearly","sponsor_logo_url":"https://saglamaile.az/logo.png"}')$$, 'promo_campaigns_sponsor_check');
SELECT pg_temp.ok((public.promo_campaign_public_v1('qa-saglam-12')->>'sponsor_name') = 'Sağlam Ailə', 'public sponsor');
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT pg_temp.ok((public.promo_reserve_v1('d3000000-0000-4000-8000-00000000000d', 'QA-SAGLAM-12')->>'sponsor_logo_url') = 'https://saglamaile.az/logo.png', 'reserve returns sponsor');
SELECT public.promo_finish_v1((SELECT id FROM public.promo_redemptions WHERE user_id = 'd3000000-0000-4000-8000-00000000000d'), true, NULL);
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act('a3000000-0000-4000-8000-00000000000a');
SELECT pg_temp.ok((SELECT (x->>'granted')::int FROM jsonb_array_elements(public.promo_admin_list_v1()) x WHERE x->>'code' = 'QA-SAGLAM-12') = 1, 'one activated code counted');
-- Updating without the sponsor keys keeps them; "" clears both.
SELECT public.promo_admin_save_v1((SELECT v FROM t_ids WHERE k = 'camp')::uuid, '{"title":"Sağlam Ailə hədiyyə"}');
SELECT pg_temp.ok((public.promo_campaign_public_v1('QA-SAGLAM-12')->>'sponsor_name') = 'Sağlam Ailə', 'sponsor kept');
SELECT public.promo_admin_save_v1((SELECT v FROM t_ids WHERE k = 'camp')::uuid, '{"sponsor_name":"","sponsor_logo_url":""}');
SELECT pg_temp.ok(public.promo_campaign_public_v1('QA-SAGLAM-12')->'sponsor_name' = 'null'::jsonb, 'sponsor cleared');
RESET ROLE;

SELECT 'CLINIC_PARTNERS_OK';
ROLLBACK;
