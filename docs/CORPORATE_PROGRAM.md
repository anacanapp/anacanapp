# Anacan iş yerində: corporate programme

An employer buys Anacan Premium for its employees. The employee's health data never reaches the employer: the company
sees counts only. Status 2026-12-02: website + gateway deployed (website `9fde61f9…`, gateway `4526663c…`, biz5: neater app-screen mockups; rollback plans `rollback-biz5-web-plan.json` and `website-runtime-plan.before-biz5.json` on the VM). Migration, functions and the
app web build are **not deployed** yet; until then the form falls back to mailto and the HR dashboard has no data.

## Pieces

| Piece | Where | What |
|---|---|---|
| Schema + RPCs | `supabase/migrations/20261202120000_corporate_program.sql` (+ `.cdc.json`) | 6 tables (accounts, HR admins, codes, members, e-mail OTPs, business leads), all RLS on, client grants revoked, CDC guarded (6 relations / 18 triggers). `web_subscriptions.provider` widened with `corporate`. |
| Premium grant | `_corp_apply_member` | One `web_subscriptions` row per member: `provider='corporate'`, `provider_subscription_id='corp_<member id>'`, plan `yearly`, `current_period_end` = contract end, status active/expired. Read by `web_entitlement_v1` and merged by the RevenueCat sync like a web pass, so it survives `sync-revenuecat-entitlement` (direct `subscriptions`/`profiles` writes would not). Pausing/ending an account or removing a member expires the row at once; `corporate_reconcile_v1()` re-applies everything. |
| Join function | `supabase/functions/corporate-join` | Signed-in user. `code` (company code / QR), `email_start` (work e-mail on a company domain, 6-digit code by Customer.io, 15 min, 60 s cooldown, 5 sends/hour, 5 attempts), `email_confirm`. Syncs the entitlement right after joining. Work e-mail stored only as sha256(lower(email)). |
| Lead function | `supabase/functions/business-lead` | Public, origin-locked to `WEBSITE_ORIGINS`. Honeypot field, 5 requests/hour per hashed IP (IP itself never stored), e-mail to `BUSINESS_LEAD_TO` (default info@anacan.az). |
| App | `src/components/corporate/*`, `src/lib/corporate.ts`, `src/data/corporate/` | Profil › Şirkət proqramı (code or work e-mail tab, shows current membership). `/sirket/<CODE>` and `/sirket?kod=` (web, universal link, `anacan://sirket/…`) save the code; `CorporateRedeemer` joins after sign-in. Copy: az, ru, en, tr; other app languages fall back to English. AASA lists `/sirket` and `/sirket/*` (needs a native build to take effect on iOS). |
| HR dashboard | `public/website/biznes/panel/` (anacan.az/website/biznes/panel/index.html; the bare folder URL is 404) | Static page on the account.js login. Places used, joins by month, life-stage split with k = 10 (cells under 10 hidden; with exactly one hidden cell the next smallest is hidden too), codes (create, switch off, link, QR PNG), leaver release by work e-mail (hashed in the browser, same answer whether or not the person joined), CSV of counts, printable social-responsibility (ESG) report. |
| Admin | `src/components/admin/AdminCorporate.tsx` (Admin › Korporativ) | Accounts (domains, seats, package, dates, status), HR users by Anacan account e-mail, codes with QR, website leads with status. |
| Website | `src/website/Business.tsx`, `business-copy.ts`, `business.css` | `/az/biznes/`, `/ru/biznes/`, `/en/business/` with hreflang between the three; real form (falls back to mailto), app screens, sample report (labelled as sample), medical-trust block, start price, one-page PDFs `public/website/biznes/*.pdf` (regenerate with `npx tsx scripts/website/business-onepager.ts`). |

Free-mail domains (gmail.com, mail.ru, yandex.ru, yahoo.com, outlook.com, hotmail.com, icloud.com, box.az, mail.az) are refused
as company domains. One active programme per user (`CORP_OTHER_EMPLOYER`).

## Deploy (each step needs the owner's go)

1. **Migration**: `run-sql.py` on `anacan-gcp-candidate` with the `.sql`; it refuses without the guard catalog and verifies 6
   relations / 18 triggers.
2. **Functions image**: FROM the live functions digest, COPY `corporate-join/index.ts`, `business-lead/index.ts`, and a
   `main/catalog.mjs` with two new routes (keep every existing route, incl. qaygicash-premium, cake-checkout, partner-conversion):
   ```js
   'corporate-join': route('user', [...REVENUECAT, ...MAIL], { gates: ['ENABLE_REVENUECAT'], provider: 'revenuecat' }),
   'business-lead': route('public', [...MAIL, 'BUSINESS_LEAD_TO', 'BUSINESS_LEAD_SALT'], { methods: ['POST'], publicPerMinute: 10 }),
   ```
   Add both names to `ENABLED_FUNCTIONS` in `/srv/anacan/runtime/secrets/functions.env` (keep qaygicash-premium and cake-checkout).
   Optional env: `BUSINESS_LEAD_SALT` (random), `BUSINESS_LEAD_TO`.
3. **Website + gateway**: the usual website runtime + gateway overlay deploy (assets, `website/images/biznes/`, `website/biznes/`).
4. **App web build** (`app.anacan.az`) for the profile dialog and `/sirket` route; native apps pick it up with the next build.

## Open items for the team

- Start price "1,5 ₼ per employee per month, at least 50 places" comes from the B2B pricing model (`[PROPOSED]`); confirm before deploy.
- Page promises still to confirm: reply within 2 working days, online intro session, ready internal announcement texts.
- No customer logos or testimonials until there are real, approved ones.
