-- Retention by hand (psql), same definitions as public.admin_retention_cohorts_v1
-- (supabase/migrations/20261212120000_user_activity_days.sql). Read-only: every statement is a SELECT.
--
--   psql "$DATABASE_URL" -v weeks=12 -f docs/analytics/retention.sql
--
-- Definitions
--   signup day     profiles.created_at as an Asia/Baku calendar day; cohort = ISO week (Monday) of the signup day
--   active day     a row in public.user_activity_days (Asia/Baku day; written on app open/resume and by the
--                  native version heartbeat, see the migration header)
--   Dn retained    active on exactly signup_day + n
--   Wk retained    active on any day in [signup_day + 7k, signup_day + 7k + 6]
--   eligible       day n (or the whole week k) is before today; open days never lower a rate
--   tracked        cohort week starts on or after the first recorded activity day. Earlier cohorts had no activity
--                  tracking for part of their life and read too low: do not quote them.
--   excluded       admin accounts (user_roles / profiles.role 'admin') and the "Anacan AI" bot profile
--
-- Run as a role that can read profiles, user_roles and user_activity_days (the migration owner or an admin
-- connection). Never run this against production from a laptop without the team's usual access path.

\if :{?weeks}
\else
  \set weeks 12
\endif

-- 0) Coverage: is the activity table filling up? (rows and users per day, last 14 days)
SELECT day, count(*) AS active_users
FROM public.user_activity_days
WHERE day >= (now() AT TIME ZONE 'Asia/Baku')::date - 14
GROUP BY day ORDER BY day DESC;

-- 1) Weekly cohorts with D1 / D7 / D30 (rates are retained / eligible; NULL when nobody is eligible yet)
WITH params AS (
  SELECT (now() AT TIME ZONE 'Asia/Baku')::date AS today,
         (now() AT TIME ZONE 'Asia/Baku')::date - 1 AS last_day,
         date_trunc('week', ((now() AT TIME ZONE 'Asia/Baku')::date)::timestamp)::date - 7 * (greatest(1, least(:weeks, 52)) - 1) AS first_week,
         (SELECT min(day) FROM public.user_activity_days) AS tracking_since
),
cohort AS (
  SELECT p.user_id, (p.created_at AT TIME ZONE 'Asia/Baku')::date AS signup_day,
         date_trunc('week', ((p.created_at AT TIME ZONE 'Asia/Baku')::date)::timestamp)::date AS cohort_week
  FROM public.profiles p, params x
  WHERE p.created_at >= (x.first_week::timestamp AT TIME ZONE 'Asia/Baku')
    AND p.created_at < ((x.today + 1)::timestamp AT TIME ZONE 'Asia/Baku')
    AND p.role <> 'admin'::public.app_role
    AND NOT EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = p.user_id AND ur.role = 'admin'::public.app_role)
    AND lower(regexp_replace(coalesce(p.name, ''), '[^A-Za-z]', '', 'g')) <> 'anacanai'
),
per_user AS (
  SELECT c.*,
    EXISTS (SELECT 1 FROM public.user_activity_days a WHERE a.user_id = c.user_id AND a.day = c.signup_day + 1) AS d1,
    EXISTS (SELECT 1 FROM public.user_activity_days a WHERE a.user_id = c.user_id AND a.day = c.signup_day + 7) AS d7,
    EXISTS (SELECT 1 FROM public.user_activity_days a WHERE a.user_id = c.user_id AND a.day = c.signup_day + 30) AS d30
  FROM cohort c
)
SELECT u.cohort_week,
       x.tracking_since IS NOT NULL AND u.cohort_week >= x.tracking_since AS tracked,
       count(*) AS users,
       count(*) FILTER (WHERE u.signup_day + 1 <= x.last_day) AS d1_eligible,
       round(100.0 * count(*) FILTER (WHERE u.signup_day + 1 <= x.last_day AND u.d1)
             / nullif(count(*) FILTER (WHERE u.signup_day + 1 <= x.last_day), 0), 1) AS d1_pct,
       count(*) FILTER (WHERE u.signup_day + 7 <= x.last_day) AS d7_eligible,
       round(100.0 * count(*) FILTER (WHERE u.signup_day + 7 <= x.last_day AND u.d7)
             / nullif(count(*) FILTER (WHERE u.signup_day + 7 <= x.last_day), 0), 1) AS d7_pct,
       count(*) FILTER (WHERE u.signup_day + 30 <= x.last_day) AS d30_eligible,
       round(100.0 * count(*) FILTER (WHERE u.signup_day + 30 <= x.last_day AND u.d30)
             / nullif(count(*) FILTER (WHERE u.signup_day + 30 <= x.last_day), 0), 1) AS d30_pct
FROM per_user u, params x
GROUP BY u.cohort_week, x.tracking_since
ORDER BY u.cohort_week DESC;

-- 2) W1..W8 curve per cohort (percent of eligible users active in week k after signup)
WITH params AS (
  SELECT (now() AT TIME ZONE 'Asia/Baku')::date AS today,
         (now() AT TIME ZONE 'Asia/Baku')::date - 1 AS last_day,
         date_trunc('week', ((now() AT TIME ZONE 'Asia/Baku')::date)::timestamp)::date - 7 * (greatest(1, least(:weeks, 52)) - 1) AS first_week
),
cohort AS (
  SELECT p.user_id, (p.created_at AT TIME ZONE 'Asia/Baku')::date AS signup_day,
         date_trunc('week', ((p.created_at AT TIME ZONE 'Asia/Baku')::date)::timestamp)::date AS cohort_week
  FROM public.profiles p, params x
  WHERE p.created_at >= (x.first_week::timestamp AT TIME ZONE 'Asia/Baku')
    AND p.created_at < ((x.today + 1)::timestamp AT TIME ZONE 'Asia/Baku')
    AND p.role <> 'admin'::public.app_role
    AND NOT EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = p.user_id AND ur.role = 'admin'::public.app_role)
    AND lower(regexp_replace(coalesce(p.name, ''), '[^A-Za-z]', '', 'g')) <> 'anacanai'
),
weekly AS (
  SELECT c.cohort_week, k.k,
    count(*) FILTER (WHERE c.signup_day + 7 * k.k + 6 <= x.last_day) AS eligible,
    count(*) FILTER (WHERE c.signup_day + 7 * k.k + 6 <= x.last_day AND EXISTS (
      SELECT 1 FROM public.user_activity_days a
      WHERE a.user_id = c.user_id AND a.day BETWEEN c.signup_day + 7 * k.k AND c.signup_day + 7 * k.k + 6)) AS retained
  FROM cohort c CROSS JOIN generate_series(1, 8) AS k(k) CROSS JOIN params x
  GROUP BY c.cohort_week, k.k
)
SELECT cohort_week,
  max(round(100.0 * retained / nullif(eligible, 0), 1)) FILTER (WHERE k = 1) AS w1_pct,
  max(round(100.0 * retained / nullif(eligible, 0), 1)) FILTER (WHERE k = 2) AS w2_pct,
  max(round(100.0 * retained / nullif(eligible, 0), 1)) FILTER (WHERE k = 3) AS w3_pct,
  max(round(100.0 * retained / nullif(eligible, 0), 1)) FILTER (WHERE k = 4) AS w4_pct,
  max(round(100.0 * retained / nullif(eligible, 0), 1)) FILTER (WHERE k = 5) AS w5_pct,
  max(round(100.0 * retained / nullif(eligible, 0), 1)) FILTER (WHERE k = 6) AS w6_pct,
  max(round(100.0 * retained / nullif(eligible, 0), 1)) FILTER (WHERE k = 7) AS w7_pct,
  max(round(100.0 * retained / nullif(eligible, 0), 1)) FILTER (WHERE k = 8) AS w8_pct
FROM weekly
GROUP BY cohort_week
ORDER BY cohort_week DESC;

-- 3) Headline: D1 / D7 / D30 of the latest complete, tracked cohorts.
--    A cohort is complete for Dn when its last signup day (Sunday) + n is before today, so every member is eligible.
--    The admin Retention view shows the same numbers (src/lib/admin-retention.ts).
WITH params AS (
  SELECT (now() AT TIME ZONE 'Asia/Baku')::date - 1 AS last_day,
         (SELECT min(day) FROM public.user_activity_days) AS tracking_since
),
cohort AS (
  SELECT p.user_id, (p.created_at AT TIME ZONE 'Asia/Baku')::date AS signup_day,
         date_trunc('week', ((p.created_at AT TIME ZONE 'Asia/Baku')::date)::timestamp)::date AS cohort_week
  FROM public.profiles p, params x
  WHERE x.tracking_since IS NOT NULL
    AND p.created_at >= (date_trunc('week', x.tracking_since::timestamp) AT TIME ZONE 'Asia/Baku')
    AND p.role <> 'admin'::public.app_role
    AND NOT EXISTS (SELECT 1 FROM public.user_roles ur WHERE ur.user_id = p.user_id AND ur.role = 'admin'::public.app_role)
    AND lower(regexp_replace(coalesce(p.name, ''), '[^A-Za-z]', '', 'g')) <> 'anacanai'
),
metric AS (
  SELECT n.n, c.cohort_week, count(*) AS users,
    count(*) FILTER (WHERE EXISTS (SELECT 1 FROM public.user_activity_days a WHERE a.user_id = c.user_id AND a.day = c.signup_day + n.n)) AS retained
  FROM cohort c CROSS JOIN (VALUES (1), (7), (30)) AS n(n) CROSS JOIN params x
  WHERE c.cohort_week >= x.tracking_since AND c.cohort_week + 6 + n.n <= x.last_day
  GROUP BY n.n, c.cohort_week
)
SELECT DISTINCT ON (n) 'D' || n AS metric, cohort_week AS latest_complete_cohort, users,
       retained, round(100.0 * retained / nullif(users, 0), 1) AS pct
FROM metric
ORDER BY n, cohort_week DESC;
