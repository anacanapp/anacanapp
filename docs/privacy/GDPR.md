# Anacan GDPR record

Applies to users in the Netherlands and other EU/EEA countries. This page records
policies and where each data subject right is implemented in code. It is not legal
advice. Items marked `{{NEEDED: ...}}` must be confirmed by the team or counsel
before this page is used externally. Status markers: `[CONFIRMED]`, `[PROPOSED]`,
`[NEEDED]`, `[VERIFY]`; only the team can mark an item `[CONFIRMED]`.

## 1. Controller and contacts

| Item | Value |
| --- | --- |
| Controller (legal entity, address) | {{NEEDED: legal entity name and registered address}} |
| Privacy contact | {{NEEDED: privacy contact email}} |
| Data Protection Officer (art. 37) | {{NEEDED: DPO appointed? name/contact, or documented reason none is required}} |
| EU representative (art. 27, controller outside the EU) | {{NEEDED: EU representative name and address}} |
| Lead supervisory authority | {{NEEDED: lead authority; without an EU establishment each authority where users live is competent, e.g. Autoriteit Persoonsgegevens for NL}} |
| Record of processing (art. 30) | This page plus {{NEEDED: owner of the formal register}} |
| DPIA for health data (art. 35) | {{NEEDED: DPIA completed? date and owner}} |

## 2. Data inventory

The authoritative list of per-user tables and storage folders is
`supabase/functions/_shared/personal-data.ts`. Both account deletion and data
export read it, so a new personal-data table must be added there.

| Category | Examples (tables / storage) | Special category (art. 9) |
| --- | --- | --- |
| Account and profile | `profiles`, `user_preferences`, `user_roles`, auth account (email, phone, sign-in provider) | No |
| Cycle and fertility | `cycle_history`, `flow_daily_logs`, `period_day_logs`, `flow_reminders` | Yes (health, sex life) |
| Pregnancy | `daily_logs`, `kick_sessions`, `contractions`, `fetal_growth_scans`, `weight_entries`, `blood_sugar_logs`, `blood_pressure_logs`, `appointments`, `pregnancy_album_photos` + `pregnancy-album/` | Yes (health) |
| Mental wellbeing | `mood_checkins`, `epds_assessments` | Yes (health) |
| Baby and child | `user_children`, `baby_logs`, `baby_growth`, `baby_milestones`, `child_vaccinations`, `user_teething_logs`, `cry_analyses`, `poop_analyses`, `baby_photos` + `baby-photos/`, `baby-album/` | Yes (child health) |
| Nutrition, vitamins, activity | `meal_logs`, `vitamin_intake_logs`, `user_vitamin_schedules`, `exercise_logs`, `noise_measurements`, `play_activity_logs` | Partly |
| AI features | `ai_chat_messages`, `fairy_tales`, `horoscope_readings`, `weather_clothing_logs`; prompts sent to AI providers (section 4) | Can contain health data |
| Partner sharing | `partner_sharing_settings`, `daily_summaries`, `partner_messages`, `partner_missions`, `partner_surprises`, `shopping_items`, `sos_alerts` (may include location) | Yes when health summaries are shared |
| Community and messaging | `community_posts`, `post_comments`, `community_stories`, `direct_messages`, `group_messages`, likes/follows/bookmarks, `community-media/`, `chat-media/`, `conversation-media/` | Users may post health data |
| Purchases and payments | `subscriptions`, `subscription_cancellations`, `payment_transactions`, `orders`, `album_orders`, `cake_orders`, `coupon_usage`, `cart_items` | No |
| Supermama partner (docs/SUPERMAMA.md) | `supermama_leads`, `supermama_bookings` (name, phone, contact consent; shared with the partner Supermama, who acts on them), `supermama_questions`, `supermama_course_access`, `supermama_lesson_progress`, `supermama_staff`, `supermama_orders` (kept on erasure) | A request may carry an opt-in pregnancy/baby stage note |
| Device and usage | `device_tokens`, `notifications`, `notification_send_log`, `analytics_events`, `banner_impressions`, `crash_reports`, `usage_tracking` | No |
| Moderation and security | `moderator_*`, `user_blocks`, `post_reports` | No |
| Marketing profile | `customerio_audience_facts`, `customerio_sync_queue` (Customer.io) | No (health fields must not be sent; see `docs/CUSTOMERIO_AUTOMATIC_SYNC.md`) |
| Device health integrations | Apple Health / Health Connect via `capacitor-health` | Yes |

## 3. Lawful basis per category `[PROPOSED]`

| Category | Basis (art. 6) | Art. 9 condition |
| --- | --- | --- |
| Account and profile | 6(1)(b) contract | n/a |
| Cycle, pregnancy, wellbeing, baby/child health, device health integrations, health-related AI prompts | 6(1)(a) consent | 9(2)(a) explicit consent, recorded per user and per purpose, withdrawable in the app |
| Partner sharing of health summaries | 6(1)(a) consent of the data subject who shares | 9(2)(a) explicit consent |
| Community and messaging | 6(1)(b) contract | 9(2)(e) only for data the user manifestly makes public; otherwise 9(2)(a) {{NEEDED: legal review}} |
| Purchases and payments | 6(1)(b) contract; 6(1)(c) legal obligation for accounting records | n/a |
| Push notifications | 6(1)(b) contract for service messages; 6(1)(a) consent for marketing pushes | n/a |
| Product analytics, Customer.io marketing | 6(1)(a) consent (in-app analytics toggle) | Health data excluded |
| Advertising (AdMob, Meta App Events) | 6(1)(a) consent (Google UMP / ATT) | Health data excluded |
| Moderation, fraud and abuse prevention, security logs | 6(1)(f) legitimate interest | n/a |

Explicit consent for health data (art. 9(2)(a)) must be captured as a separate,
affirmative action (not pre-ticked, not bundled with the terms), stored with the
user ID, consent text version, timestamp and scope, and be withdrawable as easily
as it was given. Status: {{NEEDED: implement and record health-data consent; owner and date}}.
Children's data is entered by the parent; age threshold for the account holder:
{{NEEDED: minimum user age and art. 8 handling per member state}}.

## 4. Sub-processors and recipients

Identified from code and `package.json`. Contract status must be confirmed.

| Recipient | Purpose | Data | Location / transfer | DPA |
| --- | --- | --- | --- | --- |
| Google Cloud (project hosting API gateway, PostgreSQL VM, Cloud Storage, container registry `europe-west1`) | Hosting, database, files | All categories | {{NEEDED: VM and bucket regions}} | {{NEEDED}} |
| Google Firebase (Authentication, Cloud Messaging, Analytics) | Sign-in, push, app analytics | Account IDs, device tokens, usage events | {{NEEDED: region / SCCs}} | {{NEEDED}} |
| Google Vertex AI / Gemini API | AI features (chat, analyses, translations, tales) | Prompts, images, may include health data | `GCP_LOCATION` env (code default `us-central1`), US transfer unless set to an EU region {{NEEDED: configured value}} | {{NEEDED}} |
| Anthropic (Claude API) | AI chat and translation fallback | Prompts | US {{NEEDED: SCCs/DPF}} | {{NEEDED}} |
| Microsoft Azure OpenAI | AI fallback | Prompts | {{NEEDED: resource region}} | {{NEEDED}} |
| Customer.io (EU region in SDK config) | Lifecycle messaging | Profile attributes allowed by `docs/CUSTOMERIO_*` | EU | {{NEEDED}} |
| RevenueCat | Subscription status | App user ID, purchase records | US {{NEEDED}} | {{NEEDED}} |
| Apple (App Store, Sign in with Apple, HealthKit on device) | Purchases, sign-in | Purchase receipts, Apple ID token | US | Platform terms |
| Google Play (Billing, Health Connect on device) | Purchases | Purchase tokens | US | Platform terms |
| Google AdMob (with UMP consent) | Ads | Advertising ID, device data | US | {{NEEDED}} |
| Meta (App Events SDK, `capacitor-facebook-events`) | Install / conversion measurement | Advertising ID, app events | US | {{NEEDED}} |
| Mixpanel (`mixpanel-browser`; wrapper currently disabled in `src/lib/mixpanel.ts`) | Product analytics | None while disabled | US/EU {{VERIFY}} | {{NEEDED if re-enabled}} |
| TikTok events | No TikTok SDK found in app code | n/a | n/a | {{VERIFY: any server-side or web pixel}} |
| Epoint (Azerbaijan) | Card payments (AZN) | Order ID, amount, card mask | Azerbaijan (third country) | {{NEEDED}} |
| Open-Meteo, OpenStreetMap Nominatim | Weather and place lookup | Coordinates | EU / {{VERIFY}} | {{NEEDED}} |
| Earlier hosting (Supabase "Source" project, Azure) | Previous backends | Historical copies | {{NEEDED: deletion or retention status of old copies}} | {{NEEDED}} |

Third-country transfers (US, Azerbaijan) require SCCs or an adequacy decision /
EU-US Data Privacy Framework certification: {{NEEDED: transfer mechanism per recipient and TIA}}.

## 5. Retention

| Data | Rule | Source |
| --- | --- | --- |
| Account and all personal-data tables | Until the user deletes the account, then erased by `delete-user-account` | code |
| Inactive accounts | {{NEEDED: inactivity period and deletion policy}} | |
| Payment and order records | Kept after account deletion for accounting/tax law: {{NEEDED: period per jurisdiction}} | code keeps these rows |
| Moderation and abuse records | Kept after account deletion: {{NEEDED: period}} | code keeps these rows |
| Partner redemption tokens | Expire after the venue QR TTL; expired by `expire-partner-links` | code |
| Community stories | Hidden after `expires_at`; deletion of expired rows {{NEEDED}} | code |
| Logs (gateway, functions, notification send log) | {{NEEDED: period}} | |
| Backups | {{NEEDED: backup retention and erasure propagation}} | |
| Customer.io profile | Deleted through the "User Deleted" command queued after account deletion | `docs/CUSTOMERIO_AUTOMATIC_SYNC.md` |
| RevenueCat, Firebase, AdMob, Meta identifiers | {{NEEDED: deletion request process to each provider}} | |

## 6. Data subject rights

| Right | Where it is implemented |
| --- | --- |
| Information (art. 13/14) | Privacy policy: {{NEEDED: URL, version, and where it is linked in the app}} |
| Access and portability (art. 15, 20) | `supabase/functions/export-my-data` (JSON of the caller's rows from every table in `_shared/personal-data.ts` plus time-limited links to their files). Buttons: Settings → Data export, Privacy screen, Partner privacy screen (`src/lib/exportMyData.ts`). If the function is unreachable the app downloads a smaller on-device export marked `partial` |
| Rectification (art. 16) | In-app profile and log editing; other corrections via {{NEEDED: support channel}} |
| Erasure (art. 17) | `supabase/functions/delete-user-account` (Settings, Privacy screen, Partner privacy screen): removes the user's files under their storage folders, the personal-data rows listed in `_shared/personal-data.ts`, then the auth account. Payment and moderation records are kept (section 5) |
| Restriction (art. 18) | {{NEEDED: manual process via support}} |
| Objection (art. 21) and consent withdrawal (art. 7(3)) | Privacy screen toggles (`usePrivacyPreferences`: analytics sharing, visibility, messages); ad consent via Google UMP; push permissions in OS settings; health-data consent withdrawal {{NEEDED}} |
| Automated decisions (art. 22) | AI features give informational output only; no decisions with legal or similar effect {{VERIFY}} |
| Complaint | Users may complain to their supervisory authority (in the Netherlands: Autoriteit Persoonsgegevens) |

Response time: one month from receipt, extendable by two months for complex
requests (art. 12(3)). Requests received outside the app: {{NEEDED: intake channel and owner}}.

## 7. Security measures (art. 32), policy level

- Row Level Security on every table; personal-data tables are owner-only, admin
  access is checked server-side against `user_roles`.
- Edge functions authenticate the caller's JWT before using the service role, and
  admin functions verify the admin role in the database, never a client flag.
- Secrets (venue PIN hashes, provider keys) are created and read only on the server.
- Daily-limited AI features enforce free-tier limits server-side (`_shared/usage-limit.ts`).

## 8. Personal data breach process (art. 33, 34)

1. Anyone who suspects a breach reports it at once to {{NEEDED: incident owner and channel}}.
2. Contain: revoke keys/tokens, disable the affected function or route, preserve logs.
3. Assess within 24 hours: data categories (health data is high risk by default),
   number of users and countries, likely consequences.
4. Notify the competent supervisory authority within 72 hours of becoming aware,
   unless the breach is unlikely to result in a risk (art. 33). Partial information
   may be sent in phases.
5. Notify affected users without undue delay when the risk is high (art. 34), in
   their app language, with what happened, likely consequences, measures taken and
   a contact point.
6. Notify affected processors/controllers as contracts require.
7. Record every breach, including ones not notified, in the breach register:
   {{NEEDED: register location and owner}}.
8. Post-incident review and fixes within {{NEEDED: target}}.
