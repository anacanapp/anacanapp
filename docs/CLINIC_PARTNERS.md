# Clinic partners (Sağlam Ailə offer)

What the B2B offer to a clinic shows, and where each piece lives.

## 1. Clinic logo next to its doctors (community)

- Tables `partner_clinics` (name, https logo, active switch) and `partner_clinic_doctors` (one clinic per account),
  migration `supabase/migrations/20261223100000_clinic_partners.sql`, test `supabase/tests/clinic_partners.sql`.
- App: `app/lib/features/clinics/clinic_label.dart`. Next to a professional badge (Ginekoloq / Pediatr / Ekspert) only
  the logo shows on a small white tile; elsewhere a pill with the logo and the clinic name. Wired with the Supermama
  label in `app/lib/app/app_wiring.dart` (`communityAuthorLabelsSlot`).
- Admin (SQL editor or a later admin page), admin role required:
  - `select clinic_admin_save_v1(null, '{"name":"Sağlam Ailə","logo_url":"https://.../logo.png"}');` returns the id
  - `select clinic_admin_set_doctor_v1('<clinic id>', '<doctor user id>', true);` (false removes)
  - `select clinic_admin_save_v1('<clinic id>', '{"is_active":false}');` hides every label of the clinic
  - `select clinic_admin_list_v1();`
- Until the migration is applied the app shows no clinic labels and logs no error.

## 2. Clinic Premium gift codes

- A QR gift campaign (docs/PROMO_QR.md) with `sponsor_name` and `sponsor_logo_url`, set in Admin → QR kampaniyalar.
- `promo-redeem` returns the sponsor; the app then opens a gift coupon card ("Sağlam Ailə sizə hədiyyə etdi",
  duration, both logos) instead of the toast: `app/lib/features/commerce/promo/promo_gift_card.dart`.
- The clinic report is the campaign's `granted` count (no personal data).

## 3. USM / gynaecologist lead pages

No new code: these are brand lead forms (`app/lib/features/banners/lead_form.dart`, targeting by stage and week in
`brand_targeting.dart`), configured in the admin with the clinic as sponsor, its questions and the consent text.

## Rollout

1. Apply the migration (needs the owner's approval), then redeploy the `promo-redeem` function.
2. Add the clinic, its logo and its doctors; create the gift campaign with the sponsor fields.

## Deploy (2026-12-23)

- Migration `20261223100000_clinic_partners.sql` applied with `run-sql.py` on anacan-gcp-candidate (passed; 2 relations
  enrolled in `guarded_relations`, `promo_campaigns.sponsor_name` / `sponsor_logo_url` present).
- Functions `d02c5aba…` (FROM `c3d398f9…`, promo-redeem `index.ts` only) via `/root/functions-clinic.py`; the previous
  container is kept as `anacan-functions-before-cai5-1798013711`, env unchanged.
- Gateway `32f589fc…` (FROM `f208e00e…`, app-i18n only: Flutter copy packs incl. `seasonal`); plan `i18nny-web-plan.json`,
  rollback `rollback-i18nny-web-plan.json`.
- Not deployed: the web admin sponsor fields (`AdminPromoQr`); until the web app is rebuilt, sponsor name and logo are set in SQL.
