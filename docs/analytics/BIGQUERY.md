# Retention in BigQuery (Firebase Analytics export)

Second, independent source for D1 / D7 / D30. The first one is our own database (`public.user_activity_days`,
admin panel > Retention, `docs/analytics/retention.sql`). Use both: they count different populations (see
"How the two numbers differ" at the end).

Placeholders: `{{NEEDED: GCP project id}}`, `{{NEEDED: Firebase Analytics property id}}`,
`{{NEEDED: BigQuery dataset region}}`. Nothing here has been run; no ids are known to this repository.

## 1. Turn on the export (one time, Firebase console)

Needs a Firebase project Owner, and the GCP project must have billing enabled (Blaze plan) for streaming export.

1. Firebase console > select the Anacan project > gear icon > **Project settings**.
2. Tab **Integrations** > **BigQuery** card > **Link**.
3. Choose the dataset region `{{NEEDED: BigQuery dataset region}}` (cannot be changed later; pick the region used by
   the rest of our GCP data [VERIFY]).
4. Under **Google Analytics**, tick the export and choose both:
   - **Daily** (one `events_YYYYMMDD` table per day, complete, written once the day is closed).
   - **Streaming** (`events_intraday_YYYYMMDD`, minutes behind, replaced by the daily table when it lands).
     Streaming is billed per GB inserted; Daily alone is enough for retention, Streaming only helps same-day checks.
5. Make sure the iOS and Android apps (and the web app if it has a Firebase Analytics stream) are all included.
6. **Link to BigQuery**. The dataset `analytics_{{NEEDED: Firebase Analytics property id}}` appears in BigQuery within
   about 24 hours. There is no backfill: the export starts on the day it is linked.
7. Optional, recommended: in BigQuery set a table expiration or a budget alert on the project
   (Billing > Budgets & alerts) so the export cannot surprise anyone.

Access: grant founders `BigQuery Data Viewer` on the dataset and `BigQuery Job User` on the project. No one needs
write access.

## 2. D1 / D7 / D30 query

Conventions are the same as the admin Retention view so the numbers are comparable:

- Day boundary: Asia/Baku.
- Cohort: the ISO week (Monday) of the user's `first_open`.
- Dn retained: had any foreground event exactly on day n after `first_open` (day 0 = first open day).
- Eligible: only users whose day n is already a complete day (`< today`), so young cohorts are not shown as 0%.
- User key: `user_pseudo_id` (one per app install).

```sql
-- BigQuery standard SQL. Replace the placeholders, then run in the BigQuery console.
DECLARE tz STRING DEFAULT 'Asia/Baku';
DECLARE today DATE DEFAULT CURRENT_DATE(tz);
DECLARE first_cohort_day DATE DEFAULT DATE_SUB(DATE_TRUNC(today, ISOWEEK), INTERVAL 12 WEEK);

WITH ev AS (
  SELECT
    user_pseudo_id,
    event_name,
    DATE(TIMESTAMP_MICROS(event_timestamp), tz) AS day
  FROM `{{NEEDED: GCP project id}}.analytics_{{NEEDED: Firebase Analytics property id}}.events_*`
  -- Daily tables only. 'intraday_...' sorts after any date string, so this range never matches the streaming tables.
  -- One extra day on each side because table dates are in the property's reporting time zone, not Asia/Baku.
  WHERE _TABLE_SUFFIX BETWEEN FORMAT_DATE('%Y%m%d', DATE_SUB(first_cohort_day, INTERVAL 1 DAY))
                          AND FORMAT_DATE('%Y%m%d', DATE_ADD(today, INTERVAL 1 DAY))
),
cohort AS (
  SELECT user_pseudo_id, MIN(day) AS first_day
  FROM ev
  WHERE event_name = 'first_open'
  GROUP BY user_pseudo_id
  HAVING MIN(day) >= first_cohort_day AND MIN(day) < today
),
active AS (
  -- Foreground activity. Background-only events would count people who never opened the app.
  SELECT DISTINCT user_pseudo_id, day
  FROM ev
  WHERE event_name NOT IN (
    'first_open', 'notification_receive', 'notification_dismiss', 'app_remove', 'app_clear_data',
    'app_update', 'os_update', 'app_exception', 'firebase_campaign'
  )
),
per_user AS (
  SELECT
    c.user_pseudo_id,
    DATE_TRUNC(c.first_day, ISOWEEK) AS cohort_week,
    c.first_day,
    LOGICAL_OR(a.day = DATE_ADD(c.first_day, INTERVAL 1 DAY))  AS d1,
    LOGICAL_OR(a.day = DATE_ADD(c.first_day, INTERVAL 7 DAY))  AS d7,
    LOGICAL_OR(a.day = DATE_ADD(c.first_day, INTERVAL 30 DAY)) AS d30
  FROM cohort c
  LEFT JOIN active a USING (user_pseudo_id)
  GROUP BY 1, 2, 3
)
SELECT
  cohort_week,
  COUNT(*) AS users,
  COUNTIF(DATE_ADD(first_day, INTERVAL 1 DAY)  < today) AS d1_eligible,
  COUNTIF(DATE_ADD(first_day, INTERVAL 1 DAY)  < today AND d1)  AS d1_retained,
  ROUND(100 * SAFE_DIVIDE(COUNTIF(DATE_ADD(first_day, INTERVAL 1 DAY) < today AND d1),
                          COUNTIF(DATE_ADD(first_day, INTERVAL 1 DAY) < today)), 1) AS d1_pct,
  COUNTIF(DATE_ADD(first_day, INTERVAL 7 DAY)  < today) AS d7_eligible,
  COUNTIF(DATE_ADD(first_day, INTERVAL 7 DAY)  < today AND d7)  AS d7_retained,
  ROUND(100 * SAFE_DIVIDE(COUNTIF(DATE_ADD(first_day, INTERVAL 7 DAY) < today AND d7),
                          COUNTIF(DATE_ADD(first_day, INTERVAL 7 DAY) < today)), 1) AS d7_pct,
  COUNTIF(DATE_ADD(first_day, INTERVAL 30 DAY) < today) AS d30_eligible,
  COUNTIF(DATE_ADD(first_day, INTERVAL 30 DAY) < today AND d30) AS d30_retained,
  ROUND(100 * SAFE_DIVIDE(COUNTIF(DATE_ADD(first_day, INTERVAL 30 DAY) < today AND d30),
                          COUNTIF(DATE_ADD(first_day, INTERVAL 30 DAY) < today)), 1) AS d30_pct
FROM per_user
GROUP BY cohort_week
ORDER BY cohort_week DESC;
```

Notes:

- D30 needs at least 31 days of export, so the first D30 numbers appear about five weeks after linking. For 12 weekly
  cohorts with D30, change `INTERVAL 12 WEEK` and wait accordingly; the query cost grows with the date range.
- Split by platform: add `platform` (`IOS`, `ANDROID`, `WEB`) to `ev`, `cohort` and the final `GROUP BY`.
- Signed-in users only: `user_id` is set by `setUserId` after login. Replace `user_pseudo_id` with `user_id` and add
  `WHERE user_id IS NOT NULL`; the cohort start is then the first event with that `user_id`, not `first_open`.
- Headline (latest complete cohort): the newest `cohort_week` whose `dN_eligible = users`.
- Cost check: run with the console's dry run first; a 120 day range on a small app is usually well under 1 GB.

## 3. Optional: nightly Postgres to BigQuery copy of `user_activity_days`

Only if founders want both sources side by side in one place. Not built; plan only.

1. Dataset `{{NEEDED: GCP project id}}.anacan_ops` in region `{{NEEDED: BigQuery dataset region}}`, table
   `user_activity_days (user_key STRING, day DATE, signup_day DATE)`, partitioned by `day`.
2. Do not export raw user ids. Export `user_key = encode(hmac(user_id::text, <secret>, 'sha256'), 'hex')`, with the
   secret held in Secret Manager, never in Git or logs. Admin and bot accounts are excluded at export time with the
   same rules as `admin_retention_cohorts_v1`.
3. A nightly job on the existing runner (after 00:30 Asia/Baku) runs
   `\copy (SELECT ... FROM public.user_activity_days WHERE day = (now() AT TIME ZONE 'Asia/Baku')::date - 1) TO STDOUT CSV`
   and `bq load --source_format=CSV --replace 'anacan_ops.user_activity_days$YYYYMMDD' ...` into that day's partition.
   Replacing one partition per run makes reruns safe. Read-only database role; service account with
   `BigQuery Data Editor` on that dataset only.
4. The table is new data flowing to Google, so it follows the repository rule for Google relations: CDC / writer guard
   review and the privacy owner's sign-off before it is switched on. [NEEDED]
5. Deleting an account removes its `user_activity_days` rows in Postgres (`delete-user-account`); the nightly
   partition replace does not reach older partitions, so add a weekly job that rewrites the whole table or deletes
   the hashed keys of deleted accounts. [NEEDED]

## How the two numbers differ

| | Our database (admin > Retention) | BigQuery (Firebase) |
| --- | --- | --- |
| Who | Every signed-up account (minus admins and the Anacan AI bot) | Installs whose owner allowed analytics (collection is off until consent) |
| Cohort start | Account creation (`profiles.created_at`) | `first_open` (install), before sign-up |
| Active day | App open or resume with a session, plus the native version heartbeat | Any foreground Firebase event |
| History | From the day the migration is applied | From the day the export is linked |

Expect BigQuery to show fewer users and possibly a different rate (people who consent may be more engaged). The
database number is the one to quote for "retention of registered users"; BigQuery is the cross-check and the source
for pre-sign-up funnels.
