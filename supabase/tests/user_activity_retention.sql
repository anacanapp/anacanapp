-- user_activity_days (RLS, native heartbeat trigger) and admin_retention_cohorts_v1 (cohorts, D1/D7/D30, W1..W8,
-- admin/bot exclusion, admin-only). Runs in one transaction and rolls back. Prints USER_ACTIVITY_RETENTION_OK.
-- Counts are compared as deltas against a report taken before the fixture, so live rows do not affect the result.
BEGIN;
SET LOCAL client_min_messages = warning;

DO $$
DECLARE
  u_admin uuid := 'b0000000-0000-4000-8000-0000000000a0';
  u_kept uuid := 'b0000000-0000-4000-8000-0000000000a1';   -- active on day 1, 7 and 30
  u_lost uuid := 'b0000000-0000-4000-8000-0000000000a2';   -- active on day 2 only
  u_bot uuid := 'b0000000-0000-4000-8000-0000000000a3';    -- "Anacan AI" bot profile, excluded
  u_today uuid := 'b0000000-0000-4000-8000-0000000000a4';  -- signed up today: no day is eligible yet
  today date := (now() AT TIME ZONE 'Asia/Baku')::date;
  signup date := (now() AT TIME ZONE 'Asia/Baku')::date - 40;
  signup_at timestamptz := ((now() AT TIME ZONE 'Asia/Baku')::date - 40 + time '12:00')::timestamp AT TIME ZONE 'Asia/Baku';
  week text := to_char(date_trunc('week', ((now() AT TIME ZONE 'Asia/Baku')::date - 40)::timestamp), 'YYYY-MM-DD');
  before jsonb; after jsonb; c0 jsonb; c1 jsonb; r jsonb; n int;
  u uuid;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (u_admin, 'ra@x.az'), (u_kept, 'rk@x.az'), (u_lost, 'rl@x.az'), (u_bot, 'rb@x.az'), (u_today, 'rt@x.az');
  INSERT INTO public.user_roles (user_id, role) VALUES (u_admin, 'admin');

  -- non-admin and anonymous callers are refused
  PERFORM set_config('request.jwt.claim.sub', u_kept::text, true);
  BEGIN PERFORM public.admin_retention_cohorts_v1(12); RAISE EXCEPTION 'T1 non-admin report';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  PERFORM set_config('request.jwt.claim.sub', '', true);
  BEGIN PERFORM public.admin_retention_cohorts_v1(12); RAISE EXCEPTION 'T2 anonymous report';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;

  PERFORM set_config('request.jwt.claim.sub', u_admin::text, true);
  -- A live database creates profiles from an auth trigger (dated now). Date them outside the report window so the
  -- first report does not count the fixture and every delta below means the same on a bare and on a live database.
  UPDATE public.profiles SET created_at = now() - interval '2 years' WHERE user_id IN (u_admin, u_kept, u_lost, u_bot, u_today);
  before := public.admin_retention_cohorts_v1(12);
  IF before->>'schema' <> 'anacan-admin-retention-v1' OR (before->>'weeks')::int <> 12 OR before->>'timezone' <> 'Asia/Baku' THEN
    RAISE EXCEPTION 'T3 report shape: %', before - 'cohorts';
  END IF;

  -- fixture: profiles 40 days ago (one cohort week), activity rows written directly
  FOREACH u IN ARRAY ARRAY[u_admin, u_kept, u_lost, u_bot] LOOP
    UPDATE public.profiles SET created_at = signup_at, name = CASE WHEN u = u_bot THEN 'Anacan AI' ELSE 'Retention test' END WHERE user_id = u;
    IF NOT FOUND THEN
      INSERT INTO public.profiles (user_id, name, created_at) VALUES (u, CASE WHEN u = u_bot THEN 'Anacan AI' ELSE 'Retention test' END, signup_at);
    END IF;
  END LOOP;
  UPDATE public.profiles SET created_at = now(), name = 'Retention test' WHERE user_id = u_today;
  IF NOT FOUND THEN INSERT INTO public.profiles (user_id, name, created_at) VALUES (u_today, 'Retention test', now()); END IF;
  INSERT INTO public.user_activity_days (user_id, day) VALUES
    (u_kept, signup + 1), (u_kept, signup + 7), (u_kept, signup + 30),
    (u_lost, signup + 2),
    (u_bot, signup + 1), (u_bot, signup + 7), (u_admin, signup + 1), (u_admin, signup + 30)
  ON CONFLICT DO NOTHING;

  after := public.admin_retention_cohorts_v1(12);
  SELECT coalesce(e, '{}'::jsonb) INTO c0 FROM (SELECT (SELECT x FROM jsonb_array_elements(before->'cohorts') x WHERE x->>'week' = week) e) s;
  SELECT x INTO c1 FROM jsonb_array_elements(after->'cohorts') x WHERE x->>'week' = week;
  IF c1 IS NULL THEN RAISE EXCEPTION 'T4 cohort % missing', week; END IF;
  -- two real users (admin and bot excluded)
  IF (c1->>'users')::int - coalesce((c0->>'users')::int, 0) <> 2 THEN RAISE EXCEPTION 'T5 cohort size: % vs %', c1, c0; END IF;
  IF (after->>'excludedInternal')::int - (before->>'excludedInternal')::int <> 2 THEN RAISE EXCEPTION 'T6 excluded: %', after->>'excludedInternal'; END IF;
  -- D1 / D7 / D30: both eligible (40 days ago), one retained each
  IF (c1#>>'{d1,eligible}')::int - coalesce((c0#>>'{d1,eligible}')::int, 0) <> 2
     OR (c1#>>'{d1,retained}')::int - coalesce((c0#>>'{d1,retained}')::int, 0) <> 1
     OR (c1#>>'{d7,retained}')::int - coalesce((c0#>>'{d7,retained}')::int, 0) <> 1
     OR (c1#>>'{d30,eligible}')::int - coalesce((c0#>>'{d30,eligible}')::int, 0) <> 2
     OR (c1#>>'{d30,retained}')::int - coalesce((c0#>>'{d30,retained}')::int, 0) <> 1 THEN
    RAISE EXCEPTION 'T7 day retention: % vs %', c1, c0;
  END IF;
  -- curve: W1 = days 7..13 (u_kept), W2 = 14..20 (nobody), W4 = 28..34 (u_kept), W6 = 42..48 not eligible yet
  IF jsonb_array_length(c1->'curve') <> 8
     OR (c1#>>'{curve,0,retained}')::int - coalesce((c0#>>'{curve,0,retained}')::int, 0) <> 1
     OR (c1#>>'{curve,1,retained}')::int - coalesce((c0#>>'{curve,1,retained}')::int, 0) <> 0
     OR (c1#>>'{curve,3,retained}')::int - coalesce((c0#>>'{curve,3,retained}')::int, 0) <> 1
     OR (c1#>>'{curve,3,eligible}')::int - coalesce((c0#>>'{curve,3,eligible}')::int, 0) <> 2
     OR (c1#>>'{curve,5,eligible}')::int - coalesce((c0#>>'{curve,5,eligible}')::int, 0) <> 0 THEN
    RAISE EXCEPTION 'T8 weekly curve: %', c1->'curve';
  END IF;
  -- today's signup counts in its cohort but is eligible for nothing
  SELECT x INTO c1 FROM jsonb_array_elements(after->'cohorts') x WHERE x->>'week' = to_char(date_trunc('week', today::timestamp), 'YYYY-MM-DD');
  SELECT x INTO c0 FROM jsonb_array_elements(before->'cohorts') x WHERE x->>'week' = to_char(date_trunc('week', today::timestamp), 'YYYY-MM-DD');
  IF (c1->>'users')::int - coalesce((c0->>'users')::int, 0) <> 1
     OR (c1#>>'{d1,eligible}')::int - coalesce((c0#>>'{d1,eligible}')::int, 0) <> 0 THEN
    RAISE EXCEPTION 'T9 open cohort: %', c1;
  END IF;
  IF (after->>'trackingSince')::date > signup + 1 THEN RAISE EXCEPTION 'T10 tracking since: %', after->>'trackingSince'; END IF;

  -- native heartbeat: app_client_seen insert/update records today's activity
  DELETE FROM public.user_activity_days WHERE user_id = u_lost AND day = today;
  INSERT INTO public.app_client_seen (user_id, platform) VALUES (u_lost, 'ios')
  ON CONFLICT (user_id) DO UPDATE SET last_seen = now();
  SELECT count(*) INTO n FROM public.user_activity_days WHERE user_id = u_lost AND day = today;
  IF n <> 1 THEN RAISE EXCEPTION 'T11 heartbeat trigger: %', n; END IF;
  UPDATE public.app_client_seen SET last_seen = now() WHERE user_id = u_lost;
  SELECT count(*) INTO n FROM public.user_activity_days WHERE user_id = u_lost;
  IF n <> 2 THEN RAISE EXCEPTION 'T12 heartbeat idempotent: %', n; END IF;

  -- privileges: client roles insert/select only through RLS; the report is not public
  IF has_table_privilege('anon', 'public.user_activity_days', 'INSERT') OR has_table_privilege('authenticated', 'public.user_activity_days', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.user_activity_days', 'DELETE') OR NOT has_table_privilege('authenticated', 'public.user_activity_days', 'INSERT')
     OR has_function_privilege('anon', 'public.admin_retention_cohorts_v1(integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'T13 privileges';
  END IF;
  PERFORM set_config('request.jwt.claim.sub', '', true);
END $$;

-- RLS as the app: own row for today only, idempotent, no reads for non-admins.
SELECT set_config('request.jwt.claim.sub', 'b0000000-0000-4000-8000-0000000000a1', true);
SELECT set_config('request.jwt.claims', json_build_object('sub', 'b0000000-0000-4000-8000-0000000000a1', 'role', 'authenticated')::text, true);
SET LOCAL ROLE authenticated;
DO $$
DECLARE n int;
BEGIN
  INSERT INTO public.user_activity_days (user_id) VALUES ('b0000000-0000-4000-8000-0000000000a1') ON CONFLICT DO NOTHING;
  INSERT INTO public.user_activity_days (user_id) VALUES ('b0000000-0000-4000-8000-0000000000a1') ON CONFLICT DO NOTHING;
  BEGIN
    INSERT INTO public.user_activity_days (user_id) VALUES ('b0000000-0000-4000-8000-0000000000a2');
    RAISE EXCEPTION 'T14 other user row';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN
    INSERT INTO public.user_activity_days (user_id, day) VALUES ('b0000000-0000-4000-8000-0000000000a1', (now() AT TIME ZONE 'Asia/Baku')::date - 3);
    RAISE EXCEPTION 'T15 backdated row';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  SELECT count(*) INTO n FROM public.user_activity_days;
  IF n <> 0 THEN RAISE EXCEPTION 'T16 non-admin read: %', n; END IF;
END $$;
RESET ROLE;

DO $$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM public.user_activity_days
  WHERE user_id = 'b0000000-0000-4000-8000-0000000000a1' AND day = (now() AT TIME ZONE 'Asia/Baku')::date;
  IF n <> 1 THEN RAISE EXCEPTION 'T17 app row: %', n; END IF;
  RAISE WARNING 'USER_ACTIVITY_RETENTION_OK';
END $$;

ROLLBACK;
