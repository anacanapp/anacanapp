-- Checks for 20261213170000_supermama_notify.sql: an answer, a waitlist place, a cancelled class and a new request
-- each queue one in-app row + one outbox row for the right person; push_enabled = false skips only the push;
-- clients cannot read the outbox; the sender claims and closes rows. Runs in one transaction and rolls back:
--   psql -v ON_ERROR_STOP=1 -f supabase/tests/supermama_notify.sql      (ends with SUPERMAMA_NOTIFY_OK)
BEGIN;
CREATE TEMP TABLE t_ids (k text PRIMARY KEY, v text);
GRANT ALL ON t_ids TO authenticated, anon, service_role;
INSERT INTO auth.users (id, email) VALUES
  ('a2000000-0000-4000-8000-00000000000a', 'qa-smn-admin@example.test'),
  ('b2000000-0000-4000-8000-00000000000b', 'qa-smn-owner@example.test'),
  ('c2000000-0000-4000-8000-00000000000c', 'qa-smn-trainer@example.test'),
  ('d2000000-0000-4000-8000-00000000000d', 'qa-smn-mum1@example.test'),
  ('e2000000-0000-4000-8000-00000000000e', 'qa-smn-mum2@example.test');
INSERT INTO public.user_roles (user_id, role) VALUES ('a2000000-0000-4000-8000-00000000000a', 'admin');
-- mum2 reads Russian and has pushes switched off.
INSERT INTO public.user_preferences (user_id, language, push_enabled) VALUES ('e2000000-0000-4000-8000-00000000000e', 'ru', false)
  ON CONFLICT (user_id) DO UPDATE SET language = 'ru', push_enabled = false;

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
CREATE OR REPLACE FUNCTION pg_temp.queued(u text, k text) RETURNS integer LANGUAGE sql AS $$
  SELECT count(*)::integer FROM public.supermama_notify_outbox WHERE user_id = u::uuid AND kind = k
$$;
CREATE OR REPLACE FUNCTION pg_temp.inapp(u text, k text) RETURNS integer LANGUAGE sql AS $$
  SELECT count(*)::integer FROM public.notifications WHERE user_id = u::uuid AND notification_type = 'supermama' AND action_type = k
$$;
GRANT EXECUTE ON FUNCTION pg_temp.act(text), pg_temp.expect_fail(text, text), pg_temp.ok(boolean, text) TO authenticated, anon, service_role;

INSERT INTO public.supermama_classes (partner_id, title, starts_at, capacity)
  VALUES (public._sm_partner_id(), 'QA notify yoqa', now() + interval '2 days', 1);
INSERT INTO t_ids SELECT 'K', id::text FROM public.supermama_classes WHERE title = 'QA notify yoqa';

SET LOCAL ROLE authenticated;
SELECT pg_temp.act('a2000000-0000-4000-8000-00000000000a');
SELECT public.supermama_admin_set_staff_v1('qa-smn-owner@example.test', 'owner', true);
SELECT public.supermama_admin_set_staff_v1('qa-smn-trainer@example.test', 'trainer', true);
SELECT public.supermama_admin_set_flags_v1('{"enabled":true,"booking":true,"requests":true,"ask_expert":true}');

-- Clients cannot read the outbox or call the sender functions.
SELECT pg_temp.act('d2000000-0000-4000-8000-00000000000d');
SELECT pg_temp.expect_fail($$SELECT * FROM public.supermama_notify_outbox$$, 'permission denied');
SELECT pg_temp.expect_fail($$SELECT public.supermama_svc_notify_due_v1(10)$$, 'permission denied');

-- 1. A new request from the app: the owner is told, the trainer is not, the mother is not.
SELECT public.supermama_request_v1('{"name":"QA Ana","phone":"+994501112233","consent":"supermama-contact-v1"}');
RESET ROLE;
SELECT pg_temp.ok(pg_temp.queued('b2000000-0000-4000-8000-00000000000b', 'sm_new_lead') = 1, 'owner queued for new lead');
SELECT pg_temp.ok(pg_temp.inapp('b2000000-0000-4000-8000-00000000000b', 'sm_new_lead') = 1, 'owner in-app row');
SELECT pg_temp.ok(pg_temp.queued('c2000000-0000-4000-8000-00000000000c', 'sm_new_lead') = 0, 'trainer not told');
SELECT pg_temp.ok(NOT EXISTS (SELECT 1 FROM public.supermama_notify_outbox WHERE body LIKE '%QA Ana%' OR body LIKE '%501112233%'), 'no name or phone in text');

-- 2. Waitlist: mum1 books the only place, mum2 waits; mum1 cancels, mum2 gets the place and is told (in-app only).
SET LOCAL ROLE authenticated;
SELECT pg_temp.act('d2000000-0000-4000-8000-00000000000d');
INSERT INTO t_ids SELECT 'B1', public.supermama_book_v1((SELECT v::uuid FROM t_ids WHERE k = 'K'), 'QA Bir', '+994501110001', 'supermama-contact-v1')->>'id';
SELECT pg_temp.act('e2000000-0000-4000-8000-00000000000e');
SELECT pg_temp.ok(public.supermama_book_v1((SELECT v::uuid FROM t_ids WHERE k = 'K'), 'QA Iki', '+994501110002', 'supermama-contact-v1')->>'status' = 'waitlist', 'mum2 waits');
SELECT pg_temp.act('d2000000-0000-4000-8000-00000000000d');
SELECT public.supermama_booking_cancel_v1((SELECT v::uuid FROM t_ids WHERE k = 'B1'));
RESET ROLE;
SELECT pg_temp.ok(pg_temp.queued('e2000000-0000-4000-8000-00000000000e', 'sm_waitlist_booked') = 1, 'mum2 queued for place');
SELECT pg_temp.ok(pg_temp.inapp('e2000000-0000-4000-8000-00000000000e', 'sm_waitlist_booked') = 1, 'mum2 in-app row');
SELECT pg_temp.ok((SELECT NOT push AND title LIKE 'Supermama: для вас%' FROM public.supermama_notify_outbox
  WHERE user_id = 'e2000000-0000-4000-8000-00000000000e' AND kind = 'sm_waitlist_booked'), 'push off + russian text');
SELECT pg_temp.ok(pg_temp.queued('d2000000-0000-4000-8000-00000000000d', 'sm_waitlist_booked') = 0, 'mum1 not told');

-- 3. An expert answers mum1: one notification, a second save does not repeat it.
SET LOCAL ROLE authenticated;
SELECT pg_temp.act('d2000000-0000-4000-8000-00000000000d');
INSERT INTO t_ids SELECT 'Q', public.supermama_ask_v1(NULL, 'QA sualı: yoqa nə vaxt başlamaq olar?', 'supermama-question-v1')->>'id';
SELECT pg_temp.act('c2000000-0000-4000-8000-00000000000c');
SELECT public.supermama_crm_question_answer_v1((SELECT v::uuid FROM t_ids WHERE k = 'Q'), 'QA cavabı: həkiminizlə danışın.', 'answered');
SELECT public.supermama_crm_question_answer_v1((SELECT v::uuid FROM t_ids WHERE k = 'Q'), 'QA cavabı 2.', 'answered');
RESET ROLE;
SELECT pg_temp.ok(pg_temp.queued('d2000000-0000-4000-8000-00000000000d', 'sm_answer') = 1, 'mum1 queued once for answer');
SELECT pg_temp.ok(pg_temp.inapp('d2000000-0000-4000-8000-00000000000d', 'sm_answer') = 1, 'mum1 one in-app row');
SELECT pg_temp.ok((SELECT title = 'Supermama: sualınıza cavab gəldi' AND body NOT LIKE '%QA%' FROM public.supermama_notify_outbox
  WHERE user_id = 'd2000000-0000-4000-8000-00000000000d' AND kind = 'sm_answer'), 'azerbaijani text, no answer text');

-- 4. The owner cancels the class: mum2 (booked) is told, mum1 (cancelled) is not.
SET LOCAL ROLE authenticated;
SELECT pg_temp.act('b2000000-0000-4000-8000-00000000000b');
SELECT public.supermama_crm_class_delete_v1((SELECT v::uuid FROM t_ids WHERE k = 'K'));
RESET ROLE;
SELECT pg_temp.ok(pg_temp.queued('e2000000-0000-4000-8000-00000000000e', 'sm_class_cancelled') = 1, 'mum2 told of cancel');
SELECT pg_temp.ok(pg_temp.queued('d2000000-0000-4000-8000-00000000000d', 'sm_class_cancelled') = 0, 'mum1 not told of cancel');

-- 5. Sender: push=false rows are closed without a claim; the rest are claimed once, then closed.
SET LOCAL ROLE service_role;
SELECT pg_temp.ok((SELECT count(*) FROM jsonb_array_elements(public.supermama_svc_notify_due_v1(50)) d
  WHERE d->>'user_id' = 'e2000000-0000-4000-8000-00000000000e') = 0, 'push off never claimed');
SELECT pg_temp.ok(jsonb_array_length(public.supermama_svc_notify_due_v1(50)) = 0, 'claimed rows wait 2 minutes');
RESET ROLE;
SELECT pg_temp.ok((SELECT count(*) FROM public.supermama_notify_outbox WHERE user_id IN ('b2000000-0000-4000-8000-00000000000b', 'd2000000-0000-4000-8000-00000000000d')
  AND attempts = 1 AND claimed_at IS NOT NULL) = 2, 'two rows claimed');
SET LOCAL ROLE service_role;
SELECT public.supermama_svc_notify_done_v1(id, 1) FROM public.supermama_notify_outbox WHERE user_id = 'b2000000-0000-4000-8000-00000000000b';
SELECT public.supermama_svc_notify_retry_v1(id) FROM public.supermama_notify_outbox WHERE user_id = 'd2000000-0000-4000-8000-00000000000d';
SELECT pg_temp.ok(jsonb_array_length(public.supermama_svc_notify_due_v1(50)) = 1, 'released row comes back once');
RESET ROLE;
SELECT pg_temp.ok((SELECT sent_at IS NOT NULL AND delivered = 1 FROM public.supermama_notify_outbox WHERE user_id = 'b2000000-0000-4000-8000-00000000000b'), 'owner row closed');

DO $$ BEGIN RAISE NOTICE 'SUPERMAMA_NOTIFY_OK'; END $$;
ROLLBACK;
