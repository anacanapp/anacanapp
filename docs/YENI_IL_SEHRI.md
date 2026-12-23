# Yeni il sehri (2026-12-22 to 2027-01-07, Baku time)

New Year Premium campaign on the website and in the app. Same mechanics and prices as Mərcan Cümə (see `MERCAN_CUME.md`).

- Prices: yearly $9.99 / 16.99 AZN (−67%), monthly $1.99 / 3.39 AZN (−50%).
- Page: `public/website/premium/yeni-il/` (az, en, ru, tr; kk/uz/ky get ru). Before 2026-12-21T20:00Z the page shows a
  countdown and the buttons are disabled; after the end it shows the ended state.
- Art: `yeni-il/img/` generated with Vertex (Gemini image) on 2026-12-20: hero (wide/tall), festive Ritm, Tumurcuq,
  Qucaq, gifts, og.jpg.
- Banners: `scripts/banners/yeni-il/render-yeni-il-banners.mjs` → `yeni-il/banners/<design>-<lang>[-wide].webp`
  (coral / peach / light × 4 languages, 1200×500 app and 2240×320 website).
- Bank returns: `premium/kampaniya/` forwards to the page between 2026-12-22 and 2027-01-08.
- Server: migration `20261222000000_yeni_il_sehri_campaign.sql` (applied 2026-12-20): `web_premium_campaign`
  `yeniil-2027`, `dodo_campaign` (codes YENIIL / YENIILAY), 20 app banners, book banners paused until the end.

## Before launch (owner)

1. Create Dodo discount codes `YENIIL` (yearly, 66.69% off) and `YENIILAY` (monthly, 50.13% off), expiring
   2027-01-07T19:59:59Z.
2. Deploy the website (gateway / website runtime) so the page, images and banners are live.
3. Apply the migration (it checks itself: `YENIIL_CAMPAIGN_NOT_SET`, `YENIIL_BANNERS_COUNT`).
4. Optional: lower store prices for the same window if the in-app paywall should also be discounted.

Nothing has to be switched off at the end: the campaign, codes and banners all carry the end date.

## Deploy (2026-12-20)
- Gateway `sha256:e4d8a768…` (tag `gateway-yeniil-202612200933`, FROM `bf342979…`; plan
  `/home/anacan-runner/yeniil-web-plan.json`, rollback `rollback-yeniil-web-plan.json` → `bf342979…`). Yeni il page,
  images, banners and `kampaniya.js?v=14` in both nginx roots; short links `/website/premium/yeni-il` and
  `/website/premium/yeni-il/` 301 to `index.html`. Canary `nginx -t` on the `anacan` network passed before the swap.
  Website runtime unchanged (no React change).
- Migration applied: `web_premium_campaign` = `yeniil-2027` (`web_premium_campaign_v1()` reports inactive until
  2026-12-21T20:00Z), `dodo_campaign` set, 20 banners (4 per placement) in the campaign window; previous value kept in
  `web_premium_campaign_before_yeniil`.
- Still open: Dodo codes `YENIIL` / `YENIILAY` (owner, Dodo dashboard). Until they exist, foreign (USD) checkouts
  show an error; Epoint (AZN) works without them.
- Redesign live (2026-12-20): gateway `sha256:690bf2fa…` (tag `gateway-yeniil4-…`, FROM `e4d8a768…`; plan
  `yeniil4-web-plan.json`, rollback `rollback-yeniil4-web-plan.json` → `e4d8a768…`). Centred headings, list-style
  features on phones, festive stage characters (`img/ch-*-t.webp`), FAQ beside the gifts on desktop; the price math
  section ("Hesab sadədir") removed at the owner's request. `yeni-il.css?v=4` / `yeni-il.js?v=4`.
- Home-page banner live (2026-12-20): `src/website/CampaignYeniIl.tsx` (coral, above the home hero; az/en/ru/tr,
  kk/uz/ky → ru, others → en; shown 2026-12-21T20:00Z to 2027-01-07T19:59:59Z). Website runtime `sha256:e16f78f6…`
  (FROM `e88ea1e2…`, rollback `website-runtime-plan.before-yeniil.json`), gateway `sha256:e2cf5fc4…` (FROM `690bf2fa…`
  + website assets `index-DPVn0xLS.js`; plan `yeniil5-web-plan.json`, rollback `rollback-yeniil5-web-plan.json`).
- Journal banner live (2026-12-20): `<CampaignYeniIlBanner slot="journal"/>` (peach) in `src/website/Journal.tsx`.
  Website runtime `sha256:249952ea…` (FROM `e16f78f6…`, rollback `website-runtime-plan.before-yeniil2.json`), gateway
  `sha256:f208e00e…` (FROM `e2cf5fc4…` + website assets `index-QWWGPoNl.js`; plan `yeniil6-web-plan.json`, rollback
  `rollback-yeniil6-web-plan.json`). Checked live with the date set to 25 Dec: `peach-az` shows on /az/jurnal/.
