-- Supermama notifications (2026-12-13). Until now nobody was told when something changed:
--   to the mother:  sm_answer            an expert answered her question (or closed it with "see your doctor")
--                   sm_waitlist_booked   a waitlist place became a booked place
--                   sm_class_cancelled   a class she booked (or waited for) was cancelled
--   to the studio:  sm_new_lead          a new request came from the app or the website form (owner + manager accounts)
--
-- Triggers on the Supermama tables write, in the same transaction as the change:
--   * an in-app row in public.notifications (the bell list), so nothing is lost if a push fails;
--   * a row in public.supermama_notify_outbox, which the functions drain to FCM (supermama-notify.ts):
--       supermama-crm {action:'notify_flush'}   right after a CRM / app action (any signed-in caller; it only sends
--                                                what the database queued)
--       supermama-widget                        right after a website request
--       web-premium-renew {"mode":"nudge"}      the existing 15-minute timer, as the safety net
-- Texts carry no names, phone numbers or question text (a lock screen is not private). Mothers get az / ru / en / tr
-- from user_preferences.language (az otherwise); staff texts are Azerbaijani. push_enabled = false keeps the in-app row
-- and skips the push. Each (kind, ref, user) is queued once.
--
-- Apply with /home/anacan-runner/run-sql.py on anacan-gcp-candidate, then supabase/tests/supermama_notify.sql (rolls back).
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';

DO $$
BEGIN
  IF to_regclass('_anacan_gcp_migration.guarded_relations') IS NULL THEN RAISE EXCEPTION 'SM_NOTIFY_GUARD_CATALOG_MISSING'; END IF;
  IF to_regclass('public.supermama_questions') IS NULL THEN RAISE EXCEPTION 'SM_NOTIFY_SUPERMAMA_MISSING'; END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.supermama_notify_outbox (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  kind text NOT NULL CHECK (kind IN ('sm_answer', 'sm_waitlist_booked', 'sm_class_cancelled', 'sm_new_lead')),
  ref_id uuid NOT NULL,
  title text NOT NULL CHECK (length(title) BETWEEN 1 AND 120),
  body text NOT NULL CHECK (length(body) BETWEEN 1 AND 300),
  deeplink text CHECK (deeplink IS NULL OR deeplink ~ '^(anacan://|https://)[A-Za-z0-9/_?=&.%#-]{1,180}$'),
  push boolean NOT NULL DEFAULT true,
  attempts integer NOT NULL DEFAULT 0,
  claimed_at timestamptz,
  sent_at timestamptz,
  delivered integer,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (kind, ref_id, user_id)
);
CREATE INDEX IF NOT EXISTS supermama_notify_outbox_due_idx ON public.supermama_notify_outbox (created_at) WHERE sent_at IS NULL;

DO $$
DECLARE t text := 'supermama_notify_outbox';
BEGIN
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
  EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC, anon, authenticated', t);
  EXECUTE format('GRANT ALL ON public.%I TO service_role', t);
  INSERT INTO _anacan_gcp_migration.guarded_relations (schema_name, table_name, primary_key) VALUES ('public', t, ARRAY['id'])
  ON CONFLICT DO NOTHING;
  EXECUTE format('DROP TRIGGER IF EXISTS anacan_gcp_writer_guard ON public.%I', t);
  EXECUTE format('DROP TRIGGER IF EXISTS anacan_gcp_change ON public.%I', t);
  EXECUTE format('DROP TRIGGER IF EXISTS anacan_gcp_truncate ON public.%I', t);
  EXECUTE format('CREATE TRIGGER anacan_gcp_writer_guard BEFORE INSERT OR DELETE OR UPDATE OR TRUNCATE ON public.%I FOR EACH STATEMENT EXECUTE FUNCTION _anacan_gcp_migration.guard_write()', t);
  EXECUTE format('CREATE TRIGGER anacan_gcp_change AFTER INSERT OR DELETE OR UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION _anacan_gcp_migration.capture_change()', t);
  EXECUTE format('CREATE TRIGGER anacan_gcp_truncate AFTER TRUNCATE ON public.%I FOR EACH STATEMENT EXECUTE FUNCTION _anacan_gcp_migration.capture_change()', t);
END $$;

-- The recipient's language for the mother texts (az / ru / en / tr; anything else falls back to az).
CREATE OR REPLACE FUNCTION public._sm_notify_lang(p_user uuid)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT CASE WHEN l IN ('az', 'ru', 'en', 'tr') THEN l ELSE 'az' END
  FROM (SELECT lower(split_part(replace(coalesce((SELECT up.language FROM public.user_preferences up WHERE up.user_id = p_user), 'az'), '_', '-'), '-', 1)) AS l) x
$$;

-- Queue one notification: in-app row + outbox row, once per (kind, ref, user). Never raises into the caller's action.
CREATE OR REPLACE FUNCTION public._sm_notify(p_user uuid, p_kind text, p_ref uuid, p_title text, p_body text, p_deeplink text)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE allowed boolean;
BEGIN
  IF p_user IS NULL OR p_ref IS NULL THEN RETURN; END IF;
  SELECT coalesce(up.push_enabled, true) INTO allowed FROM public.user_preferences up WHERE up.user_id = p_user;
  INSERT INTO public.supermama_notify_outbox (user_id, kind, ref_id, title, body, deeplink, push)
  VALUES (p_user, p_kind, p_ref, left(p_title, 120), left(p_body, 300), p_deeplink, coalesce(allowed, true))
  ON CONFLICT (kind, ref_id, user_id) DO NOTHING;
  IF NOT FOUND THEN RETURN; END IF;
  INSERT INTO public.notifications (user_id, title, message, notification_type, is_read, action_type, action_data)
  VALUES (p_user, left(p_title, 120), left(p_body, 300), 'supermama', false, p_kind,
          jsonb_build_object('type', p_kind, 'refId', p_ref::text) || CASE WHEN p_deeplink IS NULL THEN '{}'::jsonb ELSE jsonb_build_object('deeplink', p_deeplink) END);
END $$;

CREATE OR REPLACE FUNCTION public._sm_class_when(p_starts timestamptz)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = pg_catalog AS $$
  SELECT to_char(p_starts AT TIME ZONE 'Asia/Baku', 'DD.MM HH24:MI')
$$;

-- An expert answered (or closed the question with "please see your doctor").
CREATE OR REPLACE FUNCTION public._sm_trg_question_notify()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE l text;
BEGIN
  IF OLD.status <> 'open' OR NEW.status NOT IN ('answered', 'declined') THEN RETURN NEW; END IF;
  l := public._sm_notify_lang(NEW.user_id);
  PERFORM public._sm_notify(NEW.user_id, 'sm_answer', NEW.id,
    CASE l WHEN 'ru' THEN 'Supermama: ответ на ваш вопрос' WHEN 'en' THEN 'Supermama: your question was answered'
           WHEN 'tr' THEN 'Supermama: sorunuz yanıtlandı' ELSE 'Supermama: sualınıza cavab gəldi' END,
    CASE l WHEN 'ru' THEN 'Специалист ответил. Нажмите, чтобы прочитать.' WHEN 'en' THEN 'An expert replied. Tap to read it.'
           WHEN 'tr' THEN 'Uzman yanıt verdi. Okumak için dokunun.' ELSE 'Mütəxəssis cavab yazdı. Oxumaq üçün toxunun.' END,
    'anacan://tool/supermama');
  RETURN NEW;
EXCEPTION WHEN others THEN
  RAISE WARNING 'sm_notify_question_failed';
  RETURN NEW;
END $$;

-- A waitlist place became a booked place (automatic promotion or set by the studio).
CREATE OR REPLACE FUNCTION public._sm_trg_booking_notify()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.supermama_classes; l text;
BEGIN
  IF NEW.user_id IS NULL OR OLD.status <> 'waitlist' OR NEW.status <> 'booked' THEN RETURN NEW; END IF;
  SELECT * INTO c FROM public.supermama_classes WHERE id = NEW.class_id;
  IF NOT FOUND OR c.status <> 'scheduled' OR c.starts_at < now() THEN RETURN NEW; END IF;
  l := public._sm_notify_lang(NEW.user_id);
  PERFORM public._sm_notify(NEW.user_id, 'sm_waitlist_booked', NEW.id,
    CASE l WHEN 'ru' THEN 'Supermama: для вас освободилось место' WHEN 'en' THEN 'Supermama: a place opened for you'
           WHEN 'tr' THEN 'Supermama: size yer açıldı' ELSE 'Supermama: sizə yer açıldı' END,
    left(c.title, 80) || ', ' || public._sm_class_when(c.starts_at) || '. ' ||
    CASE l WHEN 'ru' THEN 'Ваша запись подтверждена.' WHEN 'en' THEN 'Your place is confirmed.'
           WHEN 'tr' THEN 'Kaydınız onaylandı.' ELSE 'Yeriniz təsdiqləndi.' END,
    'anacan://tool/supermama');
  RETURN NEW;
EXCEPTION WHEN others THEN
  RAISE WARNING 'sm_notify_booking_failed';
  RETURN NEW;
END $$;

-- A scheduled class was cancelled: everyone booked or waiting with an Anacan account is told.
CREATE OR REPLACE FUNCTION public._sm_trg_class_notify()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE b record; l text;
BEGIN
  IF OLD.status <> 'scheduled' OR NEW.status <> 'cancelled' OR NEW.starts_at < now() THEN RETURN NEW; END IF;
  FOR b IN SELECT id, user_id FROM public.supermama_bookings
            WHERE class_id = NEW.id AND user_id IS NOT NULL AND status IN ('booked', 'waitlist') LOOP
    l := public._sm_notify_lang(b.user_id);
    PERFORM public._sm_notify(b.user_id, 'sm_class_cancelled', b.id,
      CASE l WHEN 'ru' THEN 'Supermama: занятие отменено' WHEN 'en' THEN 'Supermama: class cancelled'
             WHEN 'tr' THEN 'Supermama: ders iptal edildi' ELSE 'Supermama: dərs ləğv olundu' END,
      left(NEW.title, 80) || ', ' || public._sm_class_when(NEW.starts_at) || '. ' ||
      CASE l WHEN 'ru' THEN 'Выберите другое время в разделе Supermama.' WHEN 'en' THEN 'Pick another time in Supermama.'
             WHEN 'tr' THEN 'Supermama bölümünden başka bir saat seçin.' ELSE 'Supermama bölməsində başqa vaxt seçə bilərsiniz.' END,
      'anacan://tool/supermama');
  END LOOP;
  RETURN NEW;
EXCEPTION WHEN others THEN
  RAISE WARNING 'sm_notify_class_failed';
  RETURN NEW;
END $$;

-- A new request from the app or the website: owner and manager accounts are told (no name or phone in the text).
CREATE OR REPLACE FUNCTION public._sm_trg_lead_notify()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE s record;
BEGIN
  IF NEW.source NOT IN ('app', 'widget') THEN RETURN NEW; END IF;
  FOR s IN SELECT user_id FROM public.supermama_staff WHERE partner_id = NEW.partner_id AND role IN ('owner', 'manager') LOOP
    PERFORM public._sm_notify(s.user_id, 'sm_new_lead', NEW.id, 'Supermama: yeni müraciət',
      CASE NEW.source WHEN 'app' THEN 'Anacan tətbiqindən' ELSE 'Saytdakı formdan' END
        || ' yeni müraciət gəldi. super.anacan.az-da baxın.', NULL);
  END LOOP;
  RETURN NEW;
EXCEPTION WHEN others THEN
  RAISE WARNING 'sm_notify_lead_failed';
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS supermama_question_notify ON public.supermama_questions;
CREATE TRIGGER supermama_question_notify AFTER UPDATE OF status ON public.supermama_questions
  FOR EACH ROW EXECUTE FUNCTION public._sm_trg_question_notify();
DROP TRIGGER IF EXISTS supermama_booking_notify ON public.supermama_bookings;
CREATE TRIGGER supermama_booking_notify AFTER UPDATE OF status ON public.supermama_bookings
  FOR EACH ROW EXECUTE FUNCTION public._sm_trg_booking_notify();
DROP TRIGGER IF EXISTS supermama_class_notify ON public.supermama_classes;
CREATE TRIGGER supermama_class_notify AFTER UPDATE OF status ON public.supermama_classes
  FOR EACH ROW EXECUTE FUNCTION public._sm_trg_class_notify();
DROP TRIGGER IF EXISTS supermama_lead_notify ON public.supermama_leads;
CREATE TRIGGER supermama_lead_notify AFTER INSERT ON public.supermama_leads
  FOR EACH ROW EXECUTE FUNCTION public._sm_trg_lead_notify();

-- ── Service RPCs for the sender (service role only) ─────────────────────────────────────────
-- Claims up to p_limit due rows. A claim lasts 2 minutes; a row is tried at most 3 times, then left as is.
-- Rows with push = false are closed here without a send.
CREATE OR REPLACE FUNCTION public.supermama_svc_notify_due_v1(p_limit integer DEFAULT 50)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE out jsonb;
BEGIN
  UPDATE public.supermama_notify_outbox SET sent_at = now(), delivered = 0
   WHERE sent_at IS NULL AND NOT push;
  WITH due AS (
    SELECT id FROM public.supermama_notify_outbox
     WHERE sent_at IS NULL AND push AND attempts < 3 AND created_at > now() - interval '2 days'
       AND (claimed_at IS NULL OR claimed_at < now() - interval '2 minutes')
     ORDER BY created_at LIMIT greatest(1, least(coalesce(p_limit, 50), 200))
     FOR UPDATE SKIP LOCKED
  ), claimed AS (
    UPDATE public.supermama_notify_outbox o SET claimed_at = now(), attempts = o.attempts + 1
      FROM due WHERE o.id = due.id
    RETURNING o.id, o.user_id, o.kind, o.title, o.body, o.deeplink
  )
  SELECT coalesce(jsonb_agg(jsonb_build_object('id', id, 'user_id', user_id, 'kind', kind, 'title', title, 'body', body,
    'deeplink', deeplink)), '[]'::jsonb) INTO out FROM claimed;
  RETURN out;
END $$;

CREATE OR REPLACE FUNCTION public.supermama_svc_notify_done_v1(p_id uuid, p_delivered integer)
RETURNS void LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  UPDATE public.supermama_notify_outbox SET sent_at = now(), delivered = greatest(0, coalesce(p_delivered, 0)), claimed_at = NULL
   WHERE id = p_id AND sent_at IS NULL
$$;

-- Was the send uncertain (FCM down)? Release the claim so the next drain tries again (up to 3 attempts).
CREATE OR REPLACE FUNCTION public.supermama_svc_notify_retry_v1(p_id uuid)
RETURNS void LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  UPDATE public.supermama_notify_outbox SET claimed_at = NULL WHERE id = p_id AND sent_at IS NULL
$$;

-- ── Grants ─────────────────────────────────────────────────────────────────────────────────
DO $$
DECLARE f text;
BEGIN
  FOR f IN SELECT p.oid::regprocedure::text FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public' AND p.proname IN ('_sm_notify_lang', '_sm_notify', '_sm_class_when', '_sm_trg_question_notify',
              '_sm_trg_booking_notify', '_sm_trg_class_notify', '_sm_trg_lead_notify', 'supermama_svc_notify_due_v1',
              'supermama_svc_notify_done_v1', 'supermama_svc_notify_retry_v1') LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', f);
  END LOOP;
END $$;

-- ── Verification ───────────────────────────────────────────────────────────────────────────
DO $$
BEGIN
  IF (SELECT count(*) FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid
      WHERE NOT t.tgisinternal AND c.relname = 'supermama_notify_outbox'
        AND t.tgname IN ('anacan_gcp_writer_guard', 'anacan_gcp_change', 'anacan_gcp_truncate')) <> 3 THEN
    RAISE EXCEPTION 'SM_NOTIFY_GUARD_TRIGGERS_INCOMPLETE';
  END IF;
  IF (SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal AND tgname IN ('supermama_question_notify', 'supermama_booking_notify',
      'supermama_class_notify', 'supermama_lead_notify')) <> 4 THEN
    RAISE EXCEPTION 'SM_NOTIFY_TRIGGERS_MISSING';
  END IF;
  IF has_table_privilege('authenticated', 'public.supermama_notify_outbox', 'SELECT')
     OR has_function_privilege('authenticated', 'public.supermama_svc_notify_due_v1(integer)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public._sm_notify(uuid,text,uuid,text,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'SM_NOTIFY_GRANTS_TOO_WIDE';
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
