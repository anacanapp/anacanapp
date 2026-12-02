-- Corporate programme (Anacan iş yerində, owner 2026-12-02): an employer buys Anacan Premium for its staff.
--
-- Relations (CDC + writer guard, RLS on, no client table grants; access only through the RPCs below):
--   corporate_accounts      employer: name, work e-mail domains, seats, contract window, status
--   corporate_admins        HR users of an account (they open the HR panel on anacan.az/website/biznes/panel/)
--   corporate_codes         join codes / QR codes of an account (app: Profil › Şirkət proqramı, app.anacan.az/sirket?kod=)
--   corporate_members       one row per employee who joined: via code or via a verified work e-mail
--   corporate_email_otps    6-digit work e-mail codes (salted hash, 15 min, 5 attempts), service role only
--   business_leads          requests from the anacan.az/az/biznes/ form (business-lead function)
--
-- Premium: every active member gets a web_subscriptions row (provider 'corporate', provider_subscription_id
-- 'corp_<member id>', current_period_end = contract end). web_entitlement_v1 already merges web rows into the
-- RevenueCat sync, so the grant survives every app open (direct subscriptions/profiles writes would not).
--
-- Privacy: HR never sees who joined. The HR overview returns totals only; the life-stage split is shown only when
-- 10 or more members are active and every shown cell is 10 or more (k = 10 with complementary suppression).
-- Work e-mails are stored as sha256 only (to release a seat when someone leaves, never to list people).
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';

DO $$
BEGIN
  IF to_regclass('_anacan_gcp_migration.guarded_relations') IS NULL THEN RAISE EXCEPTION 'CORPORATE_GUARD_CATALOG_MISSING'; END IF;
  IF to_regclass('public.web_subscriptions') IS NULL THEN RAISE EXCEPTION 'CORPORATE_WEB_SUBSCRIPTIONS_MISSING'; END IF;
END $$;

-- ── Tables ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.corporate_accounts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 2 AND 120),
  email_domains text[] NOT NULL DEFAULT '{}',
  seats integer NOT NULL CHECK (seats BETWEEN 1 AND 100000),
  package text NOT NULL DEFAULT 'basic' CHECK (package IN ('basic', 'family_friendly', 'custom')),
  starts_at timestamptz NOT NULL DEFAULT now(),
  ends_at timestamptz NOT NULL,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'paused', 'ended')),
  notes text CHECK (notes IS NULL OR length(notes) <= 2000),
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (ends_at > starts_at)
);

CREATE TABLE IF NOT EXISTS public.corporate_admins (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id uuid NOT NULL REFERENCES public.corporate_accounts(id) ON DELETE CASCADE,
  user_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (account_id, user_id)
);
CREATE INDEX IF NOT EXISTS corporate_admins_user_idx ON public.corporate_admins (user_id);

CREATE TABLE IF NOT EXISTS public.corporate_codes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id uuid NOT NULL REFERENCES public.corporate_accounts(id) ON DELETE CASCADE,
  code text NOT NULL UNIQUE CHECK (code ~ '^[A-Z0-9][A-Z0-9-]{3,31}$'),
  label text CHECK (label IS NULL OR length(label) <= 80),
  max_uses integer CHECK (max_uses IS NULL OR max_uses BETWEEN 1 AND 100000),
  is_active boolean NOT NULL DEFAULT true,
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS corporate_codes_account_idx ON public.corporate_codes (account_id);

CREATE TABLE IF NOT EXISTS public.corporate_members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id uuid NOT NULL REFERENCES public.corporate_accounts(id) ON DELETE CASCADE,
  user_id uuid NOT NULL,
  joined_via text NOT NULL CHECK (joined_via IN ('code', 'email')),
  code_id uuid REFERENCES public.corporate_codes(id) ON DELETE SET NULL,
  email_hash text CHECK (email_hash IS NULL OR email_hash ~ '^[0-9a-f]{64}$'),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'removed')),
  joined_at timestamptz NOT NULL DEFAULT now(),
  removed_at timestamptz,
  UNIQUE (account_id, user_id)
);
-- One active employer programme per person.
CREATE UNIQUE INDEX IF NOT EXISTS corporate_members_one_active_per_user ON public.corporate_members (user_id) WHERE status = 'active';
CREATE INDEX IF NOT EXISTS corporate_members_account_idx ON public.corporate_members (account_id, status);
CREATE INDEX IF NOT EXISTS corporate_members_email_idx ON public.corporate_members (account_id, email_hash) WHERE email_hash IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.corporate_email_otps (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL UNIQUE,
  account_id uuid NOT NULL REFERENCES public.corporate_accounts(id) ON DELETE CASCADE,
  email_hash text NOT NULL CHECK (email_hash ~ '^[0-9a-f]{64}$'),
  code_hash text NOT NULL,
  salt text NOT NULL,
  attempts integer NOT NULL DEFAULT 0,
  expires_at timestamptz NOT NULL,
  last_sent_at timestamptz NOT NULL DEFAULT now(),
  window_started_at timestamptz NOT NULL DEFAULT now(),
  sends_in_window integer NOT NULL DEFAULT 1,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.business_leads (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company text NOT NULL CHECK (length(btrim(company)) BETWEEN 1 AND 120),
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 100),
  role text CHECK (role IS NULL OR length(role) <= 100),
  email text NOT NULL CHECK (email = lower(email) AND length(email) BETWEEN 3 AND 254),
  phone text CHECK (phone IS NULL OR length(phone) <= 30),
  company_size text CHECK (company_size IS NULL OR length(company_size) <= 30),
  wants_meeting boolean NOT NULL DEFAULT false,
  preferred_time text CHECK (preferred_time IS NULL OR length(preferred_time) <= 60),
  message text CHECK (message IS NULL OR length(message) <= 2000),
  language text NOT NULL DEFAULT 'az' CHECK (language IN ('az', 'ru', 'en')),
  source_page text CHECK (source_page IS NULL OR length(source_page) <= 200),
  ip_hash text CHECK (ip_hash IS NULL OR ip_hash ~ '^[0-9a-f]{64}$'),
  status text NOT NULL DEFAULT 'new' CHECK (status IN ('new', 'contacted', 'meeting', 'won', 'lost')),
  notified boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS business_leads_created_idx ON public.business_leads (created_at DESC);
CREATE INDEX IF NOT EXISTS business_leads_ip_idx ON public.business_leads (ip_hash, created_at) WHERE ip_hash IS NOT NULL;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['corporate_accounts', 'corporate_admins', 'corporate_codes', 'corporate_members', 'corporate_email_otps', 'business_leads'] LOOP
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

-- ── web_subscriptions: corporate provider ─────────────────────────────────────────────
ALTER TABLE public.web_subscriptions DROP CONSTRAINT IF EXISTS web_subscriptions_provider_check;
ALTER TABLE public.web_subscriptions ADD CONSTRAINT web_subscriptions_provider_check CHECK (provider IN ('dodo', 'epoint', 'corporate'));

-- ── Helpers ────────────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public._corp_live(a public.corporate_accounts)
RETURNS boolean LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
  SELECT a.status = 'active' AND a.starts_at <= now() AND a.ends_at > now()
$$;

CREATE OR REPLACE FUNCTION public._corp_active_count(p_account uuid)
RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT count(*)::integer FROM public.corporate_members WHERE account_id = p_account AND status = 'active'
$$;

-- Writes the member's Premium row from the account state: active member of a live account → active until the
-- contract end; otherwise the row ends now. Idempotent.
CREATE OR REPLACE FUNCTION public._corp_apply_member(p_member uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE m public.corporate_members; a public.corporate_accounts; mail text; live boolean;
BEGIN
  SELECT * INTO m FROM public.corporate_members WHERE id = p_member;
  IF NOT FOUND THEN RETURN; END IF;
  SELECT * INTO a FROM public.corporate_accounts WHERE id = m.account_id;
  live := m.status = 'active' AND public._corp_live(a);
  SELECT lower(u.email) INTO mail FROM auth.users u WHERE u.id = m.user_id;
  mail := coalesce(nullif(mail, ''), 'member+' || m.user_id::text || '@corporate.anacan.az');
  INSERT INTO public.web_subscriptions (provider, provider_subscription_id, email, user_id, product_id, plan, status,
    current_period_end, cancel_at_period_end, test_mode)
  VALUES ('corporate', 'corp_' || m.id::text, mail, m.user_id, 'corporate', 'yearly',
    CASE WHEN live THEN 'active' ELSE 'expired' END, CASE WHEN live THEN a.ends_at ELSE now() END, false, false)
  ON CONFLICT (provider_subscription_id) DO UPDATE SET
    status = EXCLUDED.status,
    current_period_end = CASE WHEN live THEN a.ends_at ELSE least(coalesce(public.web_subscriptions.current_period_end, now()), now()) END,
    user_id = EXCLUDED.user_id, updated_at = now();
END $$;

CREATE OR REPLACE FUNCTION public._corp_apply_account(p_account uuid)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE r record; n integer := 0;
BEGIN
  FOR r IN SELECT id FROM public.corporate_members WHERE account_id = p_account LOOP
    PERFORM public._corp_apply_member(r.id); n := n + 1;
  END LOOP;
  RETURN n;
END $$;

CREATE OR REPLACE FUNCTION public._corp_domain(p_email text)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = pg_catalog AS $$
  SELECT CASE WHEN p_email ~ '^[^@\s]+@[a-z0-9.-]+\.[a-z]{2,}$' THEN split_part(lower(p_email), '@', 2) END
$$;

-- Shared join step (code or verified e-mail). Raises CORP_* errors the function maps to messages.
CREATE OR REPLACE FUNCTION public._corp_join(p_user uuid, p_account uuid, p_via text, p_code uuid, p_email_hash text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE a public.corporate_accounts; prev public.corporate_members; other uuid; mid uuid;
BEGIN
  SELECT * INTO a FROM public.corporate_accounts WHERE id = p_account FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'CORP_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF NOT public._corp_live(a) THEN RAISE EXCEPTION 'CORP_INACTIVE' USING ERRCODE = '22023'; END IF;
  SELECT account_id INTO other FROM public.corporate_members WHERE user_id = p_user AND status = 'active';
  IF other IS NOT NULL AND other <> p_account THEN RAISE EXCEPTION 'CORP_OTHER_EMPLOYER' USING ERRCODE = '23505'; END IF;
  SELECT * INTO prev FROM public.corporate_members WHERE account_id = p_account AND user_id = p_user FOR UPDATE;
  IF FOUND AND prev.status = 'active' THEN
    PERFORM public._corp_apply_member(prev.id);
    RETURN jsonb_build_object('account', a.name, 'ends_at', a.ends_at, 'already', true);
  END IF;
  IF public._corp_active_count(p_account) >= a.seats THEN RAISE EXCEPTION 'CORP_FULL' USING ERRCODE = '22023'; END IF;
  IF FOUND THEN
    UPDATE public.corporate_members SET status = 'active', joined_via = p_via, code_id = p_code,
      email_hash = coalesce(p_email_hash, email_hash), joined_at = now(), removed_at = NULL
    WHERE id = prev.id RETURNING id INTO mid;
  ELSE
    INSERT INTO public.corporate_members (account_id, user_id, joined_via, code_id, email_hash)
    VALUES (p_account, p_user, p_via, p_code, p_email_hash) RETURNING id INTO mid;
  END IF;
  PERFORM public._corp_apply_member(mid);
  RETURN jsonb_build_object('account', a.name, 'ends_at', a.ends_at, 'already', false);
END $$;

-- ── Join (called by the corporate-join function with the service role) ────────────────
CREATE OR REPLACE FUNCTION public.corporate_join_code_v1(p_user uuid, p_code text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.corporate_codes; used integer;
BEGIN
  IF p_user IS NULL THEN RAISE EXCEPTION 'CORP_USER' USING ERRCODE = '22023'; END IF;
  SELECT * INTO c FROM public.corporate_codes WHERE code = upper(btrim(coalesce(p_code, ''))) FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'CORP_CODE_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF NOT c.is_active THEN RAISE EXCEPTION 'CORP_CODE_INACTIVE' USING ERRCODE = '22023'; END IF;
  IF c.max_uses IS NOT NULL THEN
    SELECT count(*) INTO used FROM public.corporate_members WHERE code_id = c.id AND user_id <> p_user;
    IF used >= c.max_uses THEN RAISE EXCEPTION 'CORP_CODE_FULL' USING ERRCODE = '22023'; END IF;
  END IF;
  RETURN public._corp_join(p_user, c.account_id, 'code', c.id, NULL);
END $$;

-- Which live account owns this work e-mail domain (before sending a code). No account details leave besides the name.
CREATE OR REPLACE FUNCTION public.corporate_domain_account_v1(p_email text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE d text := public._corp_domain(p_email); a public.corporate_accounts;
BEGIN
  IF d IS NULL THEN RAISE EXCEPTION 'CORP_EMAIL_INVALID' USING ERRCODE = '22023'; END IF;
  SELECT * INTO a FROM public.corporate_accounts ca WHERE d = ANY (ca.email_domains) AND public._corp_live(ca) ORDER BY ca.ends_at DESC LIMIT 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'CORP_DOMAIN_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  RETURN jsonb_build_object('account_id', a.id, 'account', a.name);
END $$;

CREATE OR REPLACE FUNCTION public.corporate_join_email_v1(p_user uuid, p_account uuid, p_email_hash text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF p_user IS NULL OR p_email_hash !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'CORP_USER' USING ERRCODE = '22023'; END IF;
  RETURN public._corp_join(p_user, p_account, 'email', NULL, p_email_hash);
END $$;

-- The signed-in person's own programme (app: Profil › Şirkət proqramı).
CREATE OR REPLACE FUNCTION public.corporate_my_membership_v1()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT coalesce((SELECT jsonb_build_object('account', a.name, 'ends_at', a.ends_at, 'live', public._corp_live(a), 'joined_at', m.joined_at)
    FROM public.corporate_members m JOIN public.corporate_accounts a ON a.id = m.account_id
    WHERE m.user_id = auth.uid() AND m.status = 'active' LIMIT 1), jsonb_build_object('account', NULL))
$$;

-- ── HR panel (corporate_admins only) ──────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public._corp_require_hr(p_account uuid)
RETURNS void LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'CORP_LOGIN' USING ERRCODE = '42501'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.corporate_admins WHERE account_id = p_account AND user_id = auth.uid())
     AND NOT public.has_role(auth.uid(), 'admin'::public.app_role) THEN
    RAISE EXCEPTION 'CORP_HR_ONLY' USING ERRCODE = '42501';
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.corporate_hr_accounts_v1()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'name', a.name) ORDER BY a.name), '[]'::jsonb)
  FROM public.corporate_accounts a
  WHERE auth.uid() IS NOT NULL AND EXISTS (SELECT 1 FROM public.corporate_admins h WHERE h.account_id = a.id AND h.user_id = auth.uid())
$$;

-- Life-stage split with k-anonymity: hidden when fewer than K members, a cell below K is hidden, and when exactly one
-- cell is hidden the next smallest is hidden too (otherwise it could be worked out from the total).
CREATE OR REPLACE FUNCTION public._corp_stage_split(p_account uuid, k integer DEFAULT 10)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE total integer; cells jsonb := '{}'::jsonb; r record; hidden text[] := '{}'; extra text;
BEGIN
  SELECT count(*) INTO total FROM public.corporate_members WHERE account_id = p_account AND status = 'active';
  IF total < k THEN RETURN jsonb_build_object('shown', false, 'k', k); END IF;
  FOR r IN
    SELECT s.stage, coalesce(c.n, 0) AS n FROM unnest(ARRAY['flow', 'bump', 'mommy', 'partner', 'unknown']) AS s(stage)
    LEFT JOIN (
      SELECT coalesce(p.life_stage, 'unknown') AS stage, count(*)::integer AS n
      FROM public.corporate_members m LEFT JOIN public.profiles p ON p.id = m.user_id
      WHERE m.account_id = p_account AND m.status = 'active' GROUP BY 1
    ) c ON c.stage = s.stage
  LOOP
    IF r.n > 0 AND r.n < k THEN hidden := hidden || r.stage; cells := cells || jsonb_build_object(r.stage, NULL);
    ELSE cells := cells || jsonb_build_object(r.stage, r.n); END IF;
  END LOOP;
  IF array_length(hidden, 1) = 1 THEN
    SELECT key INTO extra FROM jsonb_each(cells) WHERE value <> 'null'::jsonb AND (value)::integer > 0 ORDER BY (value)::integer, key LIMIT 1;
    IF extra IS NOT NULL THEN cells := cells || jsonb_build_object(extra, NULL); END IF;
  END IF;
  RETURN jsonb_build_object('shown', true, 'k', k, 'cells', cells);
END $$;

CREATE OR REPLACE FUNCTION public.corporate_hr_overview_v1(p_account uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE a public.corporate_accounts; active integer; months jsonb; codes jsonb;
BEGIN
  PERFORM public._corp_require_hr(p_account);
  SELECT * INTO a FROM public.corporate_accounts WHERE id = p_account;
  active := public._corp_active_count(p_account);
  SELECT coalesce(jsonb_agg(jsonb_build_object('month', to_char(mo, 'YYYY-MM'), 'joined', n) ORDER BY mo), '[]'::jsonb) INTO months
  FROM (
    SELECT g.mo, (SELECT count(*) FROM public.corporate_members m WHERE m.account_id = p_account
                   AND date_trunc('month', m.joined_at) = g.mo)::integer AS n
    FROM generate_series(date_trunc('month', greatest(a.starts_at, now() - interval '11 months')), date_trunc('month', now()), interval '1 month') AS g(mo)
  ) t;
  SELECT coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'code', c.code, 'label', c.label, 'is_active', c.is_active, 'max_uses', c.max_uses,
    'uses', (SELECT count(*) FROM public.corporate_members m WHERE m.code_id = c.id AND m.status = 'active'), 'created_at', c.created_at)
    ORDER BY c.created_at DESC), '[]'::jsonb) INTO codes
  FROM public.corporate_codes c WHERE c.account_id = p_account;
  RETURN jsonb_build_object('id', a.id, 'name', a.name, 'package', a.package, 'seats', a.seats, 'active', active,
    'starts_at', a.starts_at, 'ends_at', a.ends_at, 'status', a.status, 'live', public._corp_live(a), 'domains', to_jsonb(a.email_domains),
    'joined_by_month', months, 'stages', public._corp_stage_split(p_account), 'codes', codes, 'generated_at', now());
END $$;

CREATE OR REPLACE FUNCTION public.corporate_hr_code_create_v1(p_account uuid, p_label text, p_max_uses integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE alphabet text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; v text; i integer; tries integer := 0; rid uuid; rnd bytea;
BEGIN
  PERFORM public._corp_require_hr(p_account);
  IF (SELECT count(*) FROM public.corporate_codes WHERE account_id = p_account) >= 50 THEN RAISE EXCEPTION 'CORP_CODE_LIMIT' USING ERRCODE = '22023'; END IF;
  LOOP
    v := 'AC-';
    rnd := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
    FOR i IN 0..7 LOOP v := v || substr(alphabet, 1 + (get_byte(rnd, i) % length(alphabet)), 1); END LOOP;
    EXIT WHEN NOT EXISTS (SELECT 1 FROM public.corporate_codes WHERE code = v);
    tries := tries + 1; IF tries > 10 THEN RAISE EXCEPTION 'CORP_CODE_RETRY'; END IF;
  END LOOP;
  INSERT INTO public.corporate_codes (account_id, code, label, max_uses, created_by)
  VALUES (p_account, v, nullif(left(btrim(coalesce(p_label, '')), 80), ''), CASE WHEN p_max_uses > 0 THEN least(p_max_uses, 100000) END, auth.uid())
  RETURNING id INTO rid;
  RETURN jsonb_build_object('id', rid, 'code', v);
END $$;

CREATE OR REPLACE FUNCTION public.corporate_hr_code_toggle_v1(p_code uuid, p_active boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE acc uuid;
BEGIN
  SELECT account_id INTO acc FROM public.corporate_codes WHERE id = p_code;
  IF acc IS NULL THEN RAISE EXCEPTION 'CORP_CODE_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  PERFORM public._corp_require_hr(acc);
  UPDATE public.corporate_codes SET is_active = coalesce(p_active, false) WHERE id = p_code;
END $$;

-- Someone left the company: HR enters the work e-mail. The answer is the same whether or not that person had joined,
-- so the panel cannot be used to find out who uses Anacan. Only e-mail-joined members can be matched this way.
CREATE OR REPLACE FUNCTION public.corporate_hr_release_email_v1(p_account uuid, p_email_hash text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE r record;
BEGIN
  PERFORM public._corp_require_hr(p_account);
  IF p_email_hash !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'CORP_EMAIL_INVALID' USING ERRCODE = '22023'; END IF;
  FOR r IN SELECT id FROM public.corporate_members WHERE account_id = p_account AND email_hash = p_email_hash AND status = 'active' LOOP
    UPDATE public.corporate_members SET status = 'removed', removed_at = now() WHERE id = r.id;
    PERFORM public._corp_apply_member(r.id);
  END LOOP;
  RETURN jsonb_build_object('ok', true);
END $$;

-- ── Leads (business-lead function, service role) ──────────────────────────────────────
CREATE OR REPLACE FUNCTION public.business_lead_insert_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE iph text := nullif(p->>'ip_hash', ''); recent integer; rid uuid;
BEGIN
  IF iph IS NOT NULL THEN
    SELECT count(*) INTO recent FROM public.business_leads WHERE ip_hash = iph AND created_at > now() - interval '1 hour';
    IF recent >= 5 THEN RAISE EXCEPTION 'LEAD_RATE_LIMIT' USING ERRCODE = '22023'; END IF;
  END IF;
  INSERT INTO public.business_leads (company, name, role, email, phone, company_size, wants_meeting, preferred_time, message, language, source_page, ip_hash)
  VALUES (btrim(p->>'company'), btrim(p->>'name'), nullif(btrim(coalesce(p->>'role', '')), ''), lower(btrim(p->>'email')),
    nullif(btrim(coalesce(p->>'phone', '')), ''), nullif(btrim(coalesce(p->>'company_size', '')), ''), coalesce((p->>'wants_meeting')::boolean, false),
    nullif(btrim(coalesce(p->>'preferred_time', '')), ''), nullif(btrim(coalesce(p->>'message', '')), ''),
    CASE WHEN p->>'language' IN ('az', 'ru', 'en') THEN p->>'language' ELSE 'az' END, left(p->>'source_page', 200), iph)
  RETURNING id INTO rid;
  RETURN jsonb_build_object('id', rid);
END $$;

CREATE OR REPLACE FUNCTION public.business_lead_notified_v1(p_id uuid)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  UPDATE public.business_leads SET notified = true, updated_at = now() WHERE id = p_id
$$;

-- ── Admin (Anacan team) ───────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public._corp_require_admin()
RETURNS void LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_role(auth.uid(), 'admin'::public.app_role) THEN RAISE EXCEPTION 'ADMIN_ONLY' USING ERRCODE = '42501'; END IF;
END $$;

CREATE OR REPLACE FUNCTION public.corporate_admin_list_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._corp_require_admin();
  RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('id', a.id, 'name', a.name, 'email_domains', to_jsonb(a.email_domains), 'seats', a.seats,
    'package', a.package, 'starts_at', a.starts_at, 'ends_at', a.ends_at, 'status', a.status, 'notes', a.notes, 'live', public._corp_live(a),
    'active', public._corp_active_count(a.id),
    'admins', (SELECT coalesce(jsonb_agg(jsonb_build_object('user_id', h.user_id, 'email', u.email)), '[]'::jsonb)
               FROM public.corporate_admins h LEFT JOIN auth.users u ON u.id = h.user_id WHERE h.account_id = a.id),
    'codes', (SELECT count(*) FROM public.corporate_codes c WHERE c.account_id = a.id)) ORDER BY a.created_at DESC)
    FROM public.corporate_accounts a), '[]'::jsonb);
END $$;

CREATE OR REPLACE FUNCTION public.corporate_admin_save_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE rid uuid := nullif(p->>'id', '')::uuid; doms text[]; d text;
BEGIN
  PERFORM public._corp_require_admin();
  doms := ARRAY(SELECT DISTINCT lower(btrim(x)) FROM jsonb_array_elements_text(coalesce(p->'email_domains', '[]'::jsonb)) AS x WHERE btrim(x) <> '');
  FOREACH d IN ARRAY doms LOOP
    IF d !~ '^[a-z0-9-]+(\.[a-z0-9-]+)+$' OR d IN ('gmail.com', 'mail.ru', 'yandex.ru', 'yahoo.com', 'outlook.com', 'hotmail.com', 'icloud.com', 'box.az', 'mail.az') THEN
      RAISE EXCEPTION 'CORP_DOMAIN_INVALID: %', d USING ERRCODE = '22023';
    END IF;
  END LOOP;
  IF rid IS NULL THEN
    INSERT INTO public.corporate_accounts (name, email_domains, seats, package, starts_at, ends_at, status, notes, created_by)
    VALUES (btrim(p->>'name'), doms, (p->>'seats')::integer, coalesce(p->>'package', 'basic'), coalesce((p->>'starts_at')::timestamptz, now()),
      (p->>'ends_at')::timestamptz, coalesce(p->>'status', 'active'), nullif(p->>'notes', ''), auth.uid())
    RETURNING id INTO rid;
  ELSE
    UPDATE public.corporate_accounts SET name = btrim(p->>'name'), email_domains = doms, seats = (p->>'seats')::integer,
      package = coalesce(p->>'package', package), starts_at = coalesce((p->>'starts_at')::timestamptz, starts_at),
      ends_at = (p->>'ends_at')::timestamptz, status = coalesce(p->>'status', status), notes = nullif(p->>'notes', ''), updated_at = now()
    WHERE id = rid;
    IF NOT FOUND THEN RAISE EXCEPTION 'CORP_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  END IF;
  PERFORM public._corp_apply_account(rid);
  RETURN jsonb_build_object('id', rid);
END $$;

CREATE OR REPLACE FUNCTION public.corporate_admin_set_hr_v1(p_account uuid, p_email text, p_add boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE uid uuid;
BEGIN
  PERFORM public._corp_require_admin();
  SELECT u.id INTO uid FROM auth.users u WHERE lower(u.email) = lower(btrim(coalesce(p_email, ''))) LIMIT 1;
  IF uid IS NULL THEN RETURN jsonb_build_object('ok', false, 'error', 'no_account'); END IF;
  IF p_add THEN
    INSERT INTO public.corporate_admins (account_id, user_id) VALUES (p_account, uid) ON CONFLICT DO NOTHING;
  ELSE
    DELETE FROM public.corporate_admins WHERE account_id = p_account AND user_id = uid;
  END IF;
  RETURN jsonb_build_object('ok', true);
END $$;

CREATE OR REPLACE FUNCTION public.corporate_admin_code_create_v1(p_account uuid, p_code text, p_label text, p_max_uses integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE rid uuid; v text := upper(btrim(coalesce(p_code, '')));
BEGIN
  PERFORM public._corp_require_admin();
  IF v = '' THEN RETURN public.corporate_hr_code_create_v1(p_account, p_label, p_max_uses); END IF;
  INSERT INTO public.corporate_codes (account_id, code, label, max_uses, created_by)
  VALUES (p_account, v, nullif(left(btrim(coalesce(p_label, '')), 80), ''), CASE WHEN p_max_uses > 0 THEN p_max_uses END, auth.uid())
  RETURNING id INTO rid;
  RETURN jsonb_build_object('id', rid, 'code', v);
END $$;

CREATE OR REPLACE FUNCTION public.corporate_admin_leads_v1(p_limit integer DEFAULT 200)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._corp_require_admin();
  RETURN coalesce((SELECT jsonb_agg(to_jsonb(l) - 'ip_hash' ORDER BY l.created_at DESC)
    FROM (SELECT * FROM public.business_leads ORDER BY created_at DESC LIMIT least(greatest(coalesce(p_limit, 200), 1), 1000)) l), '[]'::jsonb);
END $$;

CREATE OR REPLACE FUNCTION public.corporate_admin_lead_status_v1(p_id uuid, p_status text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._corp_require_admin();
  UPDATE public.business_leads SET status = p_status, updated_at = now() WHERE id = p_id;
END $$;

-- Nightly / on demand: end Premium rows of accounts whose contract ended (the rows also stop by their end date alone).
CREATE OR REPLACE FUNCTION public.corporate_reconcile_v1()
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE r record; n integer := 0;
BEGIN
  UPDATE public.corporate_accounts SET status = 'ended', updated_at = now() WHERE status = 'active' AND ends_at <= now();
  FOR r IN SELECT id FROM public.corporate_accounts LOOP n := n + public._corp_apply_account(r.id); END LOOP;
  RETURN n;
END $$;

-- ── Grants ─────────────────────────────────────────────────────────────────────────────
DO $$
DECLARE f text;
BEGIN
  FOREACH f IN ARRAY ARRAY[
    'public._corp_live(public.corporate_accounts)', 'public._corp_active_count(uuid)', 'public._corp_apply_member(uuid)',
    'public._corp_apply_account(uuid)', 'public._corp_domain(text)', 'public._corp_join(uuid, uuid, text, uuid, text)',
    'public.corporate_join_code_v1(uuid, text)', 'public.corporate_domain_account_v1(text)', 'public.corporate_join_email_v1(uuid, uuid, text)',
    'public.corporate_my_membership_v1()', 'public._corp_require_hr(uuid)', 'public.corporate_hr_accounts_v1()', 'public._corp_stage_split(uuid, integer)',
    'public.corporate_hr_overview_v1(uuid)', 'public.corporate_hr_code_create_v1(uuid, text, integer)', 'public.corporate_hr_code_toggle_v1(uuid, boolean)',
    'public.corporate_hr_release_email_v1(uuid, text)', 'public.business_lead_insert_v1(jsonb)', 'public.business_lead_notified_v1(uuid)',
    'public._corp_require_admin()', 'public.corporate_admin_list_v1()', 'public.corporate_admin_save_v1(jsonb)',
    'public.corporate_admin_set_hr_v1(uuid, text, boolean)', 'public.corporate_admin_code_create_v1(uuid, text, text, integer)',
    'public.corporate_admin_leads_v1(integer)', 'public.corporate_admin_lead_status_v1(uuid, text)', 'public.corporate_reconcile_v1()'
  ] LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', f);
  END LOOP;
  FOREACH f IN ARRAY ARRAY[
    'public.corporate_my_membership_v1()', 'public.corporate_hr_accounts_v1()', 'public.corporate_hr_overview_v1(uuid)',
    'public.corporate_hr_code_create_v1(uuid, text, integer)', 'public.corporate_hr_code_toggle_v1(uuid, boolean)',
    'public.corporate_hr_release_email_v1(uuid, text)', 'public.corporate_admin_list_v1()', 'public.corporate_admin_save_v1(jsonb)',
    'public.corporate_admin_set_hr_v1(uuid, text, boolean)', 'public.corporate_admin_code_create_v1(uuid, text, text, integer)',
    'public.corporate_admin_leads_v1(integer)', 'public.corporate_admin_lead_status_v1(uuid, text)'
  ] LOOP
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', f);
  END LOOP;
END $$;

DO $$
BEGIN
  IF (SELECT count(*) FROM _anacan_gcp_migration.guarded_relations WHERE schema_name = 'public'
      AND table_name IN ('corporate_accounts', 'corporate_admins', 'corporate_codes', 'corporate_members', 'corporate_email_otps', 'business_leads')) <> 6 THEN
    RAISE EXCEPTION 'CORPORATE_GUARD_ENROLLMENT_INCOMPLETE';
  END IF;
  IF (SELECT count(*) FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND NOT t.tgisinternal AND t.tgname IN ('anacan_gcp_writer_guard', 'anacan_gcp_change', 'anacan_gcp_truncate')
        AND c.relname IN ('corporate_accounts', 'corporate_admins', 'corporate_codes', 'corporate_members', 'corporate_email_otps', 'business_leads')) <> 18 THEN
    RAISE EXCEPTION 'CORPORATE_GUARD_TRIGGERS_INCOMPLETE';
  END IF;
END $$;

COMMIT;
