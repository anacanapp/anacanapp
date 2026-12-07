-- Influencer discount codes: public card, apply rules, the user's active discount, purchase attribution through the
-- premium funnel, the shared code namespace with QR campaigns, admin RPCs and privileges.
-- Runs in one transaction and rolls back. Prints DISCOUNT_CODES_OK when every check passes.
BEGIN;
SET LOCAL client_min_messages = warning;

DO $$
DECLARE
  u_admin uuid := gen_random_uuid(); u_mom uuid := gen_random_uuid(); u_old uuid := gen_random_uuid(); u_late uuid := gen_random_uuid();
  c_id uuid; c_new uuid; r jsonb; l jsonb; row jsonb; ok boolean;
BEGIN
  INSERT INTO auth.users (id, email, created_at) VALUES (u_admin, 'da@x.az', now()), (u_mom, 'dm@x.az', now()),
    (u_old, 'do@x.az', now() - interval '60 days'), (u_late, 'dl@x.az', now());
  INSERT INTO public.user_roles (user_id, role) VALUES (u_admin, 'admin');

  -- only admins save codes
  PERFORM set_config('request.jwt.claim.sub', u_mom::text, true);
  BEGIN
    PERFORM public.discount_admin_save_v1(NULL, '{"code":"LEYLA","title":"x","offering_id":"influencer_50"}');
    RAISE EXCEPTION 'T1 non-admin saved a code';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  PERFORM set_config('request.jwt.claim.sub', u_admin::text, true);
  c_id := public.discount_admin_save_v1(NULL, '{"code":" leyla ","title":"Leyla ilə -50%","partner_name":"Leyla","offering_id":"influencer_50","percent_off":50,"max_uses":2}');
  IF (SELECT code FROM public.discount_campaigns WHERE id = c_id) <> 'LEYLA' THEN RAISE EXCEPTION 'T2 code not normalised'; END IF;
  c_new := public.discount_admin_save_v1(NULL, '{"code":"NEWONLY","title":"Yeni","offering_id":"influencer_30","eligibility":"new_users","new_user_days":7}');

  -- one namespace with QR campaigns, both ways
  BEGIN
    INSERT INTO public.promo_campaigns (code, title, duration) VALUES ('LEYLA', 'QR', 'monthly');
    RAISE EXCEPTION 'T3 QR campaign took a discount code';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
  INSERT INTO public.promo_campaigns (code, title, duration) VALUES ('QRGIFT', 'QR', 'monthly');
  BEGIN
    PERFORM public.discount_admin_save_v1(NULL, '{"code":"QRGIFT","title":"x","offering_id":"o"}');
    RAISE EXCEPTION 'T4 discount took a QR code';
  EXCEPTION WHEN unique_violation THEN NULL;
  END;
  BEGIN
    PERFORM public.discount_admin_save_v1(NULL, '{"code":"BAD","title":"x","offering_id":"has space"}');
    RAISE EXCEPTION 'T5 bad offering id accepted';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  -- public card: no partner or offering, unknown and QR codes read as not_found
  PERFORM set_config('request.jwt.claim.sub', '', true);
  r := public.discount_campaign_public_v1('leyla');
  IF r->>'state' <> 'active' OR (r->>'percent_off')::int <> 50 OR r ? 'partner_name' OR r ? 'offering_id' THEN RAISE EXCEPTION 'T6 public card: %', r; END IF;
  IF public.discount_campaign_public_v1('QRGIFT')->>'state' <> 'not_found' OR public.discount_campaign_public_v1('NOPE')->>'state' <> 'not_found' THEN
    RAISE EXCEPTION 'T7 unknown code';
  END IF;

  -- anonymous cannot apply
  BEGIN
    PERFORM public.discount_apply_v1('LEYLA');
    RAISE EXCEPTION 'T8 anonymous applied';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  -- apply: card for the paywall, counted once, repeat is free
  PERFORM set_config('request.jwt.claim.sub', u_mom::text, true);
  IF public.discount_my_active_v1() IS NOT NULL THEN RAISE EXCEPTION 'T9 active before apply'; END IF;
  r := public.discount_apply_v1('Leyla');
  IF r->>'offering_id' <> 'influencer_50' OR r->>'source' <> 'influencer:leyla' OR r->>'kind' <> 'discount' OR r ? 'partner_name' THEN
    RAISE EXCEPTION 'T10 apply card: %', r;
  END IF;
  PERFORM public.discount_apply_v1('LEYLA');
  IF public._discount_used(c_id) <> 1 THEN RAISE EXCEPTION 'T11 counted twice'; END IF;
  IF public.discount_my_active_v1()->>'code' <> 'LEYLA' THEN RAISE EXCEPTION 'T12 my active'; END IF;

  -- new-users rule
  PERFORM set_config('request.jwt.claim.sub', u_old::text, true);
  BEGIN
    PERFORM public.discount_apply_v1('NEWONLY');
    RAISE EXCEPTION 'T13 old account used a new-users code';
  EXCEPTION WHEN invalid_parameter_value THEN
    IF SQLERRM <> 'DISCOUNT_NOT_NEW_USER' THEN RAISE; END IF;
  END;
  PERFORM public.discount_apply_v1('LEYLA');

  -- limit reached: a new user is refused, an earlier one keeps the price
  PERFORM set_config('request.jwt.claim.sub', u_late::text, true);
  BEGIN
    PERFORM public.discount_apply_v1('LEYLA');
    RAISE EXCEPTION 'T14 full code applied';
  EXCEPTION WHEN invalid_parameter_value THEN
    IF SQLERRM <> 'DISCOUNT_FULL' THEN RAISE; END IF;
  END;
  IF public.discount_campaign_public_v1('LEYLA')->>'state' <> 'full' THEN RAISE EXCEPTION 'T15 state not full'; END IF;
  PERFORM set_config('request.jwt.claim.sub', u_mom::text, true);
  IF public.discount_apply_v1('LEYLA')->>'code' <> 'LEYLA' OR public.discount_my_active_v1() IS NULL THEN RAISE EXCEPTION 'T16 earlier user lost the price'; END IF;

  -- purchase attribution through the existing funnel
  IF NOT public.premium_purchase_intent_v1('influencer:leyla', 'ios', 'yearly') THEN RAISE EXCEPTION 'T17 intent'; END IF;
  PERFORM set_config('request.jwt.claim.sub', '', true);
  r := public.premium_purchase_record_v1(u_mom, 'app_store', 'com.atlasoon.anacan.premium.yearly.influencer50', 'yearly', 14.99, 'USD', 'rc:D1', 'initial', NULL, now());
  IF r->>'source' <> 'influencer:leyla' THEN RAISE EXCEPTION 'T18 attribution: %', r; END IF;
  PERFORM public.premium_purchase_record_v1(u_mom, 'app_store', 'com.atlasoon.anacan.premium.yearly.influencer50', 'yearly', 29.99, 'USD', 'rc:D2', 'renewal', NULL, now());

  -- admin list and applications
  PERFORM set_config('request.jwt.claim.sub', u_admin::text, true);
  l := public.discount_admin_list_v1();
  SELECT x INTO row FROM jsonb_array_elements(l) x WHERE x->>'code' = 'LEYLA';
  IF (row->>'applied')::int <> 2 OR (row->>'purchases')::int <> 1 OR (row->>'buyers')::int <> 1 OR (row->'revenue'->>'USD')::numeric <> 14.99
     OR (row->>'renewals')::int <> 1 OR row->>'partner_name' <> 'Leyla' OR row->>'state' <> 'full' THEN
    RAISE EXCEPTION 'T19 admin list: %', row;
  END IF;
  l := public.discount_admin_applications_v1(c_id);
  IF jsonb_array_length(l) <> 2 OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(l) x WHERE x->>'user_id' = u_mom::text AND x->>'purchased_at' IS NOT NULL AND x->>'plan' = 'yearly') THEN
    RAISE EXCEPTION 'T20 applications: %', l;
  END IF;

  -- edit keeps the code; switching off hides the discount from the paywall
  PERFORM public.discount_admin_save_v1(c_id, '{"code":"OTHER","is_active":false,"max_uses":""}');
  IF (SELECT code FROM public.discount_campaigns WHERE id = c_id) <> 'LEYLA' OR (SELECT max_uses FROM public.discount_campaigns WHERE id = c_id) IS NOT NULL THEN
    RAISE EXCEPTION 'T21 edit';
  END IF;
  PERFORM set_config('request.jwt.claim.sub', u_mom::text, true);
  IF public.discount_my_active_v1() IS NOT NULL THEN RAISE EXCEPTION 'T22 inactive code still active'; END IF;
  BEGIN
    PERFORM public.discount_apply_v1('LEYLA');
    RAISE EXCEPTION 'T23 inactive code applied';
  EXCEPTION WHEN invalid_parameter_value THEN
    IF SQLERRM <> 'DISCOUNT_INACTIVE' THEN RAISE; END IF;
  END;

  -- an application older than 30 days no longer counts
  PERFORM set_config('request.jwt.claim.sub', u_admin::text, true);
  PERFORM public.discount_admin_save_v1(c_id, '{"is_active":true}');
  UPDATE public.discount_applications SET applied_at = now() - interval '31 days' WHERE campaign_id = c_id AND user_id = u_mom;
  PERFORM set_config('request.jwt.claim.sub', u_mom::text, true);
  IF public.discount_my_active_v1() IS NOT NULL THEN RAISE EXCEPTION 'T24 stale application active'; END IF;

  -- privileges
  IF has_table_privilege('authenticated', 'public.discount_campaigns', 'SELECT') OR has_table_privilege('anon', 'public.discount_applications', 'SELECT')
     OR has_function_privilege('anon', 'public.discount_apply_v1(text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.discount_admin_list_v1()', 'EXECUTE')
     OR NOT has_function_privilege('anon', 'public.discount_campaign_public_v1(text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.discount_my_active_v1()', 'EXECUTE') THEN
    RAISE EXCEPTION 'T25 privileges';
  END IF;
  PERFORM set_config('request.jwt.claim.sub', '', true);
  RAISE WARNING 'DISCOUNT_CODES_OK';
END $$;

ROLLBACK;
