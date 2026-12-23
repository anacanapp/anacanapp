-- Yeni il sehri (New Year 2027). Owner 2026-12-20: "Yeni il kampaniyası", same prices as Mərcan Cümə, name
-- "Yeni il sehri", 22 December 2026 00:00 → 7 January 2027 23:59:59 Baku (2026-12-21T20:00Z → 2027-01-07T19:59:59Z).
--   * app_settings.web_premium_campaign: 'yeniil-2027' in that window, Epoint AZN yearly 16.99 (was 50.98) and monthly
--     3.39 (was 6.78) = $9.99 / $1.99 at the page's display rate 1 USD = 1.70 AZN. Subscribers keep the price on every
--     renewal until they cancel (existing rule). The previous value is kept in web_premium_campaign_before_yeniil.
--   * app_settings.dodo_campaign: {campaign 'yeniil', codes yearly YENIIL / monthly YENIILAY, page, window} for the
--     Dodo (USD) checkout of foreign visitors. The two codes must exist in the Dodo dashboard before this runs
--     (YENIIL 66.69% off the yearly product, YENIILAY 50.13% off the monthly product, every renewal, expiring
--     2027-01-07T19:59:59Z); without them dodo-checkout refuses the campaign checkout (never full price).
--   * In-app banners: 3 designs × 4 page languages (az, en, ru, tr) on 5 placements (home_top coral; tools_top +
--     community_top peach; profile_top + ai_chat_top light), external link to the page in the banner's language.
--     Russian also serves kk, uz and ky; English serves every other language. Free users only, same window.
--     Images ship with the website (anacan.az/website/premium/yeni-il/banners/). PDF book banners on the same
--     placements pause until the campaign ends.
-- app_settings and banners are CDC enrolled and writer guarded; data only. Applied 2026-12-20 with the owner's go-ahead.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '60s';

DO $$
BEGIN
  IF (SELECT count(*) FROM _anacan_gcp_migration.guarded_relations WHERE schema_name = 'public' AND table_name IN ('app_settings', 'banners')) <> 2 THEN
    RAISE EXCEPTION 'YENIIL_GUARD_MISSING';
  END IF;
END $$;

INSERT INTO public.app_settings (key, value, description)
SELECT 'web_premium_campaign_before_yeniil', value, 'web_premium_campaign before Yeni il sehri (2026-12-22), for rollback'
  FROM public.app_settings WHERE key = 'web_premium_campaign'
ON CONFLICT (key) DO NOTHING;

UPDATE public.app_settings
   SET value = jsonb_build_object('active', true, 'name', 'yeniil-2027',
                 'starts_at', '2026-12-22T00:00:00+04:00', 'ends_at', '2027-01-07T23:59:59+04:00',
                 'plans', '{"monthly": {"price": 3.39, "was": 6.78}, "yearly": {"price": 16.99, "was": 50.98}}'::jsonb),
       updated_at = now()
 WHERE key = 'web_premium_campaign';

INSERT INTO public.app_settings (key, value, description)
VALUES ('dodo_campaign', '{}'::jsonb, 'Dodo web checkout campaign discount (dodo-checkout)')
ON CONFLICT (key) DO NOTHING;
UPDATE public.app_settings
   SET value = jsonb_build_object('campaign', 'yeniil', 'codes', '{"yearly": "YENIIL", "monthly": "YENIILAY"}'::jsonb,
                 'page', 'https://anacan.az/website/premium/yeni-il/index.html',
                 'starts_at', '2026-12-21T20:00:00Z', 'ends_at', '2027-01-07T19:59:59Z'),
       updated_at = now()
 WHERE key = 'dodo_campaign';

-- Book banners rest during the campaign (they come back by themselves).
UPDATE public.banners
   SET start_date = '2027-01-07T20:00:00Z', updated_at = now()
 WHERE is_active AND link_url = '/books'
   AND placement IN ('home_top', 'tools_top', 'community_top', 'profile_top', 'ai_chat_top')
   AND (start_date IS NULL OR start_date < '2027-01-07T20:00:00Z');

INSERT INTO public.banners (title, title_az, image_url, link_type, link_url, placement, banner_type, is_active, sort_order,
                            target_languages, audience_tiers, creative_options, start_date, end_date)
SELECT 'Yeni il sehri ' || l.lang || ' ' || p.placement, 'Yeni il sehri',
       'https://anacan.az/website/premium/yeni-il/banners/' || p.design || '-' || l.lang || '.webp',
       'external',
       'https://anacan.az/website/premium/yeni-il/index.html?lang=' || l.lang
         || '&utm_source=app&utm_medium=banner&utm_campaign=yeniil&utm_content=' || p.placement,
       p.placement, 'image', true, -10,
       l.serves,
       NULL, '{"server_tiers": ["free"]}'::jsonb, '2026-12-21T20:00:00Z', '2027-01-07T19:59:59Z'
  FROM (VALUES ('az', ARRAY['az']),
               ('ru', ARRAY['ru', 'kk', 'uz', 'ky']),
               ('tr', ARRAY['tr']),
               ('en', ARRAY['en', 'et', 'tk', 'uk', 'de', 'ar', 'ka', 'zh', 'id', 'fr', 'es', 'pt', 'vi', 'hi', 'ja', 'ko', 'pl', 'nl', 'sv'])
       ) AS l(lang, serves)
 CROSS JOIN (VALUES ('home_top', 'coral'), ('tools_top', 'peach'), ('community_top', 'peach'),
                    ('profile_top', 'light'), ('ai_chat_top', 'light')) AS p(placement, design)
 WHERE NOT EXISTS (SELECT 1 FROM public.banners b
                    WHERE b.image_url LIKE '%/yeni-il/banners/' || p.design || '-' || l.lang || '.webp' AND b.placement = p.placement);

DO $$
BEGIN
  IF (SELECT value #>> '{plans,yearly,price}' FROM public.app_settings WHERE key = 'web_premium_campaign')::numeric <> 16.99
     OR (SELECT value ->> 'name' FROM public.app_settings WHERE key = 'web_premium_campaign') <> 'yeniil-2027' THEN
    RAISE EXCEPTION 'YENIIL_CAMPAIGN_NOT_SET';
  END IF;
  IF (SELECT count(*) FROM public.banners WHERE image_url LIKE '%/premium/yeni-il/banners/%') <> 20 THEN
    RAISE EXCEPTION 'YENIIL_BANNERS_COUNT';
  END IF;
END $$;

COMMIT;
