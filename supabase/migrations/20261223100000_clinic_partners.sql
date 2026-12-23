-- Partner clinics (owner 2026-12-23, Sağlam Ailə offer): a clinic's logo beside its doctors in the community, and
-- Premium gift codes that say which clinic gave them.
--
--   partner_clinics          name + logo (https) of a partner clinic; is_active switches the label off at once
--   partner_clinic_doctors   which community accounts are that clinic's doctors (one clinic per account)
--   promo_campaigns          + sponsor_name / sponsor_logo_url: a QR campaign bought by a clinic ("Sağlam Ailədən
--                            hədiyyə"); promo_campaign_public_v1 and promo_reserve_v1 return them, so the app can
--                            show the gift card. The clinic only ever sees the count of activated codes
--                            (promo_admin_list_v1 'granted'), never who redeemed them.
--
-- Relations: both new tables CDC + writer guard, RLS on, no client table grants; reads only through
-- community_clinic_labels_v1 (signed in, at most 200 ids, active clinics only), writes only through the admin RPCs.
-- NOT APPLIED: needs the owner's go-ahead (production DB write), then the promo-redeem function redeploy.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';

DO $$
BEGIN
  IF to_regclass('_anacan_gcp_migration.guarded_relations') IS NULL THEN RAISE EXCEPTION 'CLINIC_GUARD_CATALOG_MISSING'; END IF;
  IF to_regclass('public.promo_campaigns') IS NULL THEN RAISE EXCEPTION 'CLINIC_PROMO_MISSING'; END IF;
END $$;

-- ───────────── clinics ─────────────
CREATE TABLE IF NOT EXISTS public.partner_clinics (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 2 AND 80),
  logo_url text NOT NULL CHECK (logo_url ~ '^https://[^\s@/]+/\S+$' AND length(logo_url) <= 500),
  is_active boolean NOT NULL DEFAULT true,
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.partner_clinic_doctors (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  clinic_id uuid NOT NULL REFERENCES public.partner_clinics(id) ON DELETE CASCADE,
  user_id uuid NOT NULL UNIQUE,
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS partner_clinic_doctors_clinic_idx ON public.partner_clinic_doctors (clinic_id);

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['partner_clinics', 'partner_clinic_doctors'] LOOP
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

-- Community label: [{user_id, clinic, logo_url}] for the given authors who are doctors of an active clinic.
CREATE OR REPLACE FUNCTION public.community_clinic_labels_v1(p_users uuid[])
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT CASE WHEN auth.uid() IS NULL OR p_users IS NULL OR cardinality(p_users) > 200 THEN '[]'::jsonb
    ELSE coalesce((SELECT jsonb_agg(jsonb_build_object('user_id', d.user_id, 'clinic', c.name, 'logo_url', c.logo_url) ORDER BY d.user_id)
                   FROM public.partner_clinic_doctors d JOIN public.partner_clinics c ON c.id = d.clinic_id
                   WHERE c.is_active AND d.user_id = ANY (p_users)), '[]'::jsonb) END
$$;

CREATE OR REPLACE FUNCTION public._clinic_require_admin()
RETURNS void LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_role(auth.uid(), 'admin'::public.app_role) THEN RAISE EXCEPTION 'ADMIN_ONLY' USING ERRCODE = '42501'; END IF;
END $$;

CREATE OR REPLACE FUNCTION public.clinic_admin_list_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._clinic_require_admin();
  RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'logo_url', c.logo_url, 'is_active', c.is_active,
      'doctors', (SELECT coalesce(jsonb_agg(jsonb_build_object('user_id', d.user_id, 'name', p.name) ORDER BY p.name), '[]'::jsonb)
                  FROM public.partner_clinic_doctors d LEFT JOIN public.profiles p ON p.user_id = d.user_id WHERE d.clinic_id = c.id))
    ORDER BY c.created_at DESC), '[]'::jsonb) FROM public.partner_clinics c);
END $$;

-- p_data: {name, logo_url, is_active}. Returns the clinic id.
CREATE OR REPLACE FUNCTION public.clinic_admin_save_v1(p_id uuid, p_data jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE v_id uuid;
BEGIN
  PERFORM public._clinic_require_admin();
  IF p_id IS NULL THEN
    INSERT INTO public.partner_clinics (name, logo_url, is_active, created_by)
    VALUES (btrim(coalesce(p_data->>'name', '')), btrim(coalesce(p_data->>'logo_url', '')), coalesce((p_data->>'is_active')::boolean, true), auth.uid())
    RETURNING id INTO v_id;
  ELSE
    UPDATE public.partner_clinics SET name = btrim(coalesce(p_data->>'name', name)), logo_url = btrim(coalesce(p_data->>'logo_url', logo_url)),
      is_active = coalesce((p_data->>'is_active')::boolean, is_active), updated_at = now()
    WHERE id = p_id RETURNING id INTO v_id;
    IF v_id IS NULL THEN RAISE EXCEPTION 'CLINIC_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  END IF;
  RETURN v_id;
END $$;

-- Adds (p_on) or removes a doctor; adding moves the account from any other clinic.
CREATE OR REPLACE FUNCTION public.clinic_admin_set_doctor_v1(p_clinic uuid, p_user uuid, p_on boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._clinic_require_admin();
  IF p_user IS NULL OR NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = p_user) THEN RAISE EXCEPTION 'CLINIC_USER' USING ERRCODE = '22023'; END IF;
  IF p_on THEN
    IF NOT EXISTS (SELECT 1 FROM public.partner_clinics WHERE id = p_clinic) THEN RAISE EXCEPTION 'CLINIC_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
    INSERT INTO public.partner_clinic_doctors (clinic_id, user_id, created_by) VALUES (p_clinic, p_user, auth.uid())
    ON CONFLICT (user_id) DO UPDATE SET clinic_id = EXCLUDED.clinic_id, created_by = EXCLUDED.created_by, created_at = now();
  ELSE
    DELETE FROM public.partner_clinic_doctors WHERE clinic_id = p_clinic AND user_id = p_user;
  END IF;
END $$;

-- ───────────── clinic gift codes (QR campaigns with a sponsor) ─────────────
ALTER TABLE public.promo_campaigns ADD COLUMN IF NOT EXISTS sponsor_name text;
ALTER TABLE public.promo_campaigns ADD COLUMN IF NOT EXISTS sponsor_logo_url text;
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'promo_campaigns_sponsor_check') THEN
    ALTER TABLE public.promo_campaigns ADD CONSTRAINT promo_campaigns_sponsor_check CHECK (
      (sponsor_name IS NULL OR length(btrim(sponsor_name)) BETWEEN 2 AND 80)
      AND (sponsor_logo_url IS NULL OR (sponsor_logo_url ~ '^https://[^\s@/]+/\S+$' AND length(sponsor_logo_url) <= 500))
      AND (sponsor_logo_url IS NULL OR sponsor_name IS NOT NULL));
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.promo_campaign_public_v1(p_code text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.promo_campaigns;
BEGIN
  SELECT * INTO c FROM public.promo_campaigns WHERE code = upper(btrim(coalesce(p_code, '')));
  IF NOT FOUND THEN RETURN jsonb_build_object('state', 'not_found'); END IF;
  RETURN jsonb_build_object('state', public._promo_state(c), 'code', c.code, 'title', c.title, 'duration', c.duration,
    'eligibility', c.eligibility, 'ends_at', c.ends_at, 'sponsor_name', c.sponsor_name, 'sponsor_logo_url', c.sponsor_logo_url);
END $$;

CREATE OR REPLACE FUNCTION public.promo_reserve_v1(p_user uuid, p_code text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.promo_campaigns; st text; created timestamptz; prev public.promo_redemptions; rid uuid;
BEGIN
  IF p_user IS NULL THEN RAISE EXCEPTION 'PROMO_USER' USING ERRCODE = '22023'; END IF;
  SELECT * INTO c FROM public.promo_campaigns WHERE code = upper(btrim(coalesce(p_code, ''))) FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'PROMO_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  st := public._promo_state(c);
  IF st <> 'active' THEN RAISE EXCEPTION 'PROMO_%', upper(st) USING ERRCODE = '22023'; END IF;
  IF EXISTS (SELECT 1 FROM public.promo_redemptions WHERE user_id = p_user AND status = 'granted') THEN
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
    IF prev.status = 'reserved' AND prev.created_at > now() - interval '10 minutes' THEN RAISE EXCEPTION 'PROMO_IN_PROGRESS' USING ERRCODE = '55P03'; END IF;
    UPDATE public.promo_redemptions SET status = 'reserved', created_at = now(), finished_at = NULL, note = NULL WHERE id = prev.id RETURNING id INTO rid;
  ELSE
    INSERT INTO public.promo_redemptions (campaign_id, user_id) VALUES (c.id, p_user) RETURNING id INTO rid;
  END IF;
  RETURN jsonb_build_object('redemption_id', rid, 'duration', c.duration, 'title', c.title,
    'sponsor_name', c.sponsor_name, 'sponsor_logo_url', c.sponsor_logo_url);
END $$;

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
    ORDER BY c.created_at DESC), '[]'::jsonb) FROM public.promo_campaigns c);
END $$;

-- Sponsor keys are optional: absent keeps the value, "" clears it.
CREATE OR REPLACE FUNCTION public.promo_admin_save_v1(p_id uuid, p_data jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE v_id uuid; v_code text := upper(btrim(coalesce(p_data->>'code', '')));
BEGIN
  PERFORM public._promo_require_admin();
  IF p_id IS NULL THEN
    INSERT INTO public.promo_campaigns (code, title, duration, eligibility, new_user_days, max_uses, starts_at, ends_at, is_active, notes,
      sponsor_name, sponsor_logo_url, created_by)
    VALUES (v_code, btrim(coalesce(p_data->>'title', '')), p_data->>'duration', coalesce(p_data->>'eligibility', 'new_users'),
      coalesce((p_data->>'new_user_days')::integer, 7), nullif(p_data->>'max_uses', '')::integer,
      coalesce(nullif(p_data->>'starts_at', '')::timestamptz, now()), nullif(p_data->>'ends_at', '')::timestamptz,
      coalesce((p_data->>'is_active')::boolean, true), nullif(btrim(coalesce(p_data->>'notes', '')), ''),
      nullif(btrim(coalesce(p_data->>'sponsor_name', '')), ''), nullif(btrim(coalesce(p_data->>'sponsor_logo_url', '')), ''), auth.uid())
    RETURNING id INTO v_id;
  ELSE
    -- The code is printed on QR posters, so it never changes after creation.
    UPDATE public.promo_campaigns SET title = btrim(coalesce(p_data->>'title', title)), duration = coalesce(p_data->>'duration', duration),
      eligibility = coalesce(p_data->>'eligibility', eligibility), new_user_days = coalesce((p_data->>'new_user_days')::integer, new_user_days),
      max_uses = CASE WHEN p_data ? 'max_uses' THEN nullif(p_data->>'max_uses', '')::integer ELSE max_uses END,
      starts_at = coalesce(nullif(p_data->>'starts_at', '')::timestamptz, starts_at),
      ends_at = CASE WHEN p_data ? 'ends_at' THEN nullif(p_data->>'ends_at', '')::timestamptz ELSE ends_at END,
      is_active = coalesce((p_data->>'is_active')::boolean, is_active),
      notes = CASE WHEN p_data ? 'notes' THEN nullif(btrim(coalesce(p_data->>'notes', '')), '') ELSE notes END,
      sponsor_name = CASE WHEN p_data ? 'sponsor_name' THEN nullif(btrim(coalesce(p_data->>'sponsor_name', '')), '') ELSE sponsor_name END,
      sponsor_logo_url = CASE WHEN p_data ? 'sponsor_logo_url' THEN nullif(btrim(coalesce(p_data->>'sponsor_logo_url', '')), '') ELSE sponsor_logo_url END,
      updated_at = now()
    WHERE id = p_id RETURNING id INTO v_id;
    IF v_id IS NULL THEN RAISE EXCEPTION 'PROMO_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  END IF;
  RETURN v_id;
END $$;

-- ───────────── grants ─────────────
DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY['community_clinic_labels_v1(uuid[])', '_clinic_require_admin()', 'clinic_admin_list_v1()',
    'clinic_admin_save_v1(uuid,jsonb)', 'clinic_admin_set_doctor_v1(uuid,uuid,boolean)'] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION public.%s FROM PUBLIC, anon, authenticated', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION public.%s TO service_role', f);
  END LOOP;
  GRANT EXECUTE ON FUNCTION public.community_clinic_labels_v1(uuid[]) TO authenticated;
  GRANT EXECUTE ON FUNCTION public.clinic_admin_list_v1() TO authenticated;
  GRANT EXECUTE ON FUNCTION public.clinic_admin_save_v1(uuid, jsonb) TO authenticated;
  GRANT EXECUTE ON FUNCTION public.clinic_admin_set_doctor_v1(uuid, uuid, boolean) TO authenticated;
END $$;

DO $$
BEGIN
  IF (SELECT count(*) FROM _anacan_gcp_migration.guarded_relations WHERE schema_name = 'public' AND table_name IN ('partner_clinics', 'partner_clinic_doctors')) <> 2
     OR (SELECT count(*) FROM pg_trigger tg JOIN pg_class c ON c.oid = tg.tgrelid JOIN pg_namespace n ON n.oid = c.relnamespace
          WHERE n.nspname = 'public' AND c.relname IN ('partner_clinics', 'partner_clinic_doctors')
            AND tg.tgname IN ('anacan_gcp_writer_guard', 'anacan_gcp_change', 'anacan_gcp_truncate')) <> 6 THEN
    RAISE EXCEPTION 'CLINIC_GUARD_ENROLLMENT_INCOMPLETE';
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
