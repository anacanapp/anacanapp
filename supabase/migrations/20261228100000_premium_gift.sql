-- Premium gift from the website (owner 2026-12-28): someone buys 1 month or 1 year of Anacan Premium for another person
-- on anacan.az/website/premium/hediyye/, pays with Epoint (AZN), and receives a one-time gift code plus a gift card to
-- send. The recipient enters the code in the app (Profil › Hədiyyə kodu, or opens app.anacan.az/h/<CODE>); the
-- existing promo-redeem function grants Premium for the bought duration, so no app release is needed.
--
--   premium_gift_orders      the giver's order: plan, server price, e-mail (for the receipt with the code), optional
--                            names and a short message for the card, a hash of the view token that lets only the
--                            giver's browser read the code, payment state and the gift campaign once paid
--   promo_campaigns.gift     a paid gift code: one use, everyone eligible, valid 12 months, sponsor_name = the giver's
--                            name (the app already shows "<name> sizə hədiyyə etdi"); hidden from the admin QR list
--   promo_redemptions.gift   a paid gift does not use up the "one free campaign per person" rule, and that rule does
--                            not block a paid gift (one person may receive several gifts; each code works once)
--   premium_gift_issue_v1    service role only: amount-checked, idempotent issue of the code after the signed Epoint
--                            callback has been confirmed with get-status (supabase/functions/_shared/premium-gift.ts)
--
-- Relations: premium_gift_orders is new (CDC + writer guard, RLS on, no client grants). promo_campaigns and
-- promo_redemptions are already guarded and only gain a column each.
-- NOT APPLIED: needs the owner's go-ahead (production DB write), then the functions image and the website deploy.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';

DO $$
BEGIN
  IF to_regclass('_anacan_gcp_migration.guarded_relations') IS NULL THEN RAISE EXCEPTION 'GIFT_GUARD_CATALOG_MISSING'; END IF;
  IF to_regclass('public.promo_campaigns') IS NULL THEN RAISE EXCEPTION 'GIFT_PROMO_MISSING'; END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = 'public' AND table_name = 'promo_campaigns'
                 AND column_name = 'sponsor_name') THEN
    RAISE EXCEPTION 'GIFT_NEEDS_CLINIC_PARTNERS (apply 20261223100000_clinic_partners.sql first)';
  END IF;
END $$;

-- ───────────── gift codes in the promo tables ─────────────
ALTER TABLE public.promo_campaigns ADD COLUMN IF NOT EXISTS gift boolean NOT NULL DEFAULT false;
ALTER TABLE public.promo_redemptions ADD COLUMN IF NOT EXISTS gift boolean NOT NULL DEFAULT false;
DROP INDEX IF EXISTS public.promo_redemptions_one_granted_per_user;
CREATE UNIQUE INDEX promo_redemptions_one_granted_per_user ON public.promo_redemptions (user_id) WHERE status = 'granted' AND NOT gift;

-- ───────────── orders ─────────────
CREATE TABLE IF NOT EXISTS public.premium_gift_orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  plan text NOT NULL CHECK (plan IN ('monthly', 'yearly')),
  amount numeric(10,2) NOT NULL CHECK (amount BETWEEN 0.5 AND 500),
  email text NOT NULL CHECK (length(email) BETWEEN 6 AND 254 AND email = lower(email)),
  giver_name text CHECK (giver_name IS NULL OR length(btrim(giver_name)) BETWEEN 2 AND 40),
  recipient_name text CHECK (recipient_name IS NULL OR length(btrim(recipient_name)) BETWEEN 1 AND 40),
  message text CHECK (message IS NULL OR length(message) <= 240),
  card_theme text NOT NULL DEFAULT 'coral' CHECK (card_theme IN ('coral', 'night', 'mint', 'gold')),
  language text NOT NULL DEFAULT 'az' CHECK (language ~ '^[a-z]{2}$'),
  view_token_hash text NOT NULL CHECK (view_token_hash ~ '^[0-9a-f]{64}$'),
  consent_version text NOT NULL CHECK (length(consent_version) BETWEEN 1 AND 40),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'paid', 'failed')),
  provider_transaction text CHECK (provider_transaction IS NULL OR length(provider_transaction) <= 128),
  provider_status text CHECK (provider_status IS NULL OR length(provider_status) <= 40),
  campaign_id uuid REFERENCES public.promo_campaigns(id) ON DELETE RESTRICT,
  paid_at timestamptz,
  email_sent_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK ((status = 'paid') = (campaign_id IS NOT NULL AND paid_at IS NOT NULL))
);
CREATE INDEX IF NOT EXISTS premium_gift_orders_email_idx ON public.premium_gift_orders (email, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS premium_gift_orders_campaign_idx ON public.premium_gift_orders (campaign_id) WHERE campaign_id IS NOT NULL;

ALTER TABLE public.premium_gift_orders ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.premium_gift_orders FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.premium_gift_orders TO service_role;
INSERT INTO _anacan_gcp_migration.guarded_relations (schema_name, table_name, primary_key)
  VALUES ('public', 'premium_gift_orders', ARRAY['id']) ON CONFLICT DO NOTHING;
DROP TRIGGER IF EXISTS anacan_gcp_writer_guard ON public.premium_gift_orders;
DROP TRIGGER IF EXISTS anacan_gcp_change ON public.premium_gift_orders;
DROP TRIGGER IF EXISTS anacan_gcp_truncate ON public.premium_gift_orders;
CREATE TRIGGER anacan_gcp_writer_guard BEFORE INSERT OR DELETE OR UPDATE OR TRUNCATE ON public.premium_gift_orders
  FOR EACH STATEMENT EXECUTE FUNCTION _anacan_gcp_migration.guard_write();
CREATE TRIGGER anacan_gcp_change AFTER INSERT OR DELETE OR UPDATE ON public.premium_gift_orders
  FOR EACH ROW EXECUTE FUNCTION _anacan_gcp_migration.capture_change();
CREATE TRIGGER anacan_gcp_truncate AFTER TRUNCATE ON public.premium_gift_orders
  FOR EACH STATEMENT EXECUTE FUNCTION _anacan_gcp_migration.capture_change();

-- ───────────── redeeming: paid gifts are outside the one-free-campaign rule ─────────────
CREATE OR REPLACE FUNCTION public.promo_reserve_v1(p_user uuid, p_code text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.promo_campaigns; st text; created timestamptz; prev public.promo_redemptions; rid uuid;
BEGIN
  IF p_user IS NULL THEN RAISE EXCEPTION 'PROMO_USER' USING ERRCODE = '22023'; END IF;
  SELECT * INTO c FROM public.promo_campaigns WHERE code = upper(btrim(coalesce(p_code, ''))) FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'PROMO_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  st := public._promo_state(c);
  -- A used gift code reads as "already used", not as "full".
  IF c.gift AND st = 'full' THEN RAISE EXCEPTION 'PROMO_ALREADY_USED' USING ERRCODE = '23505'; END IF;
  IF st <> 'active' THEN RAISE EXCEPTION 'PROMO_%', upper(st) USING ERRCODE = '22023'; END IF;
  IF NOT c.gift AND EXISTS (SELECT 1 FROM public.promo_redemptions WHERE user_id = p_user AND status = 'granted' AND NOT gift) THEN
    RAISE EXCEPTION 'PROMO_ALREADY_USED' USING ERRCODE = '23505';
  END IF;
  IF c.eligibility = 'new_users' THEN
    SELECT u.created_at INTO created FROM auth.users u WHERE u.id = p_user;
    IF created IS NULL OR created < now() - make_interval(days => c.new_user_days) THEN
      RAISE EXCEPTION 'PROMO_NOT_NEW_USER' USING ERRCODE = '22023';
    END IF;
  END IF;
  SELECT * INTO prev FROM public.promo_redemptions WHERE campaign_id = c.id AND user_id = p_user FOR UPDATE;
  IF FOUND THEN
    IF prev.status = 'granted' THEN RAISE EXCEPTION 'PROMO_ALREADY_USED' USING ERRCODE = '23505'; END IF;
    IF prev.status = 'reserved' AND prev.created_at > now() - interval '10 minutes' THEN RAISE EXCEPTION 'PROMO_IN_PROGRESS' USING ERRCODE = '55P03'; END IF;
    UPDATE public.promo_redemptions SET status = 'reserved', created_at = now(), finished_at = NULL, note = NULL, gift = c.gift
      WHERE id = prev.id RETURNING id INTO rid;
  ELSE
    INSERT INTO public.promo_redemptions (campaign_id, user_id, gift) VALUES (c.id, p_user, c.gift) RETURNING id INTO rid;
  END IF;
  RETURN jsonb_build_object('redemption_id', rid, 'duration', c.duration, 'title', c.title,
    'sponsor_name', c.sponsor_name, 'sponsor_logo_url', c.sponsor_logo_url, 'gift', c.gift);
END $$;

-- The admin QR list stays about campaigns: paid gift codes are counted in premium_gift_orders instead.
CREATE OR REPLACE FUNCTION public.promo_admin_list_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._promo_require_admin();
  RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object(
      'id', c.id, 'code', c.code, 'title', c.title, 'duration', c.duration, 'eligibility', c.eligibility,
      'new_user_days', c.new_user_days, 'max_uses', c.max_uses, 'starts_at', c.starts_at, 'ends_at', c.ends_at,
      'is_active', c.is_active, 'notes', c.notes, 'created_at', c.created_at, 'state', public._promo_state(c),
      'sponsor_name', c.sponsor_name, 'sponsor_logo_url', c.sponsor_logo_url,
      'granted', (SELECT count(*) FROM public.promo_redemptions r WHERE r.campaign_id = c.id AND r.status = 'granted'),
      'failed', (SELECT count(*) FROM public.promo_redemptions r WHERE r.campaign_id = c.id AND r.status = 'failed'),
      'last_granted_at', (SELECT max(r.finished_at) FROM public.promo_redemptions r WHERE r.campaign_id = c.id AND r.status = 'granted'))
    ORDER BY c.created_at DESC), '[]'::jsonb) FROM public.promo_campaigns c WHERE NOT c.gift);
END $$;

-- ───────────── issuing the code after payment ─────────────
CREATE OR REPLACE FUNCTION public.premium_gift_issue_v1(p_order uuid, p_transaction text, p_amount numeric)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  o public.premium_gift_orders;
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  raw bytea; code text; cid uuid; attempt integer := 0; i integer;
BEGIN
  SELECT * INTO o FROM public.premium_gift_orders WHERE id = p_order FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'GIFT_ORDER_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF o.status = 'paid' THEN
    RETURN jsonb_build_object('duplicate', true, 'code', (SELECT pc.code FROM public.promo_campaigns pc WHERE pc.id = o.campaign_id), 'plan', o.plan);
  END IF;
  IF p_amount IS NULL OR abs(p_amount - o.amount) > 0.001 THEN RAISE EXCEPTION 'GIFT_AMOUNT_MISMATCH' USING ERRCODE = '22023'; END IF;
  LOOP
    attempt := attempt + 1;
    raw := decode(replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''), 'hex');
    code := 'HEDIYYE-';
    FOR i IN 0..7 LOOP
      code := code || substr(alphabet, 1 + (get_byte(raw, i) % length(alphabet)), 1);
    END LOOP;
    BEGIN
      INSERT INTO public.promo_campaigns (code, title, duration, eligibility, max_uses, starts_at, ends_at, is_active, notes,
        sponsor_name, gift)
      VALUES (code, 'Premium hədiyyə', o.plan, 'everyone', 1, now(), now() + interval '365 days', true,
        'Paid gift order ' || o.id::text, nullif(btrim(coalesce(o.giver_name, '')), ''), true)
      RETURNING id INTO cid;
      EXIT;
    EXCEPTION WHEN unique_violation THEN
      IF attempt >= 5 THEN RAISE; END IF;
    END;
  END LOOP;
  UPDATE public.premium_gift_orders SET status = 'paid', campaign_id = cid, paid_at = now(), updated_at = now(),
    provider_status = 'success', provider_transaction = left(p_transaction, 128)
  WHERE id = o.id;
  RETURN jsonb_build_object('duplicate', false, 'code', code, 'plan', o.plan);
END $$;

REVOKE ALL ON FUNCTION public.premium_gift_issue_v1(uuid, text, numeric) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.premium_gift_issue_v1(uuid, text, numeric) TO service_role;
REVOKE ALL ON FUNCTION public.promo_reserve_v1(uuid, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.promo_reserve_v1(uuid, text) TO service_role;
REVOKE ALL ON FUNCTION public.promo_admin_list_v1() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.promo_admin_list_v1() TO authenticated, service_role;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM _anacan_gcp_migration.guarded_relations WHERE schema_name = 'public' AND table_name = 'premium_gift_orders')
     OR (SELECT count(*) FROM pg_trigger tg JOIN pg_class c ON c.oid = tg.tgrelid JOIN pg_namespace n ON n.oid = c.relnamespace
          WHERE n.nspname = 'public' AND c.relname = 'premium_gift_orders'
            AND tg.tgname IN ('anacan_gcp_writer_guard', 'anacan_gcp_change', 'anacan_gcp_truncate')) <> 3 THEN
    RAISE EXCEPTION 'GIFT_GUARD_ENROLLMENT_INCOMPLETE';
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
