# Influencer discount codes

An influencer shares a code such as `LEYLA20`. A person who enters it sees a lower Premium price on the app paywall,
and every purchase they make after that is attributed to the code. This sits next to the QR gift campaigns
(`docs/PROMO_QR.md`), which give free Premium instead of a lower price.

Admins manage codes in **Admin › Kommersiya › Endirim kodları** (`/admin/discount-codes`).

## How the price is lowered

App Store and Google Play set subscription prices. The app cannot change a store price on its own, so each discount level
uses its own store products:

| Step | Where | Who |
|---|---|---|
| 1. Create discounted subscription products, e.g. `com.atlasoon.anacan.premium.yearly.influencer20` and `…monthly.influencer20`, in the same subscription group as the regular ones | App Store Connect, Google Play Console | Team |
| 2. Create a RevenueCat offering, e.g. `influencer_20`, with `$rc_annual` and `$rc_monthly` packages that point to those products, attached to the `Anacan LLC Pro` entitlement | RevenueCat dashboard | Team |
| 3. Add each new product id to `REVENUECAT_PRODUCT_PLANS_JSON` (`yearly` / `monthly`). Without this, entitlement sync answers `unknown_product` and the purchase is not confirmed | Functions environment | Team |
| 4. Create the code in the admin page with that offering id | Admin | Marketing |

One offering can serve many codes (all 20% codes can share `influencer_20`). The percent in the admin form is only for
reports: the real price is whatever the store products cost.

Apple also offers its own one-time offer codes. They are not used here, because they are entered in the App Store, not
in the app, and they do not tell us which influencer sent the person.

## Flow in the app

1. The person enters the code in any code field (signup, **Profil › Hədiyyə kodu**) or opens
   `https://app.anacan.az/h/<CODE>`. Discount and QR gift codes share these inputs and one namespace: a code exists in
   only one of the two tables (trigger `discount_code_clash`).
2. `redeemCode` (`app/lib/features/commerce/promo/discount_codes.dart`) asks `discount_campaign_public_v1`.
   - A discount code is applied with `discount_apply_v1`, which returns the card `{code, title, offering_id, source, …}`.
   - Anything else goes to `promo-redeem` as before. If the lookup itself fails (older backend, network), the code
     is also treated as a QR gift, so gifts keep working.
3. The card is saved per user (`LocalStore` `anacan:discount`, 30 days) in `activeDiscountProvider`.
   `PromoRedeemer` refreshes it from `discount_my_active_v1` on sign-in and at app start.
4. `PaywallCore` and the onboarding paywall show the offering's packages instead of `pricing_2026`, a line with the
   code, and today's regular price struck through. Today's regular price is the first-year price when the person is
   eligible for it, never the renewal price, so the saving shown is never larger than the real one.
5. The purchase intent uses source `influencer:<code lowercase>`. `premium_purchase_record_v1` copies the latest intent
   within 48 hours to `premium_purchases.source`, so the admin page can count purchases, buyers, first-payment revenue
   and renewals per code.

Safety rules:

- If the store response has no packages for the offering (not set up yet, or a store problem), the paywall shows the
  regular prices and no discount line. A code can never empty the paywall.
- The onboarding offer screen (`mode = offer`) keeps its own offer. Only the paywall mode uses the discount.
- The web app has no store purchase, so discount codes have no effect there.

## Rules on the server

Migration `supabase/migrations/20261207100000_influencer_discount_codes.sql` (with its `.cdc.json`):

- `discount_campaigns` and `discount_applications` are guard-enrolled with CDC.
- A code can be limited to new accounts (`new_user_days`), to a number of people (`max_uses`) and to a date window.
- Applying again is free and still works when the limit is full, so a person never loses a price they already got.
- An application counts for 30 days. Switching a code off removes the discount from the paywall at the next refresh.
- The code never changes after creation, because it is printed in posts and links.
- `discount_campaign_public_v1` never shows the partner name or the offering id.

Test: `supabase/tests/influencer_discount_codes.sql` prints `DISCOUNT_CODES_OK`.

## Deploy checklist

1. Apply the migration with the standard runner. It refuses to run without the guard catalog, `promo_campaigns` or
   `premium_purchases`, and checks 2 relations and 6 triggers.
2. Run the SQL test against a copy.
3. Release the app build. Older app builds ignore discount codes: for them the code reads as "not found".
4. For each discount level, do store steps 1–3 above before creating codes for it.

## Limits

- Store price tiers decide the exact discounted price; the percent is rounded to the nearest tier.
- A person who already has an active store subscription keeps it; the discount is for new purchases.
- Attribution is last-touch within 48 hours of the purchase intent. A purchase made later from another paywall
  source counts for that source.
- Revenue is shown per store currency, before store fees and taxes.
