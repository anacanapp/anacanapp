# Supermama partner integration

Supermama is a Baku studio for pregnant women and new mothers (classes, massage, breastfeeding and psychological
consultations, lectures). The integration has three parts:

1. **In the Anacan app**: a partner page (Alətlər › Supermama, and a home card for the bump and mommy stages) with
   services, experts, the class schedule and booking, a one-tap request, paid video courses with a free preview,
   "My courses" and ask-an-expert.
2. **super.anacan.az**: a CRM for the Supermama team (Azerbaijani only), signed in with an Anacan account.
3. **A request form for Supermama's own website** (a small script plus an iframe from super.anacan.az).

Spec: `content/supermama-integration/` v2.1 in the social media workspace (prototype data there is sample data).

Status 2026-12-12: code, migration and tests are in branch `supermama`. **Nothing is deployed.** Every flag is off by
default, so deploying the migration and functions changes nothing for users until an Anacan admin turns features on.

## Data model

Migration `supabase/migrations/20261212150000_supermama.sql` (+ `.cdc.json`, 16 guarded relations / 48 triggers).
RLS is on for every table and table grants for `anon` and `authenticated` are revoked: every read and write goes
through `SECURITY DEFINER` RPCs that check the caller, the flag and (for the CRM) the staff role.

| Table | What | Personal data |
|---|---|---|
| `supermama_partners` | the partner (one row, slug `supermama`): contacts, working hours, reply target (SLA), website origins for the form | business only |
| `supermama_staff` | Anacan accounts that may use the CRM: `owner`, `manager`, `trainer`. Granted only by an Anacan admin | user id |
| `supermama_services` | services (7 names seeded, no prices or descriptions) | no |
| `supermama_experts` | experts: name, role, bio, photo; `credentials_checked` set by an Anacan admin only | business profile |
| `supermama_classes` | schedule: time, length, places, studio or online, price | no |
| `supermama_bookings` | bookings and waitlist (app, CRM, widget); status booked / waitlist / attended / no_show / cancelled | name, phone (consented) |
| `supermama_leads` | requests from the app, the website form and manual entries (call, Instagram, WhatsApp, walk-in); kanban stage | name, phone, e-mail, optional stage note (consented) |
| `supermama_courses` / `supermama_lessons` | video courses; lesson files live in the private bucket `supermama-videos` | no |
| `supermama_promo_codes` | `pct`, `fixed` or `price` codes with limits and dates | no |
| `supermama_orders` | course orders (Epoint card or free promo); priced on the server | user id |
| `supermama_course_access` | who may watch a course | user id |
| `supermama_lesson_progress` | resume position and completion | user id |
| `supermama_questions` | ask-an-expert; the asker is anonymous to the partner (shown as a 6-character reference) | user id, question |
| `supermama_push_requests` | push campaigns the partner asks for; Anacan reviews and sends them | no |
| `supermama_banners` | the partner's banner on its page; every change goes back to Anacan review | no |

The "clients" view (`supermama_crm_clients_v1`) groups leads and bookings by account or phone. Buyers and people who
asked questions are **not** in it: buying a course or asking a question is not consent to be contacted. People who opened
checkout but did not pay are shown in the CRM only as a count and as anonymous order references.

User tables are in `_shared/personal-data.ts` (export and account deletion; like the other order tables, orders are
exported but kept on deletion for accounting) and in `docs/privacy/GDPR.md`.

### Prices and payment

- Course price **14.99 AZN [CONFIRMED]** (was 20 AZN, shown struck through: `compare_at_azn`). Only the owner role (or
  an Anacan admin) can change a price in the CRM.
- `_sm_price()` computes the price from the course and the promo code. `src/lib/supermama/pricing.ts` mirrors it for
  the CRM preview only (same test vectors in `supabase/tests/supermama.sql` and `src/lib/supermama/supermama.test.ts`).
- **Payment is Epoint card checkout only**, on the web and in the native apps. There is no App Store or Google Play
  purchase for Supermama. `supermama-pay` creates the order on the server, so the amount never comes from the client.
  Epoint's single Result URL (`epoint-payment?action=callback`) checks the signature, recognises a Supermama order, asks
  Epoint for the status again and calls `supermama_svc_order_paid_v1`, which refuses a different amount
  (`amount_mismatch`) or an order without an owner. The native app opens the checkout in the browser and asks
  `order_status` when the user returns. Promo codes apply everywhere.
- The buy button shows only when the Epoint merchant is live (`supermama-pay` GET).
- The database keeps `supermama_svc_store_grant_v1` from the first design; nothing calls it.

### Video

Lessons are uploaded from the CRM straight to the private bucket with a signed upload URL (`supermama-crm`
`video_upload_url`, progress bar, cancel), then attached (`video_attach`, the server checks the path it issued and that
the object exists). The app gets a 10-minute signed URL from `supermama-video` (access re-checked on every request,
free preview lessons need only the `free_preview` flag). The player (`LessonPlayer.tsx`) uses `playsinline`, refreshes the
URL a minute before expiry and once after a playback error, and saves the position every 15 s, on pause and at the end.

A course can be published only when an Anacan admin has recorded the medical reviewer (Admin › Supermama), every lesson
has a video and the title is not a placeholder.

## Feature flags

One record: `app_settings` key `supermama`, edited in Admin › Supermama. All 14 are `false` after the migration, and
every key is AND-ed with `enabled` on the server.

| Flag | Turns on |
|---|---|
| `enabled` | master switch; nothing works without it |
| `home_card` | the home card (bump and mommy) |
| `services` | services and experts on the partner page |
| `booking` | the schedule and booking |
| `requests` | the one-tap request |
| `courses` | the course list, course page and My courses |
| `purchase` | buying a course (Epoint card; the button shows only while the merchant is live) |
| `free_preview` | free preview lessons |
| `ask_expert` | ask-an-expert |
| `promo_codes` | the promo field on web checkout |
| `push_campaigns` | push requests from the CRM |
| `community_label` | the "Supermama" label next to staff posts in the community |
| `banner` | the partner banner on its page |
| `website_widget` | the website request form |

The CRM works while the flags are off so the team can prepare content before launch (only push requests need
`push_campaigns`). Flags only hide the UI in the app; the RPCs and functions check the same flags.

## Code map

| Piece | Where |
|---|---|
| Migration, SQL test | `supabase/migrations/20261212150000_supermama.sql`, `supabase/tests/supermama.sql`; notifications `20261213170000_supermama_notify.sql`, `supabase/tests/supermama_notify.sql` |
| Functions | `supabase/functions/supermama-pay`, `supermama-video`, `supermama-widget`, `supermama-crm`; `_shared/supermama.ts`, `_shared/supermama-result.ts`; Supermama branch in `epoint-payment` |
| App | `src/components/supermama/*`, `src/lib/supermama/*`, copy in `src/data/supermama/{az,ru,en}.json` (other languages fall back to English), images `src/supermama/assets/` (real Supermama photos, compressed; no bottle or formula imagery) |
| Entry points | `ToolsHub.tsx` (virtual tool `supermama`), `Dashboard.tsx` (home card), `PostCard.tsx` (label), `PaymentSuccess.tsx` (`?kind=supermama`) |
| Admin | `src/components/admin/AdminSupermama.tsx` (flags, staff, course medical review, expert check, push and banner review) |
| CRM | `src/supermama-crm/*`, `supermama-crm.html`, `vite.supermama.config.ts`, `npm run build:supermama-crm` → `dist-supermama/` |
| Website form | `supermama-widget.html`, `src/supermama-crm/widget/*`, `supermama-public/widget/embed.js` |

The CRM is excluded from the consumer i18n plugin (`scripts/i18n/inline-localization.mjs`) and is never imported by the
app, so it is not in the native bundles.

## Deploy order (each step needs the owner's go)

1. **Migration**: `run-sql.py` on `anacan-gcp-candidate` with the `.sql`. It refuses without the guard catalog, verifies
   16 relations / 48 triggers, RLS and grants, seeds the partner, 7 service names, one draft course and the flags (all
   off), and creates the buckets when `storage.buckets` exists.
2. **Functions image**: FROM the live functions digest, COPY `supermama-pay/`, `supermama-video/`, `supermama-widget/`,
   `supermama-crm/`, `_shared/supermama.ts`, `_shared/supermama-result.ts`, the updated `_shared/personal-data.ts` and the
   updated `epoint-payment/index.ts`, and a `main/catalog.mjs` with four new routes (keep every existing route):
   ```js
   'supermama-pay': route('user', ['EPOINT_PUBLIC_KEY', 'EPOINT_PRIVATE_KEY'], { methods: ['GET', 'POST'] }),
   'supermama-video': route('user', []),
   'supermama-widget': route('public', ['SUPERMAMA_WIDGET_ORIGINS', 'SUPERMAMA_WIDGET_SALT'], { methods: ['GET', 'POST', 'OPTIONS'], publicPerMinute: 10 }),
   'supermama-crm': route('user', ['SUPABASE_ANON_KEY']),
   ```
   `[VERIFY]` the Epoint keys: `cake-checkout` has `[]` secrets, so they may already reach every route; match whatever
   `epoint-payment` uses. `supermama-pay` starts Epoint checkout only when the merchant is live.
   Add `supermama-pay,supermama-video,supermama-widget,supermama-crm` to `ENABLED_FUNCTIONS` in
   `/srv/anacan/runtime/secrets/functions.env` (keep every existing name).
   Env: `SUPERMAMA_WIDGET_SALT` (random, required for a stable rate limit), optional `SUPERMAMA_WIDGET_ORIGINS`
   (default `https://super.anacan.az`).
3. **Storage**: check the buckets exist: `supermama-videos` (private, video/mp4, webm, quicktime, x-m4v) and
   `supermama-media` (public, jpeg/png/webp, 5 MB). If the managed storage has no `storage.buckets` table, create them by
   hand with the same settings. Make sure the gateway allows large uploads to `/storage/v1/object/upload/sign/` for
   lesson videos (nginx `client_max_body_size`) `[VERIFY]`.
4. **App web build** (`app.anacan.az`): the usual web build. Native apps get the screens with the next native build.
5. **super.anacan.az build**: `NODE_OPTIONS=--max-old-space-size=6144 npm run build:supermama-crm` (uses `.env.google`:
   `VITE_SUPABASE_URL` must be `https://api.anacan.az` or `https://gcp.anacan.az`, otherwise the CRM refuses to start).
   Output: `dist-supermama/` with `supermama-crm.html`, `supermama-widget.html`, `widget/embed.js`, `assets/`.
6. **Gateway / nginx host** `super.anacan.az` serving `dist-supermama/`:
   ```nginx
   server {
     server_name super.anacan.az;
     root /usr/share/nginx/html/supermama;
     add_header X-Content-Type-Options nosniff always;
     add_header Referrer-Policy strict-origin-when-cross-origin always;
     location = /supermama-widget.html {
       # The form may be framed only by Supermama's own site(s).
       add_header Content-Security-Policy "frame-ancestors 'self' {{NEEDED: https://supermama website origin}}" always;
       try_files $uri =404;
     }
     location /widget/ { add_header Access-Control-Allow-Origin * always; add_header Cache-Control "public, max-age=300"; try_files $uri =404; }
     location /assets/ { add_header Cache-Control "public, max-age=31536000, immutable"; try_files $uri =404; }
     location / {
       add_header Content-Security-Policy "frame-ancestors 'none'" always;
       add_header X-Robots-Tag "noindex, nofollow" always;
       try_files $uri /supermama-crm.html;
     }
   }
   ```
   The form page also refuses to render inside a site that is not in the partner's saved website list (CRM ›
   Parametrlər), but the CSP header is the real lock.
   Live (2026-12-12): the block sits after the `server_name _` server in the gateway `nginx.conf`. The first port-80
   server is nginx's default, and the deploy check reads `/index.html` from it, so the app server must stay first.
   The bundle lives in `/usr/share/nginx/supermama`. `frame-ancestors` is `'self'` until Supermama's website origin is known.
7. **DNS / TLS**: `super.anacan.az` A record to `34.49.16.103`. TLS is Google Certificate Manager: certificate
   `anacan-super` (DNS authorization `anacan-super-authorization`) in map `anacan-public-map`, entry `anacan-super`.
   The certificate is issued after the `_acme-challenge` CNAME from the authorization is added in DNS.
8. **Auth**: add `https://super.anacan.az` to the auth redirect/site URL allowlist if e-mail codes need it `[VERIFY]`.
   The CRM signs in with e-mail and password or an e-mail code for an existing account (`shouldCreateUser: false`).
9. **Turn on**: Admin › Supermama: add staff by Anacan account e-mail, record the medical reviewer for each course, check
   expert credentials, then switch flags one by one (`enabled` last on a test account first).

## Notifications (2026-12-13)

`supabase/migrations/20261213170000_supermama_notify.sql` (test `supabase/tests/supermama_notify.sql`) adds four
triggers. Each writes an in-app row (`notifications.notification_type = 'supermama'`) and a row in
`supermama_notify_outbox`, once per (kind, reference, person):

| Kind | Who | When |
|---|---|---|
| `sm_answer` | the mother | a staff member answers her question or closes it ("see your doctor") |
| `sm_waitlist_booked` | the mother | her waitlist booking becomes booked (automatic or set in the CRM) |
| `sm_class_cancelled` | each booked / waiting mother with an account | a future class is cancelled |
| `sm_new_lead` | owner and manager accounts (not trainers) | a new request from the app or the website form |

Texts are az / ru / en / tr for mothers (from `user_preferences.language`, az otherwise) and Azerbaijani for staff.
They never contain names, phone numbers, question or answer text. `push_enabled = false` keeps only the in-app row.
Taps open `anacan://tool/supermama` (mothers); staff texts point to super.anacan.az.

Pushes are sent by `_shared/supermama-notify.ts` from three places: `supermama-crm {action:'notify_flush'}` (the CRM and
the web app call it after the actions above, see `SM_NOTIFY_RPCS` in `src/lib/supermama/api.ts`), `supermama-widget`
after a website request, and the 15-minute `web-premium-renew {"mode":"nudge"}` timer as the safety net (the native
app does not flush, so its requests and cancels reach staff within 15 minutes). A row is tried at most 3 times within
2 days. Deploy: the migration, then a functions image with `_shared/supermama-notify.ts`, the changed `supermama-crm`,
`supermama-widget`, `web-premium-renew` and `_shared/personal-data.ts`, and `FIREBASE_SERVICE_ACCOUNT_JSON` added to the
`supermama-crm` and `supermama-widget` routes in `main/catalog.mjs` (plus `supermama-notify.ts` and
`premium-lifecycle-push.ts` in its shared-file list if they are not there).

## Health and content rules

- No medical claims anywhere. Expert answers are general guidance; the app shows "this is general information, not
  medical advice, ask your doctor" under every answer and 103 / 112 for emergencies.
- Courses need a recorded medical reviewer before publishing (`{{NEEDED: medical reviewer}}`).
- No formula promotion, no bottle or formula imagery (CRM upload screens remind the team).
- Seed data has no prices, schedule, experts, testimonials or credentials: the team enters real data in the CRM.

## [NEEDED] before launch

- [NEEDED] class and service prices, the schedule, and the course name and lessons (only the 14.99 AZN course price is confirmed).
- [NEEDED] revenue share between Anacan and Supermama (the CRM shows gross revenue only).
- [NEEDED] medical reviewer (name, credentials) for every course.
- [NEEDED] DNS and TLS for `super.anacan.az`; Supermama's website origin for the form CSP.
- [NEEDED] Supermama contacts, address, working hours and expert profiles (entered by the team in the CRM).
- [NEEDED] staff list (Anacan account e-mails and roles).
- [VERIFY] the QR promo link `https://app.anacan.az/tool/supermama?promo=CODE` opens the app on phones with Anacan
  installed (universal link coverage of `/tool/*`).
