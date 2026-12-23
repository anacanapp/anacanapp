# Analytics events

One typed event layer in `src/lib/analytics/`:

| File | Role |
| --- | --- |
| `events.ts` | Catalog: every core event, its properties (TypeScript types), category and sinks |
| `track.ts` | `track(name, props, context?)`: consent-aware fan-out to the sinks; never throws, never blocks |
| `sinks.ts` | The existing destinations behind one signature (behaviour unchanged) |
| `firebase-web.ts` | Lazy Firebase Analytics for the web build |
| `activity.ts` | Daily activity row for retention (not an analytics event, see below) |

`src/lib/analytics.ts` keeps its old API (`logEvent`, `analytics.logLogin`, `trackEvent` in `useScreenAnalytics.ts`, ...).
Every old helper now delegates to the same dispatcher, so legacy call sites get the same sinks and consent gates.
New code uses `track()`:

```ts
import { track } from '@/lib/analytics/track';
track('baby_log_added', { log_type: 'sleep', queued: false });
```

`track('baby_log_added', { log_type: 'nap' })` does not compile: names and property types come from the catalog.

## Sinks and consent

Consent is the in-app choice (Profile > Privacy > Consent, `src/lib/privacyConsent.ts`, opt-in, everything off until
the person decides). Nothing changed in how each sink is gated.

| Sink | Consent | Notes |
| --- | --- | --- |
| `firebase` | analytics | `@capacitor-firebase/analytics` on iOS/Android, `firebase/analytics` on web. Native collection is also switched by `applyPrivacyConsent` (Consent Mode v2). |
| `internal` | analytics | Row in `public.analytics_events` (event name, category, properties, platform, life stage, premium flag). |
| `mixpanel` | analytics | Currently a no-op (`src/lib/mixpanel.ts`, disabled for performance). Kept so re-enabling needs no call-site change. |
| `meta` | attribution | Meta App Events, native only. Only events in `FACEBOOK_EVENT_MAP` are sent; iOS App Tracking Transparency is asked only after the person opts in. |
| `tiktok` | attribution | TikTok Business SDK, native only. Only events in `TIKTOK_EVENT_MAP`; the SDK is not even started without consent. |
| `customerio` | own | Customer.io Data In, native only. Tracks only an identified user whose server-side `user_preferences.privacy_share_analytics` is true. Receives no call-site properties. |

A unit test (`src/lib/analytics/events.test.ts`) fails if the catalog's `meta` / `tiktok` columns stop matching the
real Meta and TikTok allowlists, so this table and the code cannot drift apart.

## Catalog

Properties never contain personal data: no names, e-mails, message text, search queries, dates or health values.

| Event | Fires when | Properties | Sinks |
| --- | --- | --- | --- |
| `app_opened` | App launch with a signed-in user, and each return to the foreground (at most once per 30 min). `ActivitySession.tsx` | `trigger`: `launch` \| `resume` | firebase, internal, mixpanel |
| `sign_up` | E-mail sign-up accepted by the auth server. `AuthContext.tsx` | `method`: `email` | firebase, internal, mixpanel, meta, tiktok |
| `login` | Successful e-mail, Google or Apple sign-in. Social sign-ins also create first-time accounts, so new social users appear as `login`. `AuthContext.tsx` | `method`: `email` \| `google` \| `apple` | firebase, internal, mixpanel, meta, tiktok |
| `onboarding_step_viewed` | An onboarding step becomes visible. `OnboardingJourney.tsx` | `step` (step id), `step_index`, `step_count`, `stage?` (`flow` \| `bump` \| `mommy` \| `partner`) | firebase, internal, mixpanel |
| `onboarding_completed` | Server confirmed onboarding completion. `OnboardingJourney.tsx` | `outcome`: `free` \| `purchased` \| `restored` \| `existing`, `stage?` | firebase, internal, mixpanel |
| `premium_paywall_shown` | Premium paywall opened (modal or onboarding paywall). `PremiumModal.tsx`, `OnboardingPaywall.tsx` | `source` (placement) | firebase, internal, mixpanel, meta |
| `premium_paywall_clicked` | Buy button tapped. `PaywallCore.tsx`, `OnboardingPaywall.tsx` | `source`, `plan` | firebase, internal, mixpanel, meta, tiktok |
| `purchase_started` | Store purchase requested after the buy tap. `PaywallCore.tsx`, `OnboardingPaywall.tsx` | `source`, `plan` | firebase, internal, mixpanel |
| `premium_trial_started` | Purchase confirmed by the server, entitlement is a trial. `useInAppPurchase.ts` | `plan`, `price?`, `currency?` | firebase, internal, mixpanel, meta, tiktok |
| `premium_subscribed` | Purchase confirmed by the server, paid period. `useInAppPurchase.ts` | `plan`, `price?`, `currency?` | firebase, internal, mixpanel, meta, tiktok |
| `purchase` | Paired with `premium_subscribed` when a price is known (GA4 revenue). `useInAppPurchase.ts` | `value`, `currency`, `item_id`, `transaction_id` | firebase, internal, mixpanel, meta |
| `purchase_failed` | Store purchase did not complete. `useInAppPurchase.ts` | `plan`, `reason`: `cancelled` \| `pending` \| `activation_pending` \| `error` | firebase, internal, mixpanel |
| `cycle_logged` | Period days or a cycle daily log saved on the server. `usePeriodDayLogs.ts` | `kind`: `period` \| `daily_log`, `days` (count) | firebase, internal, mixpanel |
| `pregnancy_tracker_viewed` | Pregnancy home (day/week tracker) shown. `Dashboard.tsx` (BumpDashboard) | `trimester`: 1 \| 2 \| 3 | firebase, internal, mixpanel |
| `baby_log_added` | Feeding, sleep or diaper entry saved or queued offline. `useBabyLogs.ts` | `log_type`: `feeding` \| `sleep` \| `diaper`, `queued` | firebase, internal, mixpanel |
| `ai_chat_message` | User sends a message to Anacan AI (after the free-limit check). `AIChatScreen.tsx` | `chat_type`: `assistant` \| `partner`, `has_image` | firebase, internal, mixpanel, meta |
| `community_post_created` | Community post accepted by the moderation RPC. `useCommunity.ts` | `in_group`, `has_media` (Customer.io gets a fixed event with no properties) | firebase, internal, mixpanel, meta, customerio |

Health usage events (`cycle_logged`, `pregnancy_tracker_viewed`, `baby_log_added`) never reach Meta or TikTok; a test
enforces it. `ai_chat_message` deliberately carries no life stage because it can reach Meta.

## Legacy events

Every other `AnalyticsEvent` in `src/lib/analytics.ts` (`tool_opened`, `tool_used`, `screen_view`, `blog_read`,
`book_*`, `qc_*`, `recap_*`, ...) still works through `logEvent` with the previous fan-out: firebase, internal,
mixpanel (analytics consent) and meta, tiktok (attribution consent, filtered by their allowlists). Their
`analytics_events.event_category` values are unchanged. Screen views also go to Customer.io through
`logScreenView`, as before.

## Server-side signals that are not client events

| Signal | Where | Consent |
| --- | --- | --- |
| Premium funnel counters | `src/lib/premium-funnel.ts` (`funnelHit`, `purchaseIntent`) into `premium_funnel_daily` / `premium_purchase_intents`. Admin: Premium funnel. | None needed: daily counters without a user id; intents are transactional. Left unchanged next to the new `track()` calls. |
| Activity days (retention) | `src/lib/analytics/activity.ts` into `public.user_activity_days` on app open/resume, plus a database trigger on the native version heartbeat (`app_client_seen`). Admin: Retention. | First-party operational record (user id + date, nothing else), like `app_client_seen`. See `docs/analytics/retention.sql`. [VERIFY] with the privacy policy owner. |
| Purchases | `premium_purchases`, written only by the server (RevenueCat sync, Epoint callback). | Transactional. |

## Adding an event

1. Add the name and property type to `EventPropsMap` and an entry to `EVENT_CATALOG` in `events.ts`.
2. If it should reach Meta or TikTok, add it to `FACEBOOK_EVENT_MAP` / `TIKTOK_EVENT_MAP` too, and list the sink in
   the catalog (the test checks both sides). Never for health data.
3. Add a row to the catalog table above (the test checks every catalog name appears in this file).
4. Call `track()` at the point where the action is confirmed (after the server accepted it), not on the tap.
5. Firebase limits: name 1 to 40 characters, letters, digits and underscores, not reserved (`first_open`,
   `session_start`, ...); at most 25 properties; string values up to 100 characters.

## Tests

- `src/lib/analytics/events.test.ts`: names valid for Firebase, sinks match the Meta/TikTok allowlists, health events
  never reach ad sinks, legacy categories kept, every event documented here.
- `src/lib/analytics/track.test.ts`: per-sink consent gating, Customer.io context, legacy fan-out, undefined
  properties dropped, failing sinks isolated.
- `src/lib/analytics/legacy.test.ts`: old helpers delegate to the dispatcher.
- `src/lib/analytics/activity.test.ts`, `src/components/ActivitySession.test.tsx`: daily activity row and app_opened.
