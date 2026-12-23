-- Retention from our own database (founders' question 2026-12-12: "what is our D30 retention?").
--
-- Why a new table: no existing relation keeps one row per user per active day.
--   * analytics_events is opt-in (Məxfilik → Razılıq, default off), so it covers only consenting users.
--   * app_client_seen keeps a single row per user and overwrites last_seen (no history).
--   * feature tables (flow_daily_logs, baby_logs, ai_chat_messages, ...) only show people who used that feature.
--
-- Relations / functions:
--   user_activity_days               (user_id, day) primary key; day = Asia/Baku calendar day (the admin reports'
--                                    day boundary). Two writers, both idempotent (ON CONFLICT DO NOTHING):
--                                      1) the app on open / resume (src/components/ActivitySession.tsx): the client
--                                         sends only its own user_id; RLS allows its own id and today's day only;
--                                      2) a trigger on app_client_seen: every native build since March 2026 polls
--                                         get_public_app_setting('force_update') while open, which already records
--                                         app_client_seen at most hourly per user. This covers older native builds
--                                         that do not have ActivitySession yet. app_client_seen_touch_v1 is unchanged.
--                                    Admins read (RLS); no other data is stored (no device, version, IP or event).
--   admin_retention_cohorts_v1(int)  admin-only (has_role admin, same check as admin_premium_funnel_v1): weekly
--                                    signup cohorts (profiles.created_at, Asia/Baku, ISO weeks starting Monday) with
--                                    cohort size, D1 / D7 / D30 and the W1..W8 curve. Admin accounts (user_roles or
--                                    profiles.role 'admin') and the "Anacan AI" bot profile are excluded.
--
-- Definitions (docs/analytics/retention.sql runs the same queries by hand):
--   Dn retained   = active on exactly signup_day + n (classic day-n retention, as Firebase / AppsFlyer report it).
--   Wk retained   = active on any day in [signup_day + 7k, signup_day + 7k + 6].
--   eligible      = users whose day n (or whole week k) is before today, so an open day never lowers a rate.
--   tracked       = the cohort started on or after the first recorded activity day; older cohorts are incomplete.
--
-- CDC + writer guard for the new relation (.cdc.json next to this file); app_client_seen is already guarded.
-- Apply with /home/anacan-runner/run-sql.py on anacan-gcp-candidate. Not applied by the author of this migration.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';

DO $$
BEGIN
  IF to_regclass('_anacan_gcp_migration.guarded_relations') IS NULL THEN RAISE EXCEPTION 'USER_ACTIVITY_GUARD_CATALOG_MISSING'; END IF;
  IF to_regclass('public.app_client_seen') IS NULL THEN RAISE EXCEPTION 'USER_ACTIVITY_CLIENT_SEEN_MISSING'; END IF;
  IF (SELECT count(*) FROM _anacan_gcp_migration.guarded_relations WHERE schema_name = 'public' AND table_name = 'app_client_seen') <> 1 THEN
    RAISE EXCEPTION 'USER_ACTIVITY_CLIENT_SEEN_GUARD_MISSING';
  END IF;
END $$;

-- ───────────── relation ─────────────
CREATE TABLE IF NOT EXISTS public.user_activity_days (
  user_id uuid NOT NULL,
  day date NOT NULL DEFAULT ((now() AT TIME ZONE 'Asia/Baku')::date),
  PRIMARY KEY (user_id, day)
);
-- min(day) for "tracked since", day ranges for the nightly export.
CREATE INDEX IF NOT EXISTS user_activity_days_day_idx ON public.user_activity_days (day);

ALTER TABLE public.user_activity_days ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_activity_days FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.user_activity_days TO authenticated;
GRANT ALL ON public.user_activity_days TO service_role;

-- The app inserts its own row for today only (it sends user_id; the day comes from the column default).
DROP POLICY IF EXISTS user_activity_days_insert_own_today ON public.user_activity_days;
CREATE POLICY user_activity_days_insert_own_today ON public.user_activity_days
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid() AND day = (now() AT TIME ZONE 'Asia/Baku')::date);

-- Admins read (reports run through admin_retention_cohorts_v1; this allows ad-hoc admin reads too).
DROP POLICY IF EXISTS user_activity_days_admin_read ON public.user_activity_days;
CREATE POLICY user_activity_days_admin_read ON public.user_activity_days
  FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(), 'admin'::public.app_role));

-- ───────────── writer 2: native heartbeat already recorded in app_client_seen ─────────────
CREATE OR REPLACE FUNCTION public._user_activity_from_client_seen()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  INSERT INTO public.user_activity_days (user_id, day)
  VALUES (NEW.user_id, (NEW.last_seen AT TIME ZONE 'Asia/Baku')::date)
  ON CONFLICT DO NOTHING;
  RETURN NULL;
EXCEPTION WHEN others THEN
  -- Never break the version heartbeat (app_client_seen_touch_v1 is itself non-raising).
  RAISE WARNING '_user_activity_from_client_seen: %', SQLERRM;
  RETURN NULL;
END $$;
REVOKE ALL ON FUNCTION public._user_activity_from_client_seen() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS user_activity_from_client_seen ON public.app_client_seen;
CREATE TRIGGER user_activity_from_client_seen
  AFTER INSERT OR UPDATE OF last_seen ON public.app_client_seen
  FOR EACH ROW EXECUTE FUNCTION public._user_activity_from_client_seen();

-- ───────────── admin report ─────────────
CREATE OR REPLACE FUNCTION public.admin_retention_cohorts_v1(p_weeks integer DEFAULT 12)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  n_weeks integer := greatest(1, least(coalesce(p_weeks, 12), 52));
  v_today date := (now() AT TIME ZONE 'Asia/Baku')::date;
  v_last date := v_today - 1;  -- last complete day
  v_first_week date := date_trunc('week', v_today::timestamp)::date - 7 * (n_weeks - 1);
  v_since date;
  v_excluded bigint;
  v_cohorts jsonb;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_role(auth.uid(), 'admin'::public.app_role) THEN
    RAISE EXCEPTION 'admin_required' USING ERRCODE = '42501';
  END IF;

  SELECT min(a.day) INTO v_since FROM public.user_activity_days a;

  WITH signups AS (
    SELECT p.user_id, (p.created_at AT TIME ZONE 'Asia/Baku')::date AS signup_day,
           (p.role = 'admin'::public.app_role
            OR EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = p.user_id AND ur.role = 'admin'::public.app_role)
            OR lower(regexp_replace(coalesce(p.name, ''), '[^A-Za-z]', '', 'g')) = 'anacanai') AS internal
    FROM public.profiles p
    WHERE p.created_at >= (v_first_week::timestamp AT TIME ZONE 'Asia/Baku')
      AND p.created_at < ((v_today + 1)::timestamp AT TIME ZONE 'Asia/Baku')
  ),
  cohort AS (
    SELECT s.user_id, s.signup_day, date_trunc('week', s.signup_day::timestamp)::date AS cohort_week
    FROM signups s WHERE NOT s.internal
  ),
  per_user AS (
    SELECT c.*,
      EXISTS (SELECT 1 FROM public.user_activity_days a WHERE a.user_id = c.user_id AND a.day = c.signup_day + 1) AS d1,
      EXISTS (SELECT 1 FROM public.user_activity_days a WHERE a.user_id = c.user_id AND a.day = c.signup_day + 7) AS d7,
      EXISTS (SELECT 1 FROM public.user_activity_days a WHERE a.user_id = c.user_id AND a.day = c.signup_day + 30) AS d30
    FROM cohort c
  ),
  agg AS (
    SELECT u.cohort_week, count(*) AS users,
      count(*) FILTER (WHERE u.signup_day + 1 <= v_last) AS d1_eligible,
      count(*) FILTER (WHERE u.signup_day + 1 <= v_last AND u.d1) AS d1_retained,
      count(*) FILTER (WHERE u.signup_day + 7 <= v_last) AS d7_eligible,
      count(*) FILTER (WHERE u.signup_day + 7 <= v_last AND u.d7) AS d7_retained,
      count(*) FILTER (WHERE u.signup_day + 30 <= v_last) AS d30_eligible,
      count(*) FILTER (WHERE u.signup_day + 30 <= v_last AND u.d30) AS d30_retained
    FROM per_user u GROUP BY u.cohort_week
  ),
  curve AS (
    SELECT u.cohort_week, k.k,
      count(*) FILTER (WHERE u.signup_day + 7 * k.k + 6 <= v_last) AS eligible,
      count(*) FILTER (WHERE u.signup_day + 7 * k.k + 6 <= v_last AND EXISTS (
        SELECT 1 FROM public.user_activity_days a
        WHERE a.user_id = u.user_id AND a.day BETWEEN u.signup_day + 7 * k.k AND u.signup_day + 7 * k.k + 6)) AS retained
    FROM per_user u CROSS JOIN generate_series(1, 8) AS k(k)
    GROUP BY u.cohort_week, k.k
  )
  SELECT coalesce(jsonb_agg(jsonb_build_object(
      'week', a.cohort_week,
      'users', a.users,
      'tracked', v_since IS NOT NULL AND a.cohort_week >= v_since,
      'd1', jsonb_build_object('eligible', a.d1_eligible, 'retained', a.d1_retained),
      'd7', jsonb_build_object('eligible', a.d7_eligible, 'retained', a.d7_retained),
      'd30', jsonb_build_object('eligible', a.d30_eligible, 'retained', a.d30_retained),
      'curve', (SELECT jsonb_agg(jsonb_build_object('week', c.k, 'eligible', c.eligible, 'retained', c.retained) ORDER BY c.k)
                FROM curve c WHERE c.cohort_week = a.cohort_week)
    ) ORDER BY a.cohort_week DESC), '[]'::jsonb)
  INTO v_cohorts
  FROM agg a;

  SELECT count(*) INTO v_excluded
  FROM public.profiles p
  WHERE p.created_at >= (v_first_week::timestamp AT TIME ZONE 'Asia/Baku')
    AND p.created_at < ((v_today + 1)::timestamp AT TIME ZONE 'Asia/Baku')
    AND (p.role = 'admin'::public.app_role
         OR EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = p.user_id AND ur.role = 'admin'::public.app_role)
         OR lower(regexp_replace(coalesce(p.name, ''), '[^A-Za-z]', '', 'g')) = 'anacanai');

  RETURN jsonb_build_object(
    'schema', 'anacan-admin-retention-v1',
    'generatedAt', now(),
    'timezone', 'Asia/Baku',
    'today', v_today,
    'lastCompleteDay', v_last,
    'firstWeek', v_first_week,
    'weeks', n_weeks,
    'trackingSince', v_since,
    'excludedInternal', v_excluded,
    'cohorts', v_cohorts);
END $$;
REVOKE ALL ON FUNCTION public.admin_retention_cohorts_v1(integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_retention_cohorts_v1(integer) TO authenticated, service_role;

-- ───────────── ownership ─────────────
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'pgadmin') THEN
    EXECUTE 'ALTER TABLE public.user_activity_days OWNER TO pgadmin';
    EXECUTE 'ALTER FUNCTION public._user_activity_from_client_seen() OWNER TO pgadmin';
    EXECUTE 'ALTER FUNCTION public.admin_retention_cohorts_v1(integer) OWNER TO pgadmin';
  END IF;
END $$;

-- ───────────── CDC / writer guard for the new relation ─────────────
INSERT INTO _anacan_gcp_migration.guarded_relations (schema_name, table_name, primary_key)
VALUES ('public', 'user_activity_days', ARRAY['user_id', 'day'])
ON CONFLICT DO NOTHING;

DO $$
BEGIN
  DROP TRIGGER IF EXISTS anacan_gcp_writer_guard ON public.user_activity_days;
  DROP TRIGGER IF EXISTS anacan_gcp_change ON public.user_activity_days;
  DROP TRIGGER IF EXISTS anacan_gcp_truncate ON public.user_activity_days;
  CREATE TRIGGER anacan_gcp_writer_guard BEFORE INSERT OR DELETE OR UPDATE OR TRUNCATE ON public.user_activity_days FOR EACH STATEMENT EXECUTE FUNCTION _anacan_gcp_migration.guard_write();
  CREATE TRIGGER anacan_gcp_change AFTER INSERT OR DELETE OR UPDATE ON public.user_activity_days FOR EACH ROW EXECUTE FUNCTION _anacan_gcp_migration.capture_change();
  CREATE TRIGGER anacan_gcp_truncate AFTER TRUNCATE ON public.user_activity_days FOR EACH STATEMENT EXECUTE FUNCTION _anacan_gcp_migration.capture_change();
  IF (SELECT count(*) FROM _anacan_gcp_migration.guarded_relations WHERE schema_name = 'public' AND table_name = 'user_activity_days') <> 1
     OR (SELECT count(*) FROM pg_trigger tg JOIN pg_class c ON c.oid = tg.tgrelid JOIN pg_namespace n ON n.oid = c.relnamespace
         WHERE n.nspname = 'public' AND c.relname = 'user_activity_days'
           AND tg.tgname IN ('anacan_gcp_writer_guard', 'anacan_gcp_change', 'anacan_gcp_truncate')) <> 3 THEN
    RAISE EXCEPTION 'USER_ACTIVITY_GUARD_ENROLLMENT_INCOMPLETE';
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
