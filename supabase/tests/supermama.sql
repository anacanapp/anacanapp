-- Checks for 20261212150000_supermama.sql: feature flags, tenant/role guards, server pricing, payment idempotency,
-- store-transaction ownership, video access, publishing rules, booking capacity and the widget rate limit.
-- Runs in one transaction and rolls back:
--   psql -v ON_ERROR_STOP=1 -f supabase/tests/supermama.sql      (ends with SUPERMAMA_OK; any broken rule raises)
BEGIN;
CREATE TEMP TABLE t_ids (k text PRIMARY KEY, v text);
GRANT ALL ON t_ids TO authenticated, anon, service_role;
INSERT INTO auth.users (id, email) VALUES
  ('a1000000-0000-4000-8000-00000000000a', 'qa-sm-admin@example.test'),
  ('b1000000-0000-4000-8000-00000000000b', 'qa-sm-owner@example.test'),
  ('c1000000-0000-4000-8000-00000000000c', 'qa-sm-trainer@example.test'),
  ('d1000000-0000-4000-8000-00000000000d', 'qa-sm-mum@example.test'),
  ('e1000000-0000-4000-8000-00000000000e', 'qa-sm-other@example.test');
INSERT INTO public.user_roles (user_id, role) VALUES ('a1000000-0000-4000-8000-00000000000a', 'admin');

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

-- Fixtures (as the migration owner): a published, reviewed course with a free and a paid lesson, a class with 1 place.
INSERT INTO t_ids SELECT 'P', public._sm_partner_id()::text;
INSERT INTO t_ids VALUES ('C', '0c000000-0000-4000-8000-0000000000c1'), ('L1', '0c000000-0000-4000-8000-0000000000a1'),
  ('L2', '0c000000-0000-4000-8000-0000000000a2');
INSERT INTO public.supermama_courses (id, partner_id, title, price_azn, compare_at_azn, status)
  VALUES ('0c000000-0000-4000-8000-0000000000c1', (SELECT v::uuid FROM t_ids WHERE k = 'P'), '{"az":"QA kurs"}', 14.99, 20, 'draft');
INSERT INTO public.supermama_lessons (id, course_id, title, position, is_free_preview, video_path, video_mime) VALUES
  ('0c000000-0000-4000-8000-0000000000a1', '0c000000-0000-4000-8000-0000000000c1', '{"az":"Pulsuz dərs"}', 1, true,
   '0c000000-0000-4000-8000-0000000000c1/0c000000-0000-4000-8000-0000000000a1/22222222-2222-4222-8222-222222222222.mp4', 'video/mp4'),
  ('0c000000-0000-4000-8000-0000000000a2', '0c000000-0000-4000-8000-0000000000c1', '{"az":"Pullu dərs"}', 2, false, NULL, NULL);
INSERT INTO public.supermama_classes (partner_id, title, starts_at, capacity)
  SELECT v::uuid, 'QA yoqa', now() + interval '2 days', 1 FROM t_ids WHERE k = 'P';
INSERT INTO t_ids SELECT 'K', id::text FROM public.supermama_classes WHERE title = 'QA yoqa';
INSERT INTO public.supermama_promo_codes (partner_id, code, kind, value, max_uses)
  SELECT v::uuid, 'QAHALF', 'pct', 50, 1 FROM t_ids WHERE k = 'P';
INSERT INTO public.supermama_promo_codes (partner_id, code, kind, value)
  SELECT v::uuid, 'QAFREE', 'price', 0 FROM t_ids WHERE k = 'P';
INSERT INTO public.supermama_promo_codes (partner_id, code, kind, value, is_active)
  SELECT v::uuid, 'QAOFF', 'fixed', 5, false FROM t_ids WHERE k = 'P';

-- Pure pricing helpers.
SELECT pg_temp.ok(public._sm_discount('pct', 50, 14.99) = 7.50, 'pct 50 of 14.99 = 7.50 off');
SELECT pg_temp.ok(public._sm_discount('pct', 10, 14.99) = 1.50, 'pct 10 rounds to cents');
SELECT pg_temp.ok(public._sm_discount('fixed', 20, 14.99) = 14.99, 'fixed never below zero');
SELECT pg_temp.ok(public._sm_discount('price', 9.99, 14.99) = 5.00, 'price kind sets the final price');
SELECT pg_temp.ok(public._sm_discount('price', 30, 14.99) = 0, 'price above list gives no discount');

SET LOCAL ROLE authenticated;
-- 1. Everything is off by default: app, purchase and widget refuse; the catalogue says enabled=false.
SELECT pg_temp.act('d1000000-0000-4000-8000-00000000000d');
SELECT pg_temp.ok(public.supermama_catalog_v1('az') = '{"enabled": false}'::jsonb, 'catalog off');
SELECT pg_temp.ok(NOT (public.supermama_flags_v1()->>'enabled')::boolean, 'flags off');
SELECT pg_temp.expect_fail($$SELECT public.supermama_schedule_v1(14)$$, 'SM_FEATURE_OFF');
SELECT pg_temp.expect_fail($$SELECT public.supermama_request_v1('{"name":"A","phone":"+994501112233","consent":"supermama-contact-v1"}')$$, 'SM_FEATURE_OFF');
SELECT pg_temp.expect_fail($$SELECT public.supermama_ask_v1(NULL, 'Bu bir test sualıdır, uzun', 'supermama-question-v1')$$, 'SM_FEATURE_OFF');
-- Direct table access is closed for clients.
SELECT pg_temp.expect_fail($$SELECT * FROM public.supermama_leads$$, 'permission denied');
SELECT pg_temp.expect_fail($$SELECT * FROM public.supermama_orders$$, 'permission denied');
SELECT pg_temp.expect_fail($$INSERT INTO public.supermama_course_access (user_id, course_id, source) VALUES (auth.uid(), (SELECT v::uuid FROM t_ids WHERE k = 'C'), 'manual')$$, 'permission denied');
-- Service-only functions are not callable by clients.
SELECT pg_temp.expect_fail($$SELECT public.supermama_svc_order_paid_v1(gen_random_uuid(), 1, 'x')$$, 'permission denied');
-- Non-admins cannot switch flags or add staff; non-staff cannot open the CRM.
SELECT pg_temp.expect_fail($$SELECT public.supermama_admin_set_flags_v1('{"enabled":true}')$$, 'ADMIN_ONLY');
SELECT pg_temp.expect_fail($$SELECT public.supermama_admin_set_staff_v1('qa-sm-mum@example.test', 'owner', true)$$, 'ADMIN_ONLY');
SELECT pg_temp.expect_fail($$SELECT public.supermama_crm_me_v1()$$, 'SM_STAFF_ONLY');
SELECT pg_temp.expect_fail($$SELECT public.supermama_crm_leads_v1(10)$$, 'SM_STAFF_ONLY');
SELECT pg_temp.act(NULL);
SELECT pg_temp.expect_fail($$SELECT public.supermama_crm_today_v1()$$, 'SM_LOGIN');

-- 2. Admin grants staff and switches on everything except the widget.
SELECT pg_temp.act('a1000000-0000-4000-8000-00000000000a');
SELECT pg_temp.ok((public.supermama_admin_set_staff_v1('QA-SM-Owner@example.test', 'owner', true, 'QA Owner')->>'ok')::boolean, 'owner added');
SELECT pg_temp.ok((public.supermama_admin_set_staff_v1('qa-sm-trainer@example.test', 'trainer', true)->>'ok')::boolean, 'trainer added');
SELECT pg_temp.ok(public.supermama_admin_set_staff_v1('nobody@example.test', 'owner', true)->>'error' = 'no_account', 'unknown e-mail');
SELECT public.supermama_admin_set_flags_v1('{"enabled":true,"home_card":true,"services":true,"booking":true,"requests":true,"courses":true,
  "purchase":true,"free_preview":true,"ask_expert":true,"promo_codes":true,"push_campaigns":true,"community_label":true,"banner":true,
  "website_widget":false,"unknown_key":true,"courses_typo":"yes"}');
SELECT pg_temp.ok(NOT (public.supermama_admin_overview_v1()->'settings' ? 'unknown_key'), 'unknown flag key dropped');
SELECT pg_temp.ok((public.supermama_flags_v1()->>'booking')::boolean AND NOT (public.supermama_flags_v1()->>'website_widget')::boolean, 'flags saved');

-- 3. Publishing needs a medical review; the CRM cannot set it, the admin can.
SELECT pg_temp.act('b1000000-0000-4000-8000-00000000000b');
SELECT pg_temp.ok(public.supermama_crm_me_v1()->>'role' = 'owner', 'owner role');
SELECT pg_temp.expect_fail($$SELECT public.supermama_crm_course_publish_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), true)$$, 'SM_MEDICAL_REVIEW_REQUIRED');
SELECT pg_temp.expect_fail($$SELECT public.supermama_admin_course_review_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), 'Dr QA', NULL, true)$$, 'ADMIN_ONLY');
SELECT pg_temp.act('a1000000-0000-4000-8000-00000000000a');
SELECT public.supermama_admin_course_review_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), '{{NEEDED: medical reviewer}} QA', 'qa', true);
SELECT pg_temp.act('b1000000-0000-4000-8000-00000000000b');
-- every lesson needs a video before publishing
SELECT pg_temp.expect_fail($$SELECT public.supermama_crm_course_publish_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), true)$$, 'SM_LESSON_WITHOUT_VIDEO');
SELECT pg_temp.expect_fail($$SELECT public.supermama_crm_lesson_video_set_v1((SELECT v::uuid FROM t_ids WHERE k = 'L2'), 'other/path.mp4', 'video/mp4', 10)$$, 'SM_PATH_INVALID');
RESET ROLE;
DO $$ BEGIN
  IF to_regclass('storage.objects') IS NOT NULL THEN
    EXECUTE 'INSERT INTO storage.objects (bucket_id, name) VALUES ($1, $2)' USING 'supermama-videos',
      (SELECT c.v || '/' || l.v || '/33333333-3333-4333-8333-333333333333.mp4' FROM t_ids c, t_ids l WHERE c.k = 'C' AND l.k = 'L2');
  END IF;
END $$;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act('b1000000-0000-4000-8000-00000000000b');
SELECT public.supermama_crm_lesson_video_set_v1((SELECT v::uuid FROM t_ids WHERE k = 'L2'),
  (SELECT c.v || '/' || l.v || '/33333333-3333-4333-8333-333333333333.mp4' FROM t_ids c, t_ids l WHERE c.k = 'C' AND l.k = 'L2'), 'video/mp4', 1000, 600);
SELECT pg_temp.ok(public.supermama_crm_course_publish_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), true)->>'status' = 'published', 'published');
-- a trainer cannot change courses, read leads or sales
SELECT pg_temp.act('c1000000-0000-4000-8000-00000000000c');
SELECT pg_temp.ok(public.supermama_crm_me_v1()->>'role' = 'trainer', 'trainer role');
SELECT pg_temp.expect_fail($$SELECT public.supermama_crm_course_publish_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), false)$$, 'SM_MANAGER_ONLY');
SELECT pg_temp.expect_fail($$SELECT public.supermama_crm_leads_v1(10)$$, 'SM_MANAGER_ONLY');
SELECT pg_temp.expect_fail($$SELECT public.supermama_crm_orders_v1(now() - interval '1 day', now())$$, 'SM_MANAGER_ONLY');
SELECT pg_temp.ok(jsonb_typeof(public.supermama_crm_classes_v1(now(), now() + interval '7 days')) = 'array', 'trainer sees the calendar');

-- 4. The app: catalogue, course page, server quote and promo rules.
SELECT pg_temp.act('d1000000-0000-4000-8000-00000000000d');
SELECT pg_temp.ok(jsonb_array_length(public.supermama_catalog_v1('en')->'services') = 7, 'seven services');
SELECT pg_temp.ok(public.supermama_catalog_v1('en')->'services'->0->>'title' = 'Yoga and pilates', 'english title');
SELECT pg_temp.ok(EXISTS (SELECT 1 FROM jsonb_array_elements(public.supermama_catalog_v1('az')->'courses') c WHERE c->>'id' = (SELECT v FROM t_ids WHERE k = 'C')), 'course listed');
SELECT pg_temp.ok(NOT EXISTS (SELECT 1 FROM jsonb_array_elements(public.supermama_catalog_v1('az')->'courses') c WHERE c->>'title' LIKE '%NEEDED%'), 'draft placeholder course hidden');
SELECT pg_temp.ok((SELECT bool_and(NOT (l ? 'video_path')) FROM jsonb_array_elements(public.supermama_course_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), 'az')->'lesson_list') l), 'no storage paths leak');
SELECT pg_temp.ok((public.supermama_course_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), 'az')->'lesson_list'->0->>'playable')::boolean, 'free lesson playable');
SELECT pg_temp.ok(NOT (public.supermama_course_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), 'az')->'lesson_list'->1->>'playable')::boolean, 'paid lesson locked');
SELECT pg_temp.ok((public.supermama_quote_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), NULL)->>'amount')::numeric = 14.99, 'quote 14.99');
SELECT pg_temp.ok((public.supermama_quote_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), ' qahalf ')->>'amount')::numeric = 7.49, 'quote with 50%');
SELECT pg_temp.ok(public.supermama_quote_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), 'QAOFF')->>'promo_error' = 'PROMO_INACTIVE', 'inactive promo');
SELECT pg_temp.ok(public.supermama_quote_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), 'NOPE')->>'promo_error' = 'PROMO_NOT_FOUND', 'unknown promo');
SELECT pg_temp.ok((public.supermama_quote_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), 'NOPE')->>'amount')::numeric = 14.99, 'bad promo keeps price');
SELECT pg_temp.expect_fail($$SELECT public.supermama_progress_save_v1((SELECT v::uuid FROM t_ids WHERE k = 'L2'), 30, false)$$, 'SM_NO_ACCESS');
SELECT public.supermama_progress_save_v1((SELECT v::uuid FROM t_ids WHERE k = 'L1'), 30, false);

-- 5. Payments (service role): server price, amount check, owner check, idempotency, promo usage.
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT pg_temp.ok(public.supermama_svc_lesson_media_v1('d1000000-0000-4000-8000-00000000000d', (SELECT v::uuid FROM t_ids WHERE k = 'L1'))->>'via' = 'preview', 'preview access');
SELECT pg_temp.ok(public.supermama_svc_lesson_media_v1('d1000000-0000-4000-8000-00000000000d', (SELECT v::uuid FROM t_ids WHERE k = 'L2'))->>'reason' = 'not_owned', 'paid lesson refused');
SELECT pg_temp.ok((public.supermama_svc_lesson_media_v1('c1000000-0000-4000-8000-00000000000c', (SELECT v::uuid FROM t_ids WHERE k = 'L2'))->>'ok')::boolean, 'staff preview');
INSERT INTO t_ids SELECT 'O1', public.supermama_svc_order_create_v1('d1000000-0000-4000-8000-00000000000d', (SELECT v::uuid FROM t_ids WHERE k = 'C'), 'QAHALF', 'web')->>'order_id';
SELECT pg_temp.ok((public.supermama_svc_order_get_v1((SELECT v::uuid FROM t_ids WHERE k = 'O1'))->>'amount')::numeric = 7.49, 'order priced by server');
SELECT pg_temp.ok(public.supermama_svc_order_paid_v1((SELECT v::uuid FROM t_ids WHERE k = 'O1'), 14.99, 'tx1') = 'amount_mismatch', 'amount mismatch refused');
SELECT pg_temp.ok(public.supermama_svc_lesson_media_v1('d1000000-0000-4000-8000-00000000000d', (SELECT v::uuid FROM t_ids WHERE k = 'L2'))->>'reason' = 'not_owned', 'no access before payment');
SELECT pg_temp.ok(public.supermama_svc_order_paid_v1((SELECT v::uuid FROM t_ids WHERE k = 'O1'), 7.49, 'tx1') = 'paid', 'paid');
SELECT pg_temp.ok(public.supermama_svc_order_paid_v1((SELECT v::uuid FROM t_ids WHERE k = 'O1'), 7.49, 'tx1') = 'duplicate', 'idempotent');
SELECT pg_temp.ok(public.supermama_svc_lesson_media_v1('d1000000-0000-4000-8000-00000000000d', (SELECT v::uuid FROM t_ids WHERE k = 'L2'))->>'via' = 'owner', 'access after payment');
SELECT pg_temp.expect_fail($$SELECT public.supermama_svc_order_create_v1('d1000000-0000-4000-8000-00000000000d', (SELECT v::uuid FROM t_ids WHERE k = 'C'), NULL, 'web')$$, 'SM_ALREADY_OWNED');
-- the promo had one use: it is now used up for the next person
SELECT pg_temp.expect_fail($$SELECT public.supermama_svc_order_create_v1('e1000000-0000-4000-8000-00000000000e', (SELECT v::uuid FROM t_ids WHERE k = 'C'), 'QAHALF', 'web')$$, 'SM_PROMO_USED_UP');
-- an order whose owner no longer exists is never marked paid
INSERT INTO t_ids SELECT 'O2', public.supermama_svc_order_create_v1('e1000000-0000-4000-8000-00000000000e', (SELECT v::uuid FROM t_ids WHERE k = 'C'), NULL, 'web')->>'order_id';
RESET ROLE;
UPDATE public.supermama_orders SET user_id = 'f1000000-0000-4000-8000-00000000000f' WHERE id = (SELECT v::uuid FROM t_ids WHERE k = 'O2');
SET LOCAL ROLE service_role;
SELECT pg_temp.ok(public.supermama_svc_order_paid_v1((SELECT v::uuid FROM t_ids WHERE k = 'O2'), 14.99, 'tx2') = 'no_owner', 'owner checked');
-- a 100 % promo is granted at once with no payment
SELECT pg_temp.ok((public.supermama_svc_order_create_v1('e1000000-0000-4000-8000-00000000000e', (SELECT v::uuid FROM t_ids WHERE k = 'C'), 'QAFREE', 'web')->>'free')::boolean, 'free promo');
-- store transactions: one account per transaction
SELECT pg_temp.ok(public.supermama_svc_store_grant_v1('c1000000-0000-4000-8000-00000000000c', (SELECT v::uuid FROM t_ids WHERE k = 'C'), 'app_store', 'p', 'TX-STORE-1', 14.99, 'AZN') = 'granted', 'store grant');
SELECT pg_temp.ok(public.supermama_svc_store_grant_v1('c1000000-0000-4000-8000-00000000000c', (SELECT v::uuid FROM t_ids WHERE k = 'C'), 'app_store', 'p', 'TX-STORE-1', 14.99, 'AZN') = 'duplicate', 'store grant idempotent');
SELECT pg_temp.ok(public.supermama_svc_store_grant_v1('d1000000-0000-4000-8000-00000000000d', (SELECT v::uuid FROM t_ids WHERE k = 'C'), 'app_store', 'p', 'TX-STORE-1', 14.99, 'AZN') = 'transaction_other_user', 'transaction bound to its buyer');

-- 6. Booking: one place, then waitlist; cancelling promotes the waitlist. Consent is required.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act('d1000000-0000-4000-8000-00000000000d');
SELECT pg_temp.expect_fail($$SELECT public.supermama_book_v1((SELECT v::uuid FROM t_ids WHERE k = 'K'), 'Ana', '+994501112233', NULL)$$, 'SM_CONSENT_REQUIRED');
SELECT pg_temp.expect_fail($$SELECT public.supermama_book_v1((SELECT v::uuid FROM t_ids WHERE k = 'K'), 'Ana', 'abc', 'supermama-contact-v1')$$, 'SM_PHONE_INVALID');
INSERT INTO t_ids SELECT 'B1', public.supermama_book_v1((SELECT v::uuid FROM t_ids WHERE k = 'K'), 'Ana', '+994 50 111 22 33', 'supermama-contact-v1')->>'id';
SELECT pg_temp.act('e1000000-0000-4000-8000-00000000000e');
SELECT pg_temp.ok(public.supermama_book_v1((SELECT v::uuid FROM t_ids WHERE k = 'K'), 'Digər', '+994551112233', 'supermama-contact-v1')->>'status' = 'waitlist', 'waitlist when full');
SELECT pg_temp.expect_fail($$SELECT public.supermama_booking_cancel_v1((SELECT v::uuid FROM t_ids WHERE k = 'B1'))$$, 'SM_BOOKING_NOT_FOUND');
SELECT pg_temp.act('d1000000-0000-4000-8000-00000000000d');
SELECT public.supermama_booking_cancel_v1((SELECT v::uuid FROM t_ids WHERE k = 'B1'));
SELECT pg_temp.act('e1000000-0000-4000-8000-00000000000e');
SELECT pg_temp.ok((SELECT c->'my_booking'->>'status' FROM jsonb_array_elements(public.supermama_schedule_v1(14)) c WHERE c->>'id' = (SELECT v FROM t_ids WHERE k = 'K')) = 'booked', 'waitlist promoted');

-- 7. Requests and questions reach the CRM; health opt-in respected; askers stay anonymous.
SELECT pg_temp.act('d1000000-0000-4000-8000-00000000000d');
SELECT public.supermama_request_v1('{"name":"Ana","phone":"+994501112233","consent":"supermama-contact-v1","stage_note":"Hamiləlik · 24 h.","share_stage":false}');
SELECT public.supermama_ask_v1(NULL, 'Hamiləlikdə yoqaya nə vaxt başlamaq olar?', 'supermama-question-v1');
SELECT pg_temp.act('b1000000-0000-4000-8000-00000000000b');
SELECT pg_temp.ok((SELECT l->>'stage_note' FROM jsonb_array_elements(public.supermama_crm_leads_v1(10)) l LIMIT 1) IS NULL, 'stage note only with opt-in');
SELECT pg_temp.ok(jsonb_array_length(public.supermama_crm_today_v1()->'waiting') = 1, 'request waiting');
SELECT pg_temp.ok(NOT (public.supermama_crm_questions_v1()->0 ? 'user_id'), 'asker anonymous');
SELECT pg_temp.ok(public.supermama_crm_lead_next_v1((SELECT (l->>'id')::uuid FROM jsonb_array_elements(public.supermama_crm_leads_v1(10)) l LIMIT 1))->>'stage' = 'contacted', 'one-click next step');
SELECT pg_temp.ok(NOT (public.supermama_crm_orders_v1(now() - interval '1 day', now() + interval '1 day')->'orders'->0 ? 'user_id'), 'buyers anonymous');

-- 8. Flags off again: every surface refuses on the server.
SELECT pg_temp.act('a1000000-0000-4000-8000-00000000000a');
SELECT public.supermama_admin_set_flags_v1('{"enabled":false,"booking":true,"courses":true,"purchase":true}');
SELECT pg_temp.act('d1000000-0000-4000-8000-00000000000d');
SELECT pg_temp.expect_fail($$SELECT public.supermama_schedule_v1(14)$$, 'SM_FEATURE_OFF');
SELECT pg_temp.expect_fail($$SELECT public.supermama_quote_v1((SELECT v::uuid FROM t_ids WHERE k = 'C'), NULL)$$, 'SM_FEATURE_OFF');
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT pg_temp.ok(public.supermama_svc_lesson_media_v1('d1000000-0000-4000-8000-00000000000d', (SELECT v::uuid FROM t_ids WHERE k = 'L2'))->>'reason' = 'feature_off', 'video off');
SELECT pg_temp.ok(public.supermama_svc_store_grant_v1('d1000000-0000-4000-8000-00000000000d', (SELECT v::uuid FROM t_ids WHERE k = 'C'), 'play_store', 'p', 'GPA.1', 14.99, 'AZN') = 'feature_off', 'store grant off');
SELECT pg_temp.expect_fail($$SELECT public.supermama_svc_widget_lead_v1('{"name":"Ana","phone":"+994501112233","consent":"true"}', repeat('a', 64))$$, 'SM_FEATURE_OFF');

-- 9. Widget: on with its own flag, consent required, 5 per hour per hashed IP.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act('a1000000-0000-4000-8000-00000000000a');
SELECT public.supermama_admin_set_flags_v1('{"enabled":true,"website_widget":true}');
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT pg_temp.ok((public.supermama_svc_widget_config_v1()->>'enabled')::boolean, 'widget on');
SELECT pg_temp.expect_fail($$SELECT public.supermama_svc_widget_lead_v1('{"name":"Ana","phone":"+994501112233"}', repeat('b', 64))$$, 'SM_CONSENT_REQUIRED');
SELECT public.supermama_svc_widget_lead_v1('{"name":"Ana","phone":"+994501112233","consent":"true"}', repeat('b', 64)) FROM generate_series(1, 5);
SELECT pg_temp.expect_fail($$SELECT public.supermama_svc_widget_lead_v1('{"name":"Ana","phone":"+994501112233","consent":"true"}', repeat('b', 64))$$, 'SM_RATE_LIMIT');

RESET ROLE;
DO $$ BEGIN RAISE NOTICE 'SUPERMAMA_OK'; END $$;
ROLLBACK;
