# Feature flags and A/B tests (Firebase Remote Config)

Code: `src/lib/remoteConfig.ts`. Tests: `src/lib/remoteConfig.test.ts`.

## How it works

- Every flag has a typed default in `FLAG_DEFAULTS`. If Remote Config is unreachable, on web,
  or before the first fetch, the app uses the defaults. A value outside the allowed set
  (`ALLOWED`) is ignored and the default is used.
- On native start-up (`bootstrap-app.tsx`) the values fetched on the previous launch are
  activated (bounded to 1.5 s), then new values are fetched in the background for the next
  launch. A screen never switches variant while it is open.
- Firebase A/B Testing assigns users to variants through Remote Config and measures its own
  exposures and goals. `trackExposure()` also sends `experiment_exposure`
  (`flag`, `variant`, `surface`) once per launch to Mixpanel and internal stats.

## Flags

| Key | Values | Default | Where |
|---|---|---|---|
| `paywall_default_plan` | `yearly`, `monthly` | `yearly` | Pre-selected plan in `PaywallCore` (Premium modal and tool paywalls) |
| `paywall_variant` | `[a-z0-9_]{1,40}` | `control` | Experiment label reported with paywall exposures |
| `onboarding_variant` | `control`, `short` | `control` | `short` removes the Premium features step (results → paywall) |

## Rules

- Flags switch presentation only. Prices, entitlements, store products, medical or safety
  content and consent screens are never controlled by a flag.
- Adding a flag: add it to `FLAG_DEFAULTS` and `ALLOWED`, read it once with `getFlag()` or
  `useFlag()`, call `trackExposure()` where the user actually sees it, add a test.
- Remove a flag once its experiment is decided; keep the winner as plain code.

## Running an experiment (Firebase console)

Nothing below is done from code. A production Remote Config template or experiment is
published only after the team approves it.

1. Firebase console → project → Remote Config: create the parameter with the same key and the
   default value from the table.
2. A/B Testing → Create experiment → Remote Config. Target the iOS and Android apps, start with
   a small percentage of users.
3. Variants: e.g. `onboarding_variant = control` vs `short`.
4. Goals: `purchase` / `premium_subscribed` (conversion) and retention. Retention by cohort is
   in `docs/analytics/` once BigQuery export is linked.
5. Let it run until Firebase reports a clear leader, then roll out the winner and remove the flag.

Remote Config values reach a device on its next launch after the fetch (minimum fetch
interval 12 h), so an experiment needs a few days before the numbers mean anything.
