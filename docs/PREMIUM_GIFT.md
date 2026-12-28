# Premium gift from the website

Owner request 2026-12-28: anyone can buy Anacan Premium as a gift on anacan.az, pay with Epoint (AZN) and send the code.

Page: `https://anacan.az/website/premium/hediyye/` (az, en, ru, tr; `?lang=`).

## Flow

1. The giver chooses the plan: 1 month or 1 year.
   - The price is the offer the website sells at the moment, from `web_premium_offer_v1`: the running campaign, or the standard `web_premium_epoint` price.
   - The server sets the price; the page only shows it.
2. The giver decorates the card. Every field is optional:
   - "Kimə" (recipient name, up to 40 characters);
   - "Kimdən" (giver name, 2 to 40 characters);
   - a message (up to 240 characters);
   - one of four colours: coral, night, mint, gold.
3. The giver enters an e-mail address, accepts `gift-terms-v1` and pays.
   - `premium-gift` POST creates a `premium_gift_orders` row and starts an Epoint `request`.
   - It returns the payment page and a random view key. Only the SHA-256 of the key is stored.
   - The browser keeps the key in `localStorage`.
4. Epoint calls the shared merchant Result URL (`epoint-payment?action=callback`).
   - `isGiftOrder` sends the callback to `applyGiftResult`.
   - `applyGiftResult` confirms the payment with `get-status`, and the paid amount must equal the order amount.
   - Then `premium_gift_issue_v1` creates the code `HEDIYYE-XXXXXXXX`. It is a `promo_campaigns` row with:
     - `gift = true`, `max_uses 1`, eligibility `everyone`;
     - valid for 365 days;
     - `sponsor_name` set to the giver name.
   - The giver receives an e-mail with the code (Customer.io, same sender setup as books; optional `GIFT_EMAIL_FROM`).
5. The bank sends the giver back to `?order=<id>&odenis=ugurlu`. The page polls `premium-gift` GET `?order&k`.
   - A pending order older than 5 seconds is checked with Epoint `get-status` (at most once every 8 s per order), so a late callback never hides a paid gift.
   - The page shows the card with the code. The giver can:
     - copy the code;
     - send it on WhatsApp;
     - share it with the system share sheet;
     - save a 1080×1350 PNG card drawn on a canvas.
6. The recipient redeems the code in the app, with no new build needed:
   - Profil › Hədiyyə kodu, or the link `app.anacan.az/h/<CODE>`;
   - `promo-redeem` grants the RevenueCat promotional entitlement for the plan;
   - the app shows "<giver> sizə hədiyyə etdi" from `sponsor_name`.

## Rules

- A paid gift is outside the "one free campaign per person" rule.
  - `promo_redemptions.gift` is set from the campaign.
  - The unique index `promo_redemptions_one_granted_per_user` now ignores gift rows.
  - A person may receive several gifts, and a clinic or QR campaign still works after a gift.
- A used gift code answers `PROMO_ALREADY_USED`.
- People with an auto-renewing App Store or Google Play subscription are refused by `promo-redeem`, as for every promo code. The code stays valid for 12 months, and the FAQ says so.
- Gift codes are hidden from Admin › QR kampaniyalar (`promo_admin_list_v1` filters `NOT gift`). Orders live in `premium_gift_orders`.
- One-time payment. No card is saved and nothing renews.
- Rate limit: 8 orders per e-mail per hour.
- Text fields are stripped of control and direction marks.

## Files

| Part | File |
|---|---|
| Migration | `supabase/migrations/20261228100000_premium_gift.sql` (+ `.cdc.json`; new relation `premium_gift_orders` CDC + writer guard, RLS on, no client grants; one boolean column on `promo_campaigns` and on `promo_redemptions`) |
| Function | `supabase/functions/premium-gift/index.ts` (public route, website origins only) |
| Result, code and e-mail | `supabase/functions/_shared/premium-gift.ts` |
| Callback hook | `supabase/functions/epoint-payment/index.ts` (before web Premium passes) |
| Page | `public/website/premium/hediyye/` (`index.html`, `hediyye.css`, `hediyye.js`, `img/`) |

Analytics events:
- page: `gift_plan_selected`, `gift_checkout_started`, `gift_checkout_failed`, `gift_paid_viewed`, `gift_code_copied`, `gift_shared`, `gift_card_saved`;
- server: `premium_gift_purchased`.

## Deploy (2026-12-28, owner approved)

- Migration `20261228100000_premium_gift.sql` applied with `run-sql.py` on anacan-gcp-candidate (passed). Checked: `premium_gift_orders`
  enrolled in `guarded_relations` with 3 triggers; `gift` on `promo_campaigns` / `promo_redemptions`; the one-per-user index now
  `WHERE status='granted' AND NOT gift`; anon has no select on the table and no execute on `premium_gift_issue_v1`.
- Functions `0639dde9…` (FROM `d02c5aba…`: catalog route `premium-gift` = public, MAIL env, `ENABLE_EPOINT_PAYMENTS`, GET/POST,
  30/min; `_shared/premium-gift.ts` in SHARED_FILES; `epoint-payment` gift callback) via `/root/functions-gift.py`;
  `ENABLED_FUNCTIONS` gains `premium-gift`, no other env change. Previous container kept as `anacan-functions-before-gift-1798438076`.
- Gateway `142fa658…` (FROM `32f589fc…`): `hediyye/` in both nginx roots, short links `/website/premium/hediyye` and
  `/website/premium/hediyye/` (301 to `index.html`); canary `nginx -t` passed. Plan `hediyye-web-plan.json`, rollback
  `rollback-hediyye-web-plan.json`.
- Live checks: GET `premium-gift` answers `ready: true` with the campaign prices (3.39 / 16.99 AZN); a wrong key answers 404; the
  page loads with no script errors; a real form submit created a pending 3.39 AZN order and redirected to the bank card page
  (not paid). Still open: one real paid purchase and its redemption on a test account.

## Deploy checklist (Google)

Each production step needs the owner's go-ahead.

1. Apply the migration on `anacan-gcp-candidate` with `run-sql.py`.
   - It refuses without the guard catalog or the clinic sponsor columns.
   - It verifies 1 relation and 3 triggers.
2. Functions image:
   - add the `premium-gift` route to `catalog.mjs` as a public route (no user JWT);
   - add `premium-gift` to `ENABLED_FUNCTIONS`;
   - rebuild with the changed `epoint-payment` and the new `_shared/premium-gift.ts`.
   - Keep the `qaygicash-premium`, `cake-checkout`, `corporate-join`, `business-lead` and `promo-redeem` entries.
3. Website: add `website/premium/hediyye/` to both nginx roots in the gateway overlay, with short links `/website/premium/hediyye` and `/website/premium/hediyye/` (301 to `index.html`). Keep a rollback plan.
4. Live checks:
   - GET `premium-gift` answers `ready: true` with the current prices;
   - anon cannot read `premium_gift_orders` or call `premium_gift_issue_v1`;
   - a wrong key answers 404;
   - one real 1-month purchase end to end, then redeem it on a test account.
