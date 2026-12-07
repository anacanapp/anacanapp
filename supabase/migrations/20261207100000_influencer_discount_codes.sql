-- Influencer discount codes (owner 2026-12-07): a code unlocks a discounted Premium price in the paywall and the
-- purchase that follows is attributed to the code. Unlike QR campaigns (promo_campaigns: free Premium), a discount
-- code gives no Premium by itself: it points the app at a separate RevenueCat offering whose store products carry the
-- lower price. App Store / Google Play fix the price, so every discount needs its own store products in that offering
-- (docs/DISCOUNT_CODES.md). Admins create and switch codes in Admin › Kommersiya › Endirim kodları.
--
-- Relations (both CDC + writer guard, RLS on, no client table grants; access only through the RPCs below):
--   discount_campaigns     code, title shown to the user, partner (influencer), RevenueCat offering, limits, window
--   discount_applications  one row per user and code: who unlocked the price and when
-- Attribution: the paywall sends purchase intents with source 'influencer:<code>' (lower case), so
-- premium_purchase_record_v1 stores that source on the purchase; the admin list reads premium_purchases.
-- A code is unique across both kinds: discount codes and QR campaign codes share one input in the app.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';

DO $$
BEGIN
  IF to_regclass('_anacan_gcp_migration.guarded_relations') IS NULL THEN RAISE EXCEPTION 'DISCOUNT_GUARD_CATALOG_MISSING'; END IF;
  IF to_regclass('public.promo_campaigns') IS NULL THEN RAISE EXCEPTION 'DISCOUNT_NEEDS_PROMO_QR (apply 20261121090000_promo_qr_campaigns.sql first)'; END IF;
  IF to_regclass('public.premium_purchases') IS NULL THEN RAISE EXCEPTION 'DISCOUNT_NEEDS_PREMIUM_FUNNEL (apply 20261125150000_premium_funnel_in_app_epoint.sql first)'; END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.discount_campaigns (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text NOT NULL UNIQUE CHECK (code ~ '^[A-Z0-9][A-Z0-9-]{2,31}$'),
  title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 80),
  partner_name text CHECK (partner_name IS NULL OR length(btrim(partner_name)) BETWEEN 1 AND 80),
  offering_id text NOT NULL CHECK (offering_id ~ '^[A-Za-z0-9_.-]{1,64}$'),
  percent_off integer CHECK (percent_off IS NULL OR percent_off BETWEEN 1 AND 95),
  eligibility text NOT NULL DEFAULT 'everyone' CHECK (eligibility IN ('new_users', 'everyone')),
  new_user_days integer NOT NULL DEFAULT 7 CHECK (new_user_days BETWEEN 1 AND 90),
  max_uses integer CHECK (max_uses IS NULL OR max_uses BETWEEN 1 AND 1000000),
  starts_at timestamptz NOT NULL DEFAULT now(),
  ends_at timestamptz,
  is_active boolean NOT NULL DEFAULT true,
  notes text CHECK (notes IS NULL OR length(notes) <= 1000),
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (ends_at IS NULL OR ends_at > starts_at)
);

CREATE TABLE IF NOT EXISTS public.discount_applications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  campaign_id uuid NOT NULL REFERENCES public.discount_campaigns(id) ON DELETE CASCADE,
  user_id uuid NOT NULL,
  applied_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (campaign_id, user_id)
);
CREATE INDEX IF NOT EXISTS discount_applications_user_idx ON public.discount_applications (user_id, applied_at DESC);

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['discount_campaigns', 'discount_applications'] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC, anon, authenticated', t);
    EXECUTE format('GRANT ALL ON public.%I TO service_role', t);
    INSERT INTO _anacan_gcp_migration.guarded_relations (schema_name, table_name, primary_key) VALUES ('public', t, ARRAY['id']) ON CONFLICT DO NOTHING;
    EXECUTE format('DROP TRIGGER IF EXISTS anacan_gcp_writer_guard ON public.%I', t);
    EXECUTE format('DROP TRIGGER IF EXISTS anacan_gcp_change ON public.%I', t);
    EXECUTE format('DROP TRIGGER IF EXISTS anacan_gcp_truncate ON public.%I', t);
    EXECUTE format('CREATE TRIGGER anacan_gcp_writer_guard BEFORE INSERT OR DELETE OR UPDATE OR TRUNCATE ON public.%I FOR EACH STATEMENT EXECUTE FUNCTION _anacan_gcp_migration.guard_write()', t);
    EXECUTE format('CREATE TRIGGER anacan_gcp_change AFTER INSERT OR DELETE OR UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION _anacan_gcp_migration.capture_change()', t);
    EXECUTE format('CREATE TRIGGER anacan_gcp_truncate AFTER TRUNCATE ON public.%I FOR EACH STATEMENT EXECUTE FUNCTION _anacan_gcp_migration.capture_change()', t);
  END LOOP;
END $$;

-- ───────────── one code namespace ─────────────
-- The app sends any typed or linked code to one place, so a QR campaign and a discount may never share a code.
CREATE OR REPLACE FUNCTION public._discount_code_clash()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF TG_TABLE_NAME = 'discount_campaigns' AND EXISTS (SELECT 1 FROM public.promo_campaigns WHERE code = NEW.code) THEN
    RAISE EXCEPTION 'DISCOUNT_CODE_TAKEN' USING ERRCODE = '23505';
  END IF;
  IF TG_TABLE_NAME = 'promo_campaigns' AND EXISTS (SELECT 1 FROM public.discount_campaigns WHERE code = NEW.code) THEN
    RAISE EXCEPTION 'PROMO_CODE_TAKEN' USING ERRCODE = '23505';
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS discount_code_clash ON public.discount_campaigns;
CREATE TRIGGER discount_code_clash BEFORE INSERT OR UPDATE OF code ON public.discount_campaigns FOR EACH ROW EXECUTE FUNCTION public._discount_code_clash();
DROP TRIGGER IF EXISTS discount_code_clash ON public.promo_campaigns;
CREATE TRIGGER discount_code_clash BEFORE INSERT OR UPDATE OF code ON public.promo_campaigns FOR EACH ROW EXECUTE FUNCTION public._discount_code_clash();

-- ───────────── helpers ─────────────
CREATE OR REPLACE FUNCTION public._discount_source(p_code text)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = pg_catalog, public AS $$
  SELECT 'influencer:' || lower(p_code)
$$;

CREATE OR REPLACE FUNCTION public._discount_used(p_campaign uuid)
RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT count(*)::integer FROM public.discount_applications WHERE campaign_id = p_campaign
$$;

CREATE OR REPLACE FUNCTION public._discount_state(c public.discount_campaigns)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT CASE
    WHEN NOT c.is_active THEN 'inactive'
    WHEN c.starts_at > now() THEN 'not_started'
    WHEN c.ends_at IS NOT NULL AND c.ends_at <= now() THEN 'expired'
    WHEN c.max_uses IS NOT NULL AND public._discount_used(c.id) >= c.max_uses THEN 'full'
    ELSE 'active'
  END
$$;

-- What the app needs to show and use the discount. Never the partner name or notes.
CREATE OR REPLACE FUNCTION public._discount_card(c public.discount_campaigns)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT jsonb_build_object('kind', 'discount', 'code', c.code, 'title', c.title, 'offering_id', c.offering_id,
    'percent_off', c.percent_off, 'ends_at', c.ends_at, 'source', public._discount_source(c.code))
$$;

-- ───────────── public / user RPCs ─────────────
-- Anon too: is this a discount code and is it usable? `{state: 'not_found'}` for anything else (QR codes included).
CREATE OR REPLACE FUNCTION public.discount_campaign_public_v1(p_code text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.discount_campaigns;
BEGIN
  SELECT * INTO c FROM public.discount_campaigns WHERE code = upper(btrim(coalesce(p_code, '')));
  IF NOT FOUND THEN RETURN jsonb_build_object('state', 'not_found'); END IF;
  RETURN jsonb_build_object('state', public._discount_state(c), 'code', c.code, 'title', c.title,
    'percent_off', c.percent_off, 'eligibility', c.eligibility, 'ends_at', c.ends_at);
END $$;

-- The signed-in user unlocks the price. Applying the same code again is free and does not count twice, even when
-- the code is full by now. Errors: DISCOUNT_USER, DISCOUNT_NOT_FOUND, DISCOUNT_<STATE>, DISCOUNT_NOT_NEW_USER.
CREATE OR REPLACE FUNCTION public.discount_apply_v1(p_code text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE uid uuid := auth.uid(); c public.discount_campaigns; st text; created timestamptz;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION 'DISCOUNT_USER' USING ERRCODE = '42501'; END IF;
  SELECT * INTO c FROM public.discount_campaigns WHERE code = upper(btrim(coalesce(p_code, ''))) FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'DISCOUNT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  st := public._discount_state(c);
  IF EXISTS (SELECT 1 FROM public.discount_applications WHERE campaign_id = c.id AND user_id = uid) THEN
    IF st NOT IN ('active', 'full') THEN RAISE EXCEPTION 'DISCOUNT_%', upper(st) USING ERRCODE = '22023'; END IF;
    UPDATE public.discount_applications SET applied_at = now() WHERE campaign_id = c.id AND user_id = uid;
    RETURN public._discount_card(c);
  END IF;
  IF st <> 'active' THEN RAISE EXCEPTION 'DISCOUNT_%', upper(st) USING ERRCODE = '22023'; END IF;
  IF c.eligibility = 'new_users' THEN
    SELECT u.created_at INTO created FROM auth.users u WHERE u.id = uid;
    IF created IS NULL OR created < now() - make_interval(days => c.new_user_days) THEN
      RAISE EXCEPTION 'DISCOUNT_NOT_NEW_USER' USING ERRCODE = '22023';
    END IF;
  END IF;
  INSERT INTO public.discount_applications (campaign_id, user_id) VALUES (c.id, uid);
  RETURN public._discount_card(c);
END $$;

-- The user's discount for the paywall: the latest code applied in the last 30 days whose campaign is still on and in
-- its window (a code that filled up after this user applied it still counts). NULL when there is none.
CREATE OR REPLACE FUNCTION public.discount_my_active_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE uid uuid := auth.uid(); c public.discount_campaigns;
BEGIN
  IF uid IS NULL THEN RETURN NULL; END IF;
  SELECT dc.* INTO c FROM public.discount_applications a JOIN public.discount_campaigns dc ON dc.id = a.campaign_id
   WHERE a.user_id = uid AND a.applied_at > now() - interval '30 days'
     AND public._discount_state(dc) IN ('active', 'full')
   ORDER BY a.applied_at DESC LIMIT 1;
  IF NOT FOUND THEN RETURN NULL; END IF;
  RETURN public._discount_card(c);
END $$;

-- ───────────── admin ─────────────
CREATE OR REPLACE FUNCTION public._discount_require_admin()
RETURNS void LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_role(auth.uid(), 'admin'::public.app_role) THEN RAISE EXCEPTION 'ADMIN_ONLY' USING ERRCODE = '42501'; END IF;
END $$;

-- Per code: applications, attributed first purchases, their revenue per currency and the renewals of those buyers.
CREATE OR REPLACE FUNCTION public.discount_admin_list_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._discount_require_admin();
  RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'id', c.id, 'code', c.code, 'title', c.title, 'partner_name', c.partner_name, 'offering_id', c.offering_id,
      'percent_off', c.percent_off, 'eligibility', c.eligibility, 'new_user_days', c.new_user_days, 'max_uses', c.max_uses,
      'starts_at', c.starts_at, 'ends_at', c.ends_at, 'is_active', c.is_active, 'notes', c.notes, 'created_at', c.created_at,
      'state', public._discount_state(c), 'source', public._discount_source(c.code),
      'applied', public._discount_used(c.id),
      'purchases', (SELECT count(*) FROM public.premium_purchases p WHERE p.source = public._discount_source(c.code) AND p.provider <> 'promo'),
      'buyers', (SELECT count(DISTINCT p.user_id) FROM public.premium_purchases p WHERE p.source = public._discount_source(c.code) AND p.provider <> 'promo'),
      'revenue', (SELECT coalesce(jsonb_object_agg(x.currency, x.total), '{}'::jsonb) FROM (
          SELECT coalesce(p.currency, 'XXX') AS currency, sum(coalesce(p.amount, 0)) AS total FROM public.premium_purchases p
          WHERE p.source = public._discount_source(c.code) AND p.provider <> 'promo' GROUP BY 1) x),
      'renewals', (SELECT count(*) FROM public.premium_purchases r WHERE r.source = 'renewal' AND r.user_id IN (
          SELECT p.user_id FROM public.premium_purchases p WHERE p.source = public._discount_source(c.code) AND p.provider <> 'promo')),
      'last_purchase_at', (SELECT max(p.created_at) FROM public.premium_purchases p WHERE p.source = public._discount_source(c.code) AND p.provider <> 'promo'))
    ORDER BY c.created_at DESC), '[]'::jsonb) FROM public.discount_campaigns c);
END $$;

CREATE OR REPLACE FUNCTION public.discount_admin_save_v1(p_id uuid, p_data jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE v_id uuid; v_code text := upper(btrim(coalesce(p_data->>'code', '')));
BEGIN
  PERFORM public._discount_require_admin();
  IF p_id IS NULL THEN
    INSERT INTO public.discount_campaigns (code, title, partner_name, offering_id, percent_off, eligibility, new_user_days, max_uses,
      starts_at, ends_at, is_active, notes, created_by)
    VALUES (v_code, btrim(coalesce(p_data->>'title', '')), nullif(btrim(coalesce(p_data->>'partner_name', '')), ''),
      btrim(coalesce(p_data->>'offering_id', '')), nullif(p_data->>'percent_off', '')::integer,
      coalesce(p_data->>'eligibility', 'everyone'), coalesce((p_data->>'new_user_days')::integer, 7), nullif(p_data->>'max_uses', '')::integer,
      coalesce(nullif(p_data->>'starts_at', '')::timestamptz, now()), nullif(p_data->>'ends_at', '')::timestamptz,
      coalesce((p_data->>'is_active')::boolean, true), nullif(btrim(coalesce(p_data->>'notes', '')), ''), auth.uid())
    RETURNING id INTO v_id;
  ELSE
    -- The code is in the influencer's posts and links, so it never changes after creation.
    UPDATE public.discount_campaigns SET title = btrim(coalesce(p_data->>'title', title)),
      partner_name = CASE WHEN p_data ? 'partner_name' THEN nullif(btrim(coalesce(p_data->>'partner_name', '')), '') ELSE partner_name END,
      offering_id = coalesce(nullif(btrim(coalesce(p_data->>'offering_id', '')), ''), offering_id),
      percent_off = CASE WHEN p_data ? 'percent_off' THEN nullif(p_data->>'percent_off', '')::integer ELSE percent_off END,
      eligibility = coalesce(p_data->>'eligibility', eligibility), new_user_days = coalesce((p_data->>'new_user_days')::integer, new_user_days),
      max_uses = CASE WHEN p_data ? 'max_uses' THEN nullif(p_data->>'max_uses', '')::integer ELSE max_uses END,
      starts_at = coalesce(nullif(p_data->>'starts_at', '')::timestamptz, starts_at),
      ends_at = CASE WHEN p_data ? 'ends_at' THEN nullif(p_data->>'ends_at', '')::timestamptz ELSE ends_at END,
      is_active = coalesce((p_data->>'is_active')::boolean, is_active),
      notes = CASE WHEN p_data ? 'notes' THEN nullif(btrim(coalesce(p_data->>'notes', '')), '') ELSE notes END,
      updated_at = now()
    WHERE id = p_id RETURNING id INTO v_id;
    IF v_id IS NULL THEN RAISE EXCEPTION 'DISCOUNT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  END IF;
  RETURN v_id;
END $$;

-- Who applied a code and whether they bought (latest 500).
CREATE OR REPLACE FUNCTION public.discount_admin_applications_v1(p_campaign uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE src text;
BEGIN
  PERFORM public._discount_require_admin();
  SELECT public._discount_source(code) INTO src FROM public.discount_campaigns WHERE id = p_campaign;
  RETURN (SELECT coalesce(jsonb_agg(x ORDER BY x->>'applied_at' DESC), '[]'::jsonb) FROM (
    SELECT jsonb_build_object('id', a.id, 'user_id', a.user_id, 'applied_at', a.applied_at, 'name', pr.name, 'email', u.email,
      'purchased_at', (SELECT min(p.created_at) FROM public.premium_purchases p WHERE p.user_id = a.user_id AND p.source = src AND p.provider <> 'promo'),
      'plan', (SELECT p.plan FROM public.premium_purchases p WHERE p.user_id = a.user_id AND p.source = src AND p.provider <> 'promo' ORDER BY p.created_at LIMIT 1)) AS x
    FROM public.discount_applications a
    LEFT JOIN public.profiles pr ON pr.user_id = a.user_id
    LEFT JOIN auth.users u ON u.id = a.user_id
    WHERE a.campaign_id = p_campaign
    ORDER BY a.applied_at DESC LIMIT 500) s);
END $$;

-- ───────────── grants ─────────────
DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY['_discount_code_clash()', '_discount_used(uuid)', '_discount_state(public.discount_campaigns)',
    '_discount_card(public.discount_campaigns)', 'discount_campaign_public_v1(text)', 'discount_apply_v1(text)', 'discount_my_active_v1()',
    '_discount_require_admin()', 'discount_admin_list_v1()', 'discount_admin_save_v1(uuid,jsonb)', 'discount_admin_applications_v1(uuid)'] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION public.%s FROM PUBLIC, anon, authenticated', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION public.%s TO service_role', f);
  END LOOP;
  GRANT EXECUTE ON FUNCTION public.discount_campaign_public_v1(text) TO anon, authenticated;
  GRANT EXECUTE ON FUNCTION public.discount_apply_v1(text) TO authenticated;
  GRANT EXECUTE ON FUNCTION public.discount_my_active_v1() TO authenticated;
  GRANT EXECUTE ON FUNCTION public.discount_admin_list_v1() TO authenticated;
  GRANT EXECUTE ON FUNCTION public.discount_admin_save_v1(uuid, jsonb) TO authenticated;
  GRANT EXECUTE ON FUNCTION public.discount_admin_applications_v1(uuid) TO authenticated;
END $$;

DO $$
BEGIN
  IF (SELECT count(*) FROM _anacan_gcp_migration.guarded_relations WHERE schema_name = 'public' AND table_name IN ('discount_campaigns', 'discount_applications')) <> 2
     OR (SELECT count(*) FROM pg_trigger tg JOIN pg_class c ON c.oid = tg.tgrelid JOIN pg_namespace n ON n.oid = c.relnamespace
          WHERE n.nspname = 'public' AND c.relname IN ('discount_campaigns', 'discount_applications')
            AND tg.tgname IN ('anacan_gcp_writer_guard', 'anacan_gcp_change', 'anacan_gcp_truncate')) <> 6 THEN
    RAISE EXCEPTION 'DISCOUNT_GUARD_ENROLLMENT_INCOMPLETE';
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
