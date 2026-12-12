-- Supermama partner integration (Baku maternity wellness studio): in-app partner page, class booking, requests,
-- video courses (private bucket, signed URLs), promo codes, ask-an-expert and the Supermama CRM (super.anacan.az).
-- Product spec: content/supermama-integration v2.1 prototype (social media workspace). docs/SUPERMAMA.md.
--
-- Relations (RLS on, no client table grants, CDC + writer guard; access only through the RPCs below):
--   supermama_partners          the partner (one row, slug 'supermama'): contact, working hours, widget origins
--   supermama_staff             partner staff ↔ Anacan account (granted by Anacan admin only): owner | manager | trainer
--   supermama_services          services shown in the app and the website widget (az/ru/en text)
--   supermama_experts           team / experts (name, role, bio, photo); credentials are never invented
--   supermama_classes           class schedule (studio / online), capacity
--   supermama_bookings          class bookings and waitlist (app, CRM, widget)
--   supermama_leads             requests (app one-tap request, website widget, manual: call / Instagram / WhatsApp)
--   supermama_courses           online video courses; publishing needs a medical review (set by Anacan admin)
--   supermama_lessons           lessons; video files live in the PRIVATE bucket supermama-videos (signed URLs only)
--   supermama_orders            course orders (Epoint web, App Store, Google Play, free promo); server-priced
--   supermama_course_access     who may watch which course (granted only by the server after payment)
--   supermama_lesson_progress   resume position per user and lesson
--   supermama_promo_codes       promo codes (pct | fixed | price), priced on the server only
--   supermama_questions         questions to experts and the answers (general guidance, never diagnosis)
--   supermama_push_requests     push campaign requests from the partner; Anacan admin approves
--   supermama_banners           partner banner (Anacan admin approves)
--
-- Feature flags: app_settings key 'supermama' = {enabled, home_card, services, booking, requests, courses, purchase,
-- free_preview, ask_expert, promo_codes, push_campaigns, community_label, banner, website_widget}; every key defaults to
-- false. A feature is on only when `enabled` AND its own key are true (public._sm_flag). Every app RPC and service RPC
-- below re-checks its flag on the server. The CRM itself is not behind a flag (staff prepare content before launch).
--
-- Apply with /home/anacan-runner/run-sql.py on anacan-gcp-candidate (refuses without the guard catalog). Then
-- supabase/tests/supermama.sql (rolls back). Not applied by the author of this migration.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '120s';

DO $$
BEGIN
  IF to_regclass('_anacan_gcp_migration.guarded_relations') IS NULL THEN RAISE EXCEPTION 'SUPERMAMA_GUARD_CATALOG_MISSING'; END IF;
  IF (SELECT count(*) FROM _anacan_gcp_migration.guarded_relations WHERE schema_name = 'public' AND table_name = 'app_settings') <> 1 THEN
    RAISE EXCEPTION 'SUPERMAMA_APP_SETTINGS_GUARD_MISSING';
  END IF;
END $$;

-- ── Tables ─────────────────────────────────────────────────────────────────────────────
CREATE TABLE IF NOT EXISTS public.supermama_partners (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9-]{2,40}$'),
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 2 AND 80),
  phone text CHECK (phone IS NULL OR phone ~ '^[+0-9 ()-]{7,24}$'),
  whatsapp text CHECK (whatsapp IS NULL OR whatsapp ~ '^[+0-9 ()-]{7,24}$'),
  address text CHECK (address IS NULL OR length(address) <= 300),
  instagram text CHECK (instagram IS NULL OR instagram ~ '^[A-Za-z0-9._]{1,40}$'),
  working_hours jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(working_hours) = 'object'),
  sla_minutes integer NOT NULL DEFAULT 60 CHECK (sla_minutes BETWEEN 5 AND 2880),
  website_origins text[] NOT NULL DEFAULT '{}',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.supermama_staff (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.supermama_partners(id) ON DELETE CASCADE,
  user_id uuid NOT NULL,
  role text NOT NULL DEFAULT 'manager' CHECK (role IN ('owner', 'manager', 'trainer')),
  display_name text CHECK (display_name IS NULL OR length(display_name) <= 80),
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (partner_id, user_id)
);
CREATE INDEX IF NOT EXISTS supermama_staff_user_idx ON public.supermama_staff (user_id);

CREATE TABLE IF NOT EXISTS public.supermama_services (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.supermama_partners(id) ON DELETE CASCADE,
  slug text NOT NULL CHECK (slug ~ '^[a-z0-9-]{2,40}$'),
  title jsonb NOT NULL CHECK (jsonb_typeof(title) = 'object' AND length(coalesce(title->>'az', '')) BETWEEN 2 AND 80),
  body jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(body) = 'object'),
  image_key text CHECK (image_key IS NULL OR image_key ~ '^[a-z0-9-]{2,40}$'),
  image_url text CHECK (image_url IS NULL OR image_url ~ '^https://[^\s"''<>]{4,500}$'),
  price_azn numeric(10, 2) CHECK (price_azn IS NULL OR price_azn >= 0),
  duration_min integer CHECK (duration_min IS NULL OR duration_min BETWEEN 5 AND 600),
  bookable boolean NOT NULL DEFAULT true,
  is_active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (partner_id, slug)
);

CREATE TABLE IF NOT EXISTS public.supermama_experts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.supermama_partners(id) ON DELETE CASCADE,
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 2 AND 80),
  role jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(role) = 'object'),
  bio jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(bio) = 'object'),
  photo_url text CHECK (photo_url IS NULL OR photo_url ~ '^https://[^\s"''<>]{4,500}$'),
  credentials_checked boolean NOT NULL DEFAULT false,
  answers_questions boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.supermama_classes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.supermama_partners(id) ON DELETE CASCADE,
  service_id uuid REFERENCES public.supermama_services(id) ON DELETE SET NULL,
  expert_id uuid REFERENCES public.supermama_experts(id) ON DELETE SET NULL,
  title text NOT NULL CHECK (length(btrim(title)) BETWEEN 2 AND 120),
  starts_at timestamptz NOT NULL,
  duration_min integer NOT NULL DEFAULT 60 CHECK (duration_min BETWEEN 5 AND 600),
  capacity integer NOT NULL DEFAULT 10 CHECK (capacity BETWEEN 1 AND 1000),
  location text NOT NULL DEFAULT 'studio' CHECK (location IN ('studio', 'online')),
  price_azn numeric(10, 2) CHECK (price_azn IS NULL OR price_azn >= 0),
  status text NOT NULL DEFAULT 'scheduled' CHECK (status IN ('scheduled', 'cancelled')),
  notes text CHECK (notes IS NULL OR length(notes) <= 1000),
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS supermama_classes_time_idx ON public.supermama_classes (partner_id, starts_at);

CREATE TABLE IF NOT EXISTS public.supermama_leads (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.supermama_partners(id) ON DELETE CASCADE,
  user_id uuid,
  source text NOT NULL CHECK (source IN ('app', 'widget', 'instagram', 'whatsapp', 'call', 'walk_in', 'other')),
  service_id uuid REFERENCES public.supermama_services(id) ON DELETE SET NULL,
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 80),
  phone text CHECK (phone IS NULL OR phone ~ '^[+0-9 ()-]{7,24}$'),
  email text CHECK (email IS NULL OR (email = lower(email) AND length(email) BETWEEN 3 AND 254)),
  contact_pref text NOT NULL DEFAULT 'call' CHECK (contact_pref IN ('call', 'whatsapp')),
  preferred_time text CHECK (preferred_time IS NULL OR preferred_time IN ('morning', 'afternoon', 'evening', 'any')),
  stage_note text CHECK (stage_note IS NULL OR length(stage_note) <= 60),
  message text CHECK (message IS NULL OR length(message) <= 1000),
  stage text NOT NULL DEFAULT 'new' CHECK (stage IN ('new', 'contacted', 'scheduled', 'paid', 'lost')),
  lost_reason text CHECK (lost_reason IS NULL OR length(lost_reason) <= 200),
  owner_staff_id uuid REFERENCES public.supermama_staff(id) ON DELETE SET NULL,
  next_step_at timestamptz,
  notes text CHECK (notes IS NULL OR length(notes) <= 4000),
  consent_version text CHECK (consent_version IS NULL OR consent_version ~ '^[a-z0-9-]{3,40}$'),
  consent_at timestamptz,
  ip_hash text CHECK (ip_hash IS NULL OR ip_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  -- Leads from the app or the website must carry the person's consent to share contact data with the partner.
  CHECK (source NOT IN ('app', 'widget') OR consent_at IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS supermama_leads_stage_idx ON public.supermama_leads (partner_id, stage, created_at DESC);
CREATE INDEX IF NOT EXISTS supermama_leads_user_idx ON public.supermama_leads (user_id, created_at DESC) WHERE user_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS supermama_leads_ip_idx ON public.supermama_leads (ip_hash, created_at) WHERE ip_hash IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.supermama_bookings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  class_id uuid NOT NULL REFERENCES public.supermama_classes(id) ON DELETE CASCADE,
  user_id uuid,
  lead_id uuid REFERENCES public.supermama_leads(id) ON DELETE SET NULL,
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 80),
  phone text CHECK (phone IS NULL OR phone ~ '^[+0-9 ()-]{7,24}$'),
  status text NOT NULL DEFAULT 'booked' CHECK (status IN ('booked', 'waitlist', 'cancelled', 'attended', 'no_show')),
  source text NOT NULL DEFAULT 'app' CHECK (source IN ('app', 'crm', 'widget')),
  consent_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (source <> 'app' OR consent_at IS NOT NULL)
);
CREATE UNIQUE INDEX IF NOT EXISTS supermama_bookings_one_per_user ON public.supermama_bookings (class_id, user_id) WHERE user_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS supermama_bookings_class_idx ON public.supermama_bookings (class_id, status, created_at);

CREATE TABLE IF NOT EXISTS public.supermama_courses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.supermama_partners(id) ON DELETE CASCADE,
  title jsonb NOT NULL CHECK (jsonb_typeof(title) = 'object' AND length(coalesce(title->>'az', '')) BETWEEN 2 AND 120),
  body jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(body) = 'object'),
  cover_url text CHECK (cover_url IS NULL OR cover_url ~ '^https://[^\s"''<>]{4,500}$'),
  cover_key text CHECK (cover_key IS NULL OR cover_key ~ '^[a-z0-9-]{2,40}$'),
  price_azn numeric(10, 2) NOT NULL DEFAULT 14.99 CHECK (price_azn > 0 AND price_azn <= 1000),
  compare_at_azn numeric(10, 2) CHECK (compare_at_azn IS NULL OR compare_at_azn > 0),
  expert_id uuid REFERENCES public.supermama_experts(id) ON DELETE SET NULL,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'unpublished')),
  medical_reviewer text CHECK (medical_reviewer IS NULL OR length(btrim(medical_reviewer)) BETWEEN 2 AND 120),
  medical_reviewed_at timestamptz,
  medical_review_note text CHECK (medical_review_note IS NULL OR length(medical_review_note) <= 1000),
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  -- Health safety: a course is never published in the app without a recorded medical review.
  CONSTRAINT supermama_courses_review_before_publish CHECK (status <> 'published' OR (medical_reviewer IS NOT NULL AND medical_reviewed_at IS NOT NULL))
);

CREATE TABLE IF NOT EXISTS public.supermama_lessons (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  course_id uuid NOT NULL REFERENCES public.supermama_courses(id) ON DELETE CASCADE,
  title jsonb NOT NULL CHECK (jsonb_typeof(title) = 'object' AND length(coalesce(title->>'az', '')) BETWEEN 1 AND 120),
  body jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(body) = 'object'),
  position integer NOT NULL DEFAULT 0,
  duration_sec integer CHECK (duration_sec IS NULL OR duration_sec BETWEEN 1 AND 36000),
  is_free_preview boolean NOT NULL DEFAULT false,
  video_path text CHECK (video_path IS NULL OR video_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[0-9a-f-]{36}\.(mp4|m4v|webm|mov)$'),
  video_mime text CHECK (video_mime IS NULL OR video_mime IN ('video/mp4', 'video/webm', 'video/quicktime', 'video/x-m4v')),
  video_size bigint CHECK (video_size IS NULL OR video_size > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS supermama_lessons_course_idx ON public.supermama_lessons (course_id, position);

CREATE TABLE IF NOT EXISTS public.supermama_promo_codes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.supermama_partners(id) ON DELETE CASCADE,
  code text NOT NULL UNIQUE CHECK (code ~ '^[A-Z0-9][A-Z0-9-]{2,31}$'),
  kind text NOT NULL CHECK (kind IN ('pct', 'fixed', 'price')),
  value numeric(10, 2) NOT NULL CHECK (value >= 0 AND (kind <> 'pct' OR value <= 100)),
  scope text NOT NULL DEFAULT 'course' CHECK (scope IN ('course', 'studio', 'all')),
  course_id uuid REFERENCES public.supermama_courses(id) ON DELETE CASCADE,
  max_uses integer CHECK (max_uses IS NULL OR max_uses BETWEEN 1 AND 100000),
  used_count integer NOT NULL DEFAULT 0 CHECK (used_count >= 0),
  starts_at timestamptz,
  ends_at timestamptz,
  is_active boolean NOT NULL DEFAULT true,
  label text CHECK (label IS NULL OR length(label) <= 80),
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.supermama_orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.supermama_partners(id) ON DELETE CASCADE,
  user_id uuid,
  course_id uuid NOT NULL REFERENCES public.supermama_courses(id) ON DELETE RESTRICT,
  provider text NOT NULL CHECK (provider IN ('epoint', 'app_store', 'play_store', 'promo', 'manual')),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'paid', 'failed', 'refunded', 'cancelled')),
  list_price numeric(10, 2) NOT NULL CHECK (list_price >= 0),
  discount numeric(10, 2) NOT NULL DEFAULT 0 CHECK (discount >= 0),
  amount numeric(10, 2) NOT NULL CHECK (amount >= 0),
  currency text NOT NULL DEFAULT 'AZN' CHECK (currency ~ '^[A-Z]{3}$'),
  promo_id uuid REFERENCES public.supermama_promo_codes(id) ON DELETE SET NULL,
  promo_code text,
  provider_ref text UNIQUE CHECK (provider_ref IS NULL OR length(provider_ref) BETWEEN 3 AND 200),
  provider_transaction text CHECK (provider_transaction IS NULL OR length(provider_transaction) <= 128),
  provider_status text CHECK (provider_status IS NULL OR length(provider_status) <= 40),
  product_id text CHECK (product_id IS NULL OR length(product_id) <= 160),
  platform text NOT NULL DEFAULT 'web' CHECK (platform IN ('ios', 'android', 'web')),
  created_at timestamptz NOT NULL DEFAULT now(),
  paid_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (amount = list_price - discount OR provider IN ('app_store', 'play_store'))
);
CREATE INDEX IF NOT EXISTS supermama_orders_user_idx ON public.supermama_orders (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS supermama_orders_partner_idx ON public.supermama_orders (partner_id, status, created_at DESC);

CREATE TABLE IF NOT EXISTS public.supermama_course_access (
  user_id uuid NOT NULL,
  course_id uuid NOT NULL REFERENCES public.supermama_courses(id) ON DELETE CASCADE,
  order_id uuid REFERENCES public.supermama_orders(id) ON DELETE SET NULL,
  source text NOT NULL CHECK (source IN ('epoint', 'app_store', 'play_store', 'promo', 'manual')),
  granted_at timestamptz NOT NULL DEFAULT now(),
  revoked_at timestamptz,
  PRIMARY KEY (user_id, course_id)
);

CREATE TABLE IF NOT EXISTS public.supermama_lesson_progress (
  user_id uuid NOT NULL,
  lesson_id uuid NOT NULL REFERENCES public.supermama_lessons(id) ON DELETE CASCADE,
  position_sec integer NOT NULL DEFAULT 0 CHECK (position_sec BETWEEN 0 AND 36000),
  completed boolean NOT NULL DEFAULT false,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, lesson_id)
);

CREATE TABLE IF NOT EXISTS public.supermama_questions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.supermama_partners(id) ON DELETE CASCADE,
  user_id uuid NOT NULL,
  expert_id uuid REFERENCES public.supermama_experts(id) ON DELETE SET NULL,
  question text NOT NULL CHECK (length(btrim(question)) BETWEEN 10 AND 1500),
  answer text CHECK (answer IS NULL OR length(btrim(answer)) BETWEEN 2 AND 4000),
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'answered', 'declined')),
  answered_by uuid,
  consent_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  answered_at timestamptz,
  CHECK (status <> 'answered' OR answer IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS supermama_questions_user_idx ON public.supermama_questions (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS supermama_questions_partner_idx ON public.supermama_questions (partner_id, status, created_at);

CREATE TABLE IF NOT EXISTS public.supermama_push_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.supermama_partners(id) ON DELETE CASCADE,
  title text NOT NULL CHECK (length(btrim(title)) BETWEEN 2 AND 60),
  body text NOT NULL CHECK (length(btrim(body)) BETWEEN 2 AND 180),
  audience jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(audience) = 'object'),
  target text NOT NULL DEFAULT 'hub' CHECK (target IN ('hub', 'course', 'schedule')),
  send_after timestamptz,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected', 'sent', 'withdrawn')),
  requested_by uuid,
  reviewed_by uuid,
  reviewed_at timestamptz,
  review_note text CHECK (review_note IS NULL OR length(review_note) <= 500),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.supermama_banners (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.supermama_partners(id) ON DELETE CASCADE,
  title jsonb NOT NULL CHECK (jsonb_typeof(title) = 'object' AND length(coalesce(title->>'az', '')) BETWEEN 2 AND 80),
  subtitle jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(subtitle) = 'object'),
  cta jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(cta) = 'object'),
  image_url text CHECK (image_url IS NULL OR image_url ~ '^https://[^\s"''<>]{4,500}$'),
  target text NOT NULL DEFAULT 'hub' CHECK (target IN ('hub', 'course', 'schedule')),
  course_id uuid REFERENCES public.supermama_courses(id) ON DELETE SET NULL,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  is_active boolean NOT NULL DEFAULT false,
  starts_at timestamptz,
  ends_at timestamptz,
  reviewed_by uuid,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['supermama_partners', 'supermama_staff', 'supermama_services', 'supermama_experts', 'supermama_classes',
    'supermama_leads', 'supermama_bookings', 'supermama_courses', 'supermama_lessons', 'supermama_promo_codes', 'supermama_orders',
    'supermama_course_access', 'supermama_lesson_progress', 'supermama_questions', 'supermama_push_requests', 'supermama_banners'] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC, anon, authenticated', t);
    EXECUTE format('GRANT ALL ON public.%I TO service_role', t);
    INSERT INTO _anacan_gcp_migration.guarded_relations (schema_name, table_name, primary_key)
    VALUES ('public', t, CASE t WHEN 'supermama_course_access' THEN ARRAY['user_id', 'course_id']
                                WHEN 'supermama_lesson_progress' THEN ARRAY['user_id', 'lesson_id'] ELSE ARRAY['id'] END)
    ON CONFLICT DO NOTHING;
    EXECUTE format('DROP TRIGGER IF EXISTS anacan_gcp_writer_guard ON public.%I', t);
    EXECUTE format('DROP TRIGGER IF EXISTS anacan_gcp_change ON public.%I', t);
    EXECUTE format('DROP TRIGGER IF EXISTS anacan_gcp_truncate ON public.%I', t);
    EXECUTE format('CREATE TRIGGER anacan_gcp_writer_guard BEFORE INSERT OR DELETE OR UPDATE OR TRUNCATE ON public.%I FOR EACH STATEMENT EXECUTE FUNCTION _anacan_gcp_migration.guard_write()', t);
    EXECUTE format('CREATE TRIGGER anacan_gcp_change AFTER INSERT OR DELETE OR UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION _anacan_gcp_migration.capture_change()', t);
    EXECUTE format('CREATE TRIGGER anacan_gcp_truncate AFTER TRUNCATE ON public.%I FOR EACH STATEMENT EXECUTE FUNCTION _anacan_gcp_migration.capture_change()', t);
  END LOOP;
END $$;

-- ── Seed: the partner, its service catalogue (names only) and an empty draft course ──────────
-- Contact details, prices, descriptions, schedule and experts are entered by Supermama in the CRM ({{NEEDED}}).
INSERT INTO public.supermama_partners (slug, name) VALUES ('supermama', 'Supermama') ON CONFLICT (slug) DO NOTHING;
INSERT INTO public.supermama_services (partner_id, slug, title, image_key, sort_order)
SELECT p.id, s.slug, s.title, s.slug, s.ord
  FROM public.supermama_partners p,
  (VALUES
    ('yoqa-pilates', jsonb_build_object('az', 'Yoqa və pilates', 'ru', 'Йога и пилатес', 'en', 'Yoga and pilates'), 1),
    ('fitnes', jsonb_build_object('az', 'Fitnes', 'ru', 'Фитнес', 'en', 'Fitness'), 2),
    ('masaj', jsonb_build_object('az', 'Masaj', 'ru', 'Массаж', 'en', 'Massage'), 3),
    ('emizdirme', jsonb_build_object('az', 'Əmizdirmə üzrə məsləhət', 'ru', 'Консультация по грудному вскармливанию', 'en', 'Breastfeeding consultation'), 4),
    ('dogusdan-sonra-berpa', jsonb_build_object('az', 'Doğuşdan sonra bərpa', 'ru', 'Восстановление после родов', 'en', 'Postnatal recovery'), 5),
    ('psixoloji-destek', jsonb_build_object('az', 'Psixoloji məsləhət', 'ru', 'Психологическая консультация', 'en', 'Psychological consultation'), 6),
    ('muhazireler', jsonb_build_object('az', 'Mühazirələr', 'ru', 'Лекции', 'en', 'Lectures'), 7)
  ) AS s(slug, title, ord)
 WHERE p.slug = 'supermama'
ON CONFLICT (partner_id, slug) DO NOTHING;
INSERT INTO public.supermama_courses (partner_id, title, price_azn, compare_at_azn, status)
SELECT p.id, jsonb_build_object('az', '{{NEEDED: kursun adı}}'), 14.99, 20.00, 'draft'
  FROM public.supermama_partners p
 WHERE p.slug = 'supermama' AND NOT EXISTS (SELECT 1 FROM public.supermama_courses c WHERE c.partner_id = p.id);

-- Feature flags: one record, every feature off until an Anacan admin switches it on.
INSERT INTO public.app_settings (key, value, description)
SELECT 'supermama',
       jsonb_build_object('enabled', false, 'home_card', false, 'services', false, 'booking', false, 'requests', false,
         'courses', false, 'purchase', false, 'free_preview', false, 'ask_expert', false, 'promo_codes', false,
         'push_campaigns', false, 'community_label', false, 'banner', false, 'website_widget', false),
       'Supermama inteqrasiyası: hər funksiya üçün ayrıca açar (Admin › Supermama). enabled=false hamısını bağlayır.'
 WHERE NOT EXISTS (SELECT 1 FROM public.app_settings WHERE key = 'supermama');

-- ── Helpers ────────────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public._sm_flag_keys()
RETURNS text[] LANGUAGE sql IMMUTABLE SET search_path = pg_catalog AS $$
  SELECT ARRAY['enabled', 'home_card', 'services', 'booking', 'requests', 'courses', 'purchase', 'free_preview', 'ask_expert',
    'promo_codes', 'push_campaigns', 'community_label', 'banner', 'website_widget']
$$;

-- The stored record, normalised (the generic admin settings writer may have stored it as a JSON string).
CREATE OR REPLACE FUNCTION public._sm_settings()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE v jsonb;
BEGIN
  SELECT value INTO v FROM public.app_settings WHERE key = 'supermama';
  IF v IS NOT NULL AND jsonb_typeof(v) = 'string' THEN
    BEGIN v := (v #>> '{}')::jsonb; EXCEPTION WHEN others THEN v := NULL; END;
  END IF;
  IF v IS NULL OR jsonb_typeof(v) <> 'object' THEN RETURN '{}'::jsonb; END IF;
  RETURN v;
END $$;

-- On only when the whole integration AND this feature are switched on (strict booleans; anything else is off).
CREATE OR REPLACE FUNCTION public._sm_flag(p_key text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT coalesce((public._sm_settings()->'enabled') = 'true'::jsonb, false)
     AND (p_key = 'enabled' OR coalesce((public._sm_settings()->p_key) = 'true'::jsonb, false))
$$;

CREATE OR REPLACE FUNCTION public._sm_require_flag(p_key text)
RETURNS void LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF NOT public._sm_flag(p_key) THEN RAISE EXCEPTION 'SM_FEATURE_OFF: %', p_key USING ERRCODE = '42501'; END IF;
END $$;

CREATE OR REPLACE FUNCTION public._sm_partner_id()
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT id FROM public.supermama_partners WHERE slug = 'supermama'
$$;

CREATE OR REPLACE FUNCTION public._sm_t(p jsonb, p_lang text)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = pg_catalog AS $$
  SELECT coalesce(nullif(p->>coalesce(p_lang, 'az'), ''), nullif(p->>'az', ''), nullif(p->>'en', ''), '')
$$;

-- Clean {az, ru, en} text object from client input (other keys dropped, trimmed, length-capped).
CREATE OR REPLACE FUNCTION public._sm_i18n(p jsonb, p_max integer)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path = pg_catalog AS $$
  SELECT coalesce(jsonb_object_agg(k, left(btrim(p->>k), p_max)) FILTER (WHERE btrim(coalesce(p->>k, '')) <> ''), '{}'::jsonb)
  FROM unnest(ARRAY['az', 'ru', 'en']) AS k
  WHERE p IS NOT NULL AND jsonb_typeof(p) = 'object'
$$;

CREATE OR REPLACE FUNCTION public._sm_is_admin()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT auth.uid() IS NOT NULL AND public.has_role(auth.uid(), 'admin'::public.app_role)
$$;

CREATE OR REPLACE FUNCTION public._sm_require_admin()
RETURNS void LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF NOT public._sm_is_admin() THEN RAISE EXCEPTION 'ADMIN_ONLY' USING ERRCODE = '42501'; END IF;
END $$;

-- Staff role of a user ('owner' | 'manager' | 'trainer'), 'admin' for Anacan admins, NULL otherwise.
CREATE OR REPLACE FUNCTION public._sm_staff_role(p_user uuid)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT CASE WHEN p_user IS NULL THEN NULL
              WHEN public.has_role(p_user, 'admin'::public.app_role) THEN 'admin'
              ELSE (SELECT s.role FROM public.supermama_staff s WHERE s.user_id = p_user AND s.partner_id = public._sm_partner_id()) END
$$;

-- CRM guard: any staff member; p_manager = true needs owner / manager (or Anacan admin).
CREATE OR REPLACE FUNCTION public._sm_require_staff(p_manager boolean DEFAULT true)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE r text;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  r := public._sm_staff_role(auth.uid());
  IF r IS NULL THEN RAISE EXCEPTION 'SM_STAFF_ONLY' USING ERRCODE = '42501'; END IF;
  IF p_manager AND r = 'trainer' THEN RAISE EXCEPTION 'SM_MANAGER_ONLY' USING ERRCODE = '42501'; END IF;
  RETURN r;
END $$;

CREATE OR REPLACE FUNCTION public._sm_course_live(c public.supermama_courses)
RETURNS boolean LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
  SELECT c.status = 'published' AND c.medical_reviewer IS NOT NULL AND c.medical_reviewed_at IS NOT NULL
$$;

CREATE OR REPLACE FUNCTION public._sm_has_access(p_user uuid, p_course uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT p_user IS NOT NULL AND EXISTS (SELECT 1 FROM public.supermama_course_access a
    WHERE a.user_id = p_user AND a.course_id = p_course AND a.revoked_at IS NULL)
$$;

CREATE OR REPLACE FUNCTION public._sm_phone(p text)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = pg_catalog AS $$
  SELECT CASE WHEN btrim(coalesce(p, '')) = '' THEN NULL
              WHEN btrim(p) ~ '^[+0-9 ()-]{7,24}$' AND length(regexp_replace(p, '\D', '', 'g')) BETWEEN 7 AND 15 THEN btrim(p)
              ELSE 'INVALID' END
$$;

-- ── Pricing (server-side only; mirrored by supabase/functions/_shared/supermama-pricing.ts) ─────────────
-- pct: price minus percent (rounded to cents) · fixed: minus an amount · price: a fixed final price. Never below 0.
CREATE OR REPLACE FUNCTION public._sm_discount(p_kind text, p_value numeric, p_list numeric)
RETURNS numeric LANGUAGE sql IMMUTABLE SET search_path = pg_catalog AS $$
  SELECT round(least(p_list, greatest(0, CASE p_kind
    WHEN 'pct' THEN round(p_list * least(p_value, 100) / 100, 2)
    WHEN 'fixed' THEN p_value
    WHEN 'price' THEN p_list - p_value
    ELSE 0 END)), 2)
$$;

-- Quote for a course with an optional promo code. promo_error is set (and no discount applied) when the code does not apply.
CREATE OR REPLACE FUNCTION public._sm_price(p_course uuid, p_promo text, p_lock boolean DEFAULT false)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.supermama_courses; pr public.supermama_promo_codes; v_code text := upper(btrim(coalesce(p_promo, ''))); err text; disc numeric := 0;
BEGIN
  SELECT * INTO c FROM public.supermama_courses WHERE id = p_course;
  IF NOT FOUND THEN RAISE EXCEPTION 'SM_COURSE_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_code <> '' THEN
    IF NOT public._sm_flag('promo_codes') THEN err := 'PROMOS_OFF';
    ELSE
      IF p_lock THEN SELECT * INTO pr FROM public.supermama_promo_codes x WHERE x.code = v_code FOR UPDATE;
      ELSE SELECT * INTO pr FROM public.supermama_promo_codes x WHERE x.code = v_code; END IF;
      IF pr.id IS NULL THEN err := 'PROMO_NOT_FOUND';
      ELSIF NOT pr.is_active THEN err := 'PROMO_INACTIVE';
      ELSIF pr.starts_at IS NOT NULL AND pr.starts_at > now() THEN err := 'PROMO_NOT_STARTED';
      ELSIF pr.ends_at IS NOT NULL AND pr.ends_at <= now() THEN err := 'PROMO_EXPIRED';
      ELSIF pr.max_uses IS NOT NULL AND pr.used_count >= pr.max_uses THEN err := 'PROMO_USED_UP';
      ELSIF pr.scope = 'studio' OR (pr.course_id IS NOT NULL AND pr.course_id <> c.id) OR pr.partner_id <> c.partner_id THEN err := 'PROMO_SCOPE';
      ELSE disc := public._sm_discount(pr.kind, pr.value, c.price_azn);
      END IF;
    END IF;
  END IF;
  RETURN jsonb_build_object('course_id', c.id, 'list', c.price_azn, 'compare_at', c.compare_at_azn, 'discount', disc,
    'amount', c.price_azn - disc, 'currency', 'AZN',
    'promo_id', CASE WHEN err IS NULL AND v_code <> '' THEN pr.id END, 'promo_code', CASE WHEN err IS NULL AND v_code <> '' THEN v_code END,
    'promo_error', err);
END $$;

-- ── App: flags, catalogue, schedule, booking, requests ─────────────────────────────────────
-- Every key, already AND-ed with `enabled`. Anyone may read it (the website widget checks it too).
CREATE OR REPLACE FUNCTION public.supermama_flags_v1()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT jsonb_object_agg(k, public._sm_flag(k)) FROM unnest(public._sm_flag_keys()) AS k
$$;

CREATE OR REPLACE FUNCTION public._sm_course_json(c public.supermama_courses, p_lang text, p_user uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT jsonb_build_object('id', c.id, 'title', public._sm_t(c.title, p_lang), 'body', public._sm_t(c.body, p_lang),
    'cover_url', c.cover_url, 'cover_key', c.cover_key, 'price', c.price_azn, 'compare_at', c.compare_at_azn, 'currency', 'AZN',
    'expert_id', c.expert_id,
    'lessons', (SELECT count(*) FROM public.supermama_lessons l WHERE l.course_id = c.id),
    'free_lessons', (SELECT count(*) FROM public.supermama_lessons l WHERE l.course_id = c.id AND l.is_free_preview AND l.video_path IS NOT NULL),
    'duration_sec', (SELECT coalesce(sum(l.duration_sec), 0) FROM public.supermama_lessons l WHERE l.course_id = c.id),
    'owned', public._sm_has_access(p_user, c.id),
    'medical_reviewer', c.medical_reviewer, 'medical_reviewed_at', c.medical_reviewed_at)
$$;

-- The partner page in one call. Sections whose flag is off are left out; {enabled:false} when the integration is off.
CREATE OR REPLACE FUNCTION public.supermama_catalog_v1(p_language text DEFAULT 'az')
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE p public.supermama_partners; lang text := CASE WHEN p_language IN ('az', 'ru', 'en') THEN p_language ELSE 'en' END; out jsonb;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  IF NOT public._sm_flag('enabled') THEN RETURN jsonb_build_object('enabled', false); END IF;
  SELECT * INTO p FROM public.supermama_partners WHERE id = public._sm_partner_id();
  out := jsonb_build_object('enabled', true, 'flags', public.supermama_flags_v1(),
    'partner', jsonb_build_object('name', p.name, 'phone', p.phone, 'whatsapp', p.whatsapp, 'address', p.address,
      'instagram', p.instagram, 'working_hours', p.working_hours));
  IF public._sm_flag('services') OR public._sm_flag('booking') OR public._sm_flag('requests') THEN
    out := out || jsonb_build_object('services', coalesce((SELECT jsonb_agg(jsonb_build_object('id', s.id, 'slug', s.slug,
      'title', public._sm_t(s.title, lang), 'body', public._sm_t(s.body, lang), 'image_key', s.image_key, 'image_url', s.image_url,
      'price', s.price_azn, 'duration_min', s.duration_min, 'bookable', s.bookable) ORDER BY s.sort_order, s.slug)
      FROM public.supermama_services s WHERE s.partner_id = p.id AND s.is_active), '[]'::jsonb));
    out := out || jsonb_build_object('experts', coalesce((SELECT jsonb_agg(jsonb_build_object('id', e.id, 'name', e.name,
      'role', public._sm_t(e.role, lang), 'bio', public._sm_t(e.bio, lang), 'photo_url', e.photo_url,
      'answers_questions', e.answers_questions AND public._sm_flag('ask_expert')) ORDER BY e.sort_order, e.name)
      FROM public.supermama_experts e WHERE e.partner_id = p.id AND e.is_active), '[]'::jsonb));
  END IF;
  IF public._sm_flag('courses') THEN
    out := out || jsonb_build_object('courses', coalesce((SELECT jsonb_agg(public._sm_course_json(c, lang, auth.uid()) ORDER BY c.sort_order, c.created_at)
      FROM public.supermama_courses c WHERE c.partner_id = p.id AND public._sm_course_live(c)), '[]'::jsonb));
  END IF;
  IF public._sm_flag('banner') THEN
    out := out || jsonb_build_object('banner', (SELECT jsonb_build_object('id', b.id, 'title', public._sm_t(b.title, lang),
      'subtitle', public._sm_t(b.subtitle, lang), 'cta', public._sm_t(b.cta, lang), 'image_url', b.image_url, 'target', b.target, 'course_id', b.course_id)
      FROM public.supermama_banners b WHERE b.partner_id = p.id AND b.status = 'approved' AND b.is_active
        AND (b.starts_at IS NULL OR b.starts_at <= now()) AND (b.ends_at IS NULL OR b.ends_at > now())
      ORDER BY b.updated_at DESC LIMIT 1));
  END IF;
  RETURN out;
END $$;

-- Upcoming classes with free places and the caller's own booking.
CREATE OR REPLACE FUNCTION public.supermama_schedule_v1(p_days integer DEFAULT 14)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  PERFORM public._sm_require_flag('booking');
  RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('id', c.id, 'title', c.title, 'service_id', c.service_id, 'expert_id', c.expert_id,
      'expert', (SELECT e.name FROM public.supermama_experts e WHERE e.id = c.expert_id),
      'starts_at', c.starts_at, 'duration_min', c.duration_min, 'location', c.location, 'price', c.price_azn, 'capacity', c.capacity,
      'free', greatest(0, c.capacity - (SELECT count(*) FROM public.supermama_bookings b WHERE b.class_id = c.id AND b.status IN ('booked', 'attended'))),
      'my_booking', (SELECT jsonb_build_object('id', b.id, 'status', b.status) FROM public.supermama_bookings b
                     WHERE b.class_id = c.id AND b.user_id = auth.uid() AND b.status IN ('booked', 'waitlist')))
    ORDER BY c.starts_at)
    FROM public.supermama_classes c
    WHERE c.partner_id = public._sm_partner_id() AND c.status = 'scheduled'
      AND c.starts_at > now() AND c.starts_at < now() + make_interval(days => least(greatest(coalesce(p_days, 14), 1), 60))), '[]'::jsonb);
END $$;

-- Book a place (or join the waitlist when full). The person confirms sharing name + phone with Supermama.
CREATE OR REPLACE FUNCTION public.supermama_book_v1(p_class uuid, p_name text, p_phone text, p_consent text)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.supermama_classes; taken integer; st text; v_phone text := public._sm_phone(p_phone); prev public.supermama_bookings; bid uuid; recent integer;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  PERFORM public._sm_require_flag('booking');
  IF p_consent IS DISTINCT FROM 'supermama-contact-v1' THEN RAISE EXCEPTION 'SM_CONSENT_REQUIRED' USING ERRCODE = '22023'; END IF;
  IF length(btrim(coalesce(p_name, ''))) NOT BETWEEN 1 AND 80 THEN RAISE EXCEPTION 'SM_NAME_INVALID' USING ERRCODE = '22023'; END IF;
  IF v_phone IS NULL OR v_phone = 'INVALID' THEN RAISE EXCEPTION 'SM_PHONE_INVALID' USING ERRCODE = '22023'; END IF;
  SELECT * INTO c FROM public.supermama_classes WHERE id = p_class AND partner_id = public._sm_partner_id() FOR UPDATE;
  IF NOT FOUND OR c.status <> 'scheduled' OR c.starts_at <= now() THEN RAISE EXCEPTION 'SM_CLASS_UNAVAILABLE' USING ERRCODE = '22023'; END IF;
  SELECT count(*) INTO recent FROM public.supermama_bookings WHERE user_id = auth.uid() AND created_at > now() - interval '1 day';
  IF recent >= 10 THEN RAISE EXCEPTION 'SM_RATE_LIMIT' USING ERRCODE = '22023'; END IF;
  SELECT count(*) INTO taken FROM public.supermama_bookings WHERE class_id = c.id AND status IN ('booked', 'attended');
  st := CASE WHEN taken < c.capacity THEN 'booked' ELSE 'waitlist' END;
  SELECT * INTO prev FROM public.supermama_bookings WHERE class_id = c.id AND user_id = auth.uid();
  IF FOUND THEN
    IF prev.status IN ('booked', 'waitlist', 'attended') THEN RETURN jsonb_build_object('id', prev.id, 'status', prev.status, 'already', true); END IF;
    UPDATE public.supermama_bookings SET status = st, name = btrim(p_name), phone = v_phone, consent_at = now(), updated_at = now()
     WHERE id = prev.id RETURNING id INTO bid;
  ELSE
    INSERT INTO public.supermama_bookings (class_id, user_id, name, phone, status, source, consent_at)
    VALUES (c.id, auth.uid(), btrim(p_name), v_phone, st, 'app', now()) RETURNING id INTO bid;
  END IF;
  RETURN jsonb_build_object('id', bid, 'status', st, 'already', false);
END $$;

CREATE OR REPLACE FUNCTION public._sm_promote_waitlist(p_class uuid)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.supermama_classes; taken integer; nxt uuid;
BEGIN
  SELECT * INTO c FROM public.supermama_classes WHERE id = p_class FOR UPDATE;
  LOOP
    SELECT count(*) INTO taken FROM public.supermama_bookings WHERE class_id = p_class AND status IN ('booked', 'attended');
    EXIT WHEN taken >= c.capacity;
    SELECT id INTO nxt FROM public.supermama_bookings WHERE class_id = p_class AND status = 'waitlist' ORDER BY created_at LIMIT 1;
    EXIT WHEN nxt IS NULL;
    UPDATE public.supermama_bookings SET status = 'booked', updated_at = now() WHERE id = nxt;
  END LOOP;
END $$;

CREATE OR REPLACE FUNCTION public.supermama_booking_cancel_v1(p_booking uuid)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE b public.supermama_bookings;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  PERFORM public._sm_require_flag('booking');
  SELECT * INTO b FROM public.supermama_bookings WHERE id = p_booking AND user_id = auth.uid();
  IF NOT FOUND THEN RAISE EXCEPTION 'SM_BOOKING_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  UPDATE public.supermama_bookings SET status = 'cancelled', updated_at = now() WHERE id = b.id AND status IN ('booked', 'waitlist');
  PERFORM public._sm_promote_waitlist(b.class_id);
END $$;

-- One-tap request from the app. Contact data is shared only with this explicit consent; the pregnancy week /
-- baby age note is a separate opt-in (health data) and stays NULL unless the person ticks it.
CREATE OR REPLACE FUNCTION public.supermama_request_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE v_phone text := public._sm_phone(p->>'phone'); svc uuid; recent integer; rid uuid; pref text := coalesce(p->>'contact_pref', 'call');
  tm text := nullif(p->>'preferred_time', '');
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  PERFORM public._sm_require_flag('requests');
  IF p->>'consent' IS DISTINCT FROM 'supermama-contact-v1' THEN RAISE EXCEPTION 'SM_CONSENT_REQUIRED' USING ERRCODE = '22023'; END IF;
  IF length(btrim(coalesce(p->>'name', ''))) NOT BETWEEN 1 AND 80 THEN RAISE EXCEPTION 'SM_NAME_INVALID' USING ERRCODE = '22023'; END IF;
  IF v_phone IS NULL OR v_phone = 'INVALID' THEN RAISE EXCEPTION 'SM_PHONE_INVALID' USING ERRCODE = '22023'; END IF;
  IF pref NOT IN ('call', 'whatsapp') THEN pref := 'call'; END IF;
  IF tm IS NOT NULL AND tm NOT IN ('morning', 'afternoon', 'evening', 'any') THEN tm := NULL; END IF;
  IF nullif(p->>'service_id', '') IS NOT NULL THEN
    SELECT id INTO svc FROM public.supermama_services WHERE id = (p->>'service_id')::uuid AND partner_id = public._sm_partner_id() AND is_active;
  END IF;
  SELECT count(*) INTO recent FROM public.supermama_leads WHERE user_id = auth.uid() AND created_at > now() - interval '1 day';
  IF recent >= 5 THEN RAISE EXCEPTION 'SM_RATE_LIMIT' USING ERRCODE = '22023'; END IF;
  INSERT INTO public.supermama_leads (partner_id, user_id, source, service_id, name, phone, contact_pref, preferred_time, stage_note,
    message, consent_version, consent_at)
  VALUES (public._sm_partner_id(), auth.uid(), 'app', svc, left(btrim(p->>'name'), 80), v_phone, pref, tm,
    CASE WHEN (p->>'share_stage') = 'true' THEN nullif(left(btrim(coalesce(p->>'stage_note', '')), 60), '') END,
    nullif(left(btrim(coalesce(p->>'message', '')), 1000), ''), 'supermama-contact-v1', now())
  RETURNING id INTO rid;
  RETURN jsonb_build_object('id', rid);
END $$;

CREATE OR REPLACE FUNCTION public.supermama_my_activity_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  IF NOT public._sm_flag('enabled') THEN RETURN jsonb_build_object('requests', '[]'::jsonb, 'bookings', '[]'::jsonb); END IF;
  RETURN jsonb_build_object(
    'requests', coalesce((SELECT jsonb_agg(jsonb_build_object('id', l.id, 'service_id', l.service_id, 'stage', l.stage, 'created_at', l.created_at) ORDER BY l.created_at DESC)
      FROM (SELECT * FROM public.supermama_leads WHERE user_id = auth.uid() ORDER BY created_at DESC LIMIT 20) l), '[]'::jsonb),
    'bookings', coalesce((SELECT jsonb_agg(jsonb_build_object('id', b.id, 'status', b.status, 'class_id', c.id, 'title', c.title, 'starts_at', c.starts_at,
        'location', c.location, 'class_status', c.status) ORDER BY c.starts_at)
      FROM public.supermama_bookings b JOIN public.supermama_classes c ON c.id = b.class_id
      WHERE b.user_id = auth.uid() AND b.status IN ('booked', 'waitlist') AND c.starts_at > now() - interval '1 day'), '[]'::jsonb));
END $$;

-- ── App: video courses ─────────────────────────────────────────────────────────────────────
-- Course detail with its lessons (never a storage path), whether the caller owns it and the resume positions.
CREATE OR REPLACE FUNCTION public.supermama_course_v1(p_course uuid, p_language text DEFAULT 'az')
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.supermama_courses; lang text := CASE WHEN p_language IN ('az', 'ru', 'en') THEN p_language ELSE 'en' END; owned boolean;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  PERFORM public._sm_require_flag('courses');
  SELECT * INTO c FROM public.supermama_courses WHERE id = p_course AND partner_id = public._sm_partner_id();
  IF NOT FOUND OR NOT public._sm_course_live(c) THEN RAISE EXCEPTION 'SM_COURSE_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  owned := public._sm_has_access(auth.uid(), c.id);
  RETURN public._sm_course_json(c, lang, auth.uid()) || jsonb_build_object(
    'purchase', public._sm_flag('purchase'), 'promo_codes', public._sm_flag('promo_codes'),
    'expert', (SELECT jsonb_build_object('id', e.id, 'name', e.name, 'role', public._sm_t(e.role, lang), 'photo_url', e.photo_url)
               FROM public.supermama_experts e WHERE e.id = c.expert_id AND e.is_active),
    'lesson_list', coalesce((SELECT jsonb_agg(jsonb_build_object('id', l.id, 'title', public._sm_t(l.title, lang), 'body', public._sm_t(l.body, lang),
        'position', l.position, 'duration_sec', l.duration_sec, 'has_video', l.video_path IS NOT NULL,
        'free_preview', l.is_free_preview AND public._sm_flag('free_preview'),
        'playable', l.video_path IS NOT NULL AND (owned OR (l.is_free_preview AND public._sm_flag('free_preview'))),
        'progress', (SELECT jsonb_build_object('position_sec', g.position_sec, 'completed', g.completed)
                     FROM public.supermama_lesson_progress g WHERE g.user_id = auth.uid() AND g.lesson_id = l.id))
      ORDER BY l.position, l.created_at) FROM public.supermama_lessons l WHERE l.course_id = c.id), '[]'::jsonb));
END $$;

CREATE OR REPLACE FUNCTION public.supermama_my_courses_v1(p_language text DEFAULT 'az')
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE lang text := CASE WHEN p_language IN ('az', 'ru', 'en') THEN p_language ELSE 'en' END;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  IF NOT public._sm_flag('courses') THEN RETURN '[]'::jsonb; END IF;
  RETURN coalesce((SELECT jsonb_agg(public._sm_course_json(c, lang, auth.uid()) || jsonb_build_object(
      'completed', (SELECT count(*) FROM public.supermama_lesson_progress g JOIN public.supermama_lessons l ON l.id = g.lesson_id
                    WHERE g.user_id = auth.uid() AND l.course_id = c.id AND g.completed)) ORDER BY a.granted_at DESC)
    FROM public.supermama_course_access a JOIN public.supermama_courses c ON c.id = a.course_id
    WHERE a.user_id = auth.uid() AND a.revoked_at IS NULL AND c.status <> 'draft'), '[]'::jsonb);
END $$;

-- Price shown before paying (the same calculation the server uses when it creates the order).
CREATE OR REPLACE FUNCTION public.supermama_quote_v1(p_course uuid, p_promo text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.supermama_courses;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  PERFORM public._sm_require_flag('courses');
  PERFORM public._sm_require_flag('purchase');
  SELECT * INTO c FROM public.supermama_courses WHERE id = p_course AND partner_id = public._sm_partner_id();
  IF NOT FOUND OR NOT public._sm_course_live(c) THEN RAISE EXCEPTION 'SM_COURSE_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  RETURN public._sm_price(c.id, p_promo, false) - 'promo_id';
END $$;

CREATE OR REPLACE FUNCTION public.supermama_progress_save_v1(p_lesson uuid, p_position integer, p_completed boolean DEFAULT false)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE l public.supermama_lessons;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  PERFORM public._sm_require_flag('courses');
  SELECT * INTO l FROM public.supermama_lessons WHERE id = p_lesson;
  IF NOT FOUND OR NOT (public._sm_has_access(auth.uid(), l.course_id) OR (l.is_free_preview AND public._sm_flag('free_preview'))) THEN
    RAISE EXCEPTION 'SM_NO_ACCESS' USING ERRCODE = '42501';
  END IF;
  INSERT INTO public.supermama_lesson_progress (user_id, lesson_id, position_sec, completed, updated_at)
  VALUES (auth.uid(), l.id, least(greatest(coalesce(p_position, 0), 0), 36000), coalesce(p_completed, false), now())
  ON CONFLICT (user_id, lesson_id) DO UPDATE SET position_sec = EXCLUDED.position_sec,
    completed = public.supermama_lesson_progress.completed OR EXCLUDED.completed, updated_at = now();
END $$;

-- ── App: ask an expert ─────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.supermama_ask_v1(p_expert uuid, p_question text, p_consent text)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE ex uuid; recent integer; rid uuid;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  PERFORM public._sm_require_flag('ask_expert');
  IF p_consent IS DISTINCT FROM 'supermama-question-v1' THEN RAISE EXCEPTION 'SM_CONSENT_REQUIRED' USING ERRCODE = '22023'; END IF;
  IF length(btrim(coalesce(p_question, ''))) NOT BETWEEN 10 AND 1500 THEN RAISE EXCEPTION 'SM_QUESTION_INVALID' USING ERRCODE = '22023'; END IF;
  IF p_expert IS NOT NULL THEN
    SELECT id INTO ex FROM public.supermama_experts WHERE id = p_expert AND partner_id = public._sm_partner_id() AND is_active AND answers_questions;
    IF ex IS NULL THEN RAISE EXCEPTION 'SM_EXPERT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  END IF;
  SELECT count(*) INTO recent FROM public.supermama_questions WHERE user_id = auth.uid() AND created_at > now() - interval '1 day';
  IF recent >= 3 THEN RAISE EXCEPTION 'SM_RATE_LIMIT' USING ERRCODE = '22023'; END IF;
  INSERT INTO public.supermama_questions (partner_id, user_id, expert_id, question, consent_at)
  VALUES (public._sm_partner_id(), auth.uid(), ex, btrim(p_question), now()) RETURNING id INTO rid;
  RETURN jsonb_build_object('id', rid);
END $$;

CREATE OR REPLACE FUNCTION public.supermama_my_questions_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SM_LOGIN' USING ERRCODE = '42501'; END IF;
  IF NOT public._sm_flag('ask_expert') THEN RETURN '[]'::jsonb; END IF;
  RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('id', q.id, 'question', q.question, 'answer', CASE WHEN q.status = 'answered' THEN q.answer END,
      'status', q.status, 'expert', (SELECT e.name FROM public.supermama_experts e WHERE e.id = q.expert_id),
      'created_at', q.created_at, 'answered_at', q.answered_at) ORDER BY q.created_at DESC)
    FROM public.supermama_questions q WHERE q.user_id = auth.uid()), '[]'::jsonb);
END $$;

-- Community "Supermama" label: which of these authors are Supermama staff (only while the flag is on).
CREATE OR REPLACE FUNCTION public.supermama_staff_labels_v1(p_users uuid[])
RETURNS uuid[] LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT CASE WHEN NOT public._sm_flag('community_label') OR p_users IS NULL OR cardinality(p_users) > 200 THEN '{}'::uuid[]
    ELSE coalesce((SELECT array_agg(DISTINCT s.user_id) FROM public.supermama_staff s
                   WHERE s.partner_id = public._sm_partner_id() AND s.user_id = ANY (p_users)), '{}'::uuid[]) END
$$;

-- ── Service role only (edge functions: supermama-pay, supermama-video, supermama-widget, supermama-crm) ───────────
-- Creates a pending order priced on the server. A zero amount (100 % promo) is granted at once without a payment.
CREATE OR REPLACE FUNCTION public.supermama_svc_order_create_v1(p_user uuid, p_course uuid, p_promo text, p_platform text)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.supermama_courses; q jsonb; recent integer; oid uuid; plat text := CASE WHEN p_platform IN ('ios', 'android', 'web') THEN p_platform ELSE 'web' END;
BEGIN
  IF p_user IS NULL OR NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = p_user) THEN RAISE EXCEPTION 'SM_USER' USING ERRCODE = '22023'; END IF;
  PERFORM public._sm_require_flag('courses');
  PERFORM public._sm_require_flag('purchase');
  SELECT * INTO c FROM public.supermama_courses WHERE id = p_course AND partner_id = public._sm_partner_id();
  IF NOT FOUND OR NOT public._sm_course_live(c) THEN RAISE EXCEPTION 'SM_COURSE_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF public._sm_has_access(p_user, c.id) THEN RAISE EXCEPTION 'SM_ALREADY_OWNED' USING ERRCODE = '23505'; END IF;
  SELECT count(*) INTO recent FROM public.supermama_orders WHERE user_id = p_user AND created_at > now() - interval '1 hour';
  IF recent >= 10 THEN RAISE EXCEPTION 'SM_RATE_LIMIT' USING ERRCODE = '22023'; END IF;
  q := public._sm_price(c.id, p_promo, true);
  IF q->>'promo_error' IS NOT NULL THEN RAISE EXCEPTION 'SM_%', q->>'promo_error' USING ERRCODE = '22023'; END IF;
  INSERT INTO public.supermama_orders (partner_id, user_id, course_id, provider, status, list_price, discount, amount, promo_id, promo_code, platform)
  VALUES (c.partner_id, p_user, c.id, CASE WHEN (q->>'amount')::numeric = 0 THEN 'promo' ELSE 'epoint' END, 'pending',
    (q->>'list')::numeric, (q->>'discount')::numeric, (q->>'amount')::numeric, nullif(q->>'promo_id', '')::uuid, q->>'promo_code', plat)
  RETURNING id INTO oid;
  IF (q->>'amount')::numeric = 0 THEN
    PERFORM public.supermama_svc_order_paid_v1(oid, 0, 'promo:' || oid::text);
    RETURN jsonb_build_object('order_id', oid, 'amount', 0, 'list', q->'list', 'discount', q->'discount', 'free', true);
  END IF;
  RETURN jsonb_build_object('order_id', oid, 'amount', q->'amount', 'list', q->'list', 'discount', q->'discount', 'free', false);
END $$;

-- Marks an order paid after the payment was verified by the caller (Epoint signature + get-status). The amount must
-- equal the server-priced order and the order must still belong to an existing Anacan account; access goes to that
-- account only. Idempotent: a second call answers 'duplicate'.
CREATE OR REPLACE FUNCTION public.supermama_svc_order_paid_v1(p_order uuid, p_amount numeric, p_transaction text)
RETURNS text LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE o public.supermama_orders;
BEGIN
  SELECT * INTO o FROM public.supermama_orders WHERE id = p_order FOR UPDATE;
  IF NOT FOUND THEN RETURN 'not_found'; END IF;
  IF o.status = 'paid' THEN RETURN 'duplicate'; END IF;
  IF o.status NOT IN ('pending', 'failed') THEN RETURN 'not_payable'; END IF;
  IF p_amount IS NULL OR abs(p_amount - o.amount) > 0.001 THEN RETURN 'amount_mismatch'; END IF;
  IF o.user_id IS NULL OR NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = o.user_id) THEN RETURN 'no_owner'; END IF;
  UPDATE public.supermama_orders SET status = 'paid', paid_at = now(), updated_at = now(), provider_status = 'success',
    provider_transaction = left(p_transaction, 128) WHERE id = o.id;
  INSERT INTO public.supermama_course_access (user_id, course_id, order_id, source)
  VALUES (o.user_id, o.course_id, o.id, o.provider)
  ON CONFLICT (user_id, course_id) DO UPDATE SET revoked_at = NULL, order_id = EXCLUDED.order_id, source = EXCLUDED.source, granted_at = now();
  IF o.promo_id IS NOT NULL THEN UPDATE public.supermama_promo_codes SET used_count = used_count + 1, updated_at = now() WHERE id = o.promo_id; END IF;
  RETURN 'paid';
END $$;

CREATE OR REPLACE FUNCTION public.supermama_svc_order_failed_v1(p_order uuid, p_status text)
RETURNS void LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  UPDATE public.supermama_orders SET status = 'failed', provider_status = left(coalesce(p_status, 'failed'), 40), updated_at = now()
   WHERE id = p_order AND status = 'pending'
$$;

CREATE OR REPLACE FUNCTION public.supermama_svc_order_get_v1(p_order uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT to_jsonb(o) FROM public.supermama_orders o WHERE o.id = p_order
$$;

-- App Store / Google Play purchase, after the edge function confirmed it with RevenueCat's REST API (server to server).
-- One store transaction grants one course to one account; the same transaction can never be claimed by another account.
CREATE OR REPLACE FUNCTION public.supermama_svc_store_grant_v1(p_user uuid, p_course uuid, p_provider text, p_product text,
  p_transaction text, p_amount numeric, p_currency text)
RETURNS text LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.supermama_courses; ref text; existing public.supermama_orders; oid uuid;
BEGIN
  IF p_user IS NULL OR NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = p_user) THEN RETURN 'no_owner'; END IF;
  IF p_provider NOT IN ('app_store', 'play_store') OR coalesce(p_transaction, '') !~ '^[A-Za-z0-9._:-]{3,160}$' THEN RETURN 'invalid'; END IF;
  IF NOT public._sm_flag('courses') OR NOT public._sm_flag('purchase') THEN RETURN 'feature_off'; END IF;
  SELECT * INTO c FROM public.supermama_courses WHERE id = p_course AND partner_id = public._sm_partner_id();
  IF NOT FOUND OR NOT public._sm_course_live(c) THEN RETURN 'course_not_found'; END IF;
  ref := p_provider || ':' || p_transaction;
  SELECT * INTO existing FROM public.supermama_orders WHERE provider_ref = ref FOR UPDATE;
  IF FOUND THEN
    IF existing.user_id IS DISTINCT FROM p_user THEN RETURN 'transaction_other_user'; END IF;
    INSERT INTO public.supermama_course_access (user_id, course_id, order_id, source) VALUES (p_user, existing.course_id, existing.id, p_provider)
    ON CONFLICT (user_id, course_id) DO NOTHING;
    RETURN 'duplicate';
  END IF;
  INSERT INTO public.supermama_orders (partner_id, user_id, course_id, provider, status, list_price, discount, amount, currency,
    provider_ref, provider_transaction, provider_status, product_id, platform, paid_at)
  VALUES (c.partner_id, p_user, c.id, p_provider, 'paid', c.price_azn, 0, greatest(coalesce(p_amount, 0), 0),
    CASE WHEN coalesce(p_currency, '') ~ '^[A-Z]{3}$' THEN p_currency ELSE 'AZN' END, ref, left(p_transaction, 128), 'success',
    left(p_product, 160), CASE p_provider WHEN 'app_store' THEN 'ios' ELSE 'android' END, now())
  RETURNING id INTO oid;
  INSERT INTO public.supermama_course_access (user_id, course_id, order_id, source) VALUES (p_user, c.id, oid, p_provider)
  ON CONFLICT (user_id, course_id) DO UPDATE SET revoked_at = NULL, order_id = EXCLUDED.order_id, source = EXCLUDED.source, granted_at = now();
  RETURN 'granted';
END $$;

-- Which video file this person may stream: a free preview lesson (flag free_preview) or any lesson of a course they own.
-- Staff and Anacan admins may preview every lesson of the partner (CRM), whatever the flags.
CREATE OR REPLACE FUNCTION public.supermama_svc_lesson_media_v1(p_user uuid, p_lesson uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE l public.supermama_lessons; c public.supermama_courses; staff text := public._sm_staff_role(p_user);
BEGIN
  IF p_user IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'login'); END IF;
  SELECT * INTO l FROM public.supermama_lessons WHERE id = p_lesson;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'reason', 'not_found'); END IF;
  SELECT * INTO c FROM public.supermama_courses WHERE id = l.course_id;
  IF c.partner_id IS DISTINCT FROM public._sm_partner_id() THEN RETURN jsonb_build_object('ok', false, 'reason', 'not_found'); END IF;
  IF l.video_path IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'no_video'); END IF;
  IF staff IS NOT NULL THEN RETURN jsonb_build_object('ok', true, 'path', l.video_path, 'mime', l.video_mime, 'via', 'staff'); END IF;
  IF NOT public._sm_flag('courses') THEN RETURN jsonb_build_object('ok', false, 'reason', 'feature_off'); END IF;
  IF NOT public._sm_course_live(c) THEN RETURN jsonb_build_object('ok', false, 'reason', 'not_found'); END IF;
  IF public._sm_has_access(p_user, c.id) THEN RETURN jsonb_build_object('ok', true, 'path', l.video_path, 'mime', l.video_mime, 'via', 'owner'); END IF;
  IF l.is_free_preview AND public._sm_flag('free_preview') THEN
    RETURN jsonb_build_object('ok', true, 'path', l.video_path, 'mime', l.video_mime, 'via', 'preview');
  END IF;
  RETURN jsonb_build_object('ok', false, 'reason', 'not_owned');
END $$;

CREATE OR REPLACE FUNCTION public.supermama_svc_staff_role_v1(p_user uuid)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT public._sm_staff_role(p_user)
$$;

-- Lesson upload target for the CRM: path <course>/<lesson>/<random>.<ext> (the bucket is private).
CREATE OR REPLACE FUNCTION public.supermama_svc_lesson_upload_path_v1(p_user uuid, p_lesson uuid, p_ext text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE l public.supermama_lessons; c public.supermama_courses; role text := public._sm_staff_role(p_user);
BEGIN
  IF role IS NULL OR role = 'trainer' THEN RETURN jsonb_build_object('ok', false, 'reason', 'forbidden'); END IF;
  IF p_ext NOT IN ('mp4', 'm4v', 'webm', 'mov') THEN RETURN jsonb_build_object('ok', false, 'reason', 'type'); END IF;
  SELECT * INTO l FROM public.supermama_lessons WHERE id = p_lesson;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'reason', 'not_found'); END IF;
  SELECT * INTO c FROM public.supermama_courses WHERE id = l.course_id AND partner_id = public._sm_partner_id();
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'reason', 'not_found'); END IF;
  RETURN jsonb_build_object('ok', true, 'path', c.id::text || '/' || l.id::text || '/' || gen_random_uuid()::text || '.' || p_ext);
END $$;

-- Website widget (public, through the supermama-widget function which hashes the IP and checks the honeypot).
CREATE OR REPLACE FUNCTION public.supermama_svc_widget_config_v1()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT jsonb_build_object('enabled', public._sm_flag('website_widget'), 'origins', to_jsonb(p.website_origins),
    'services', CASE WHEN public._sm_flag('website_widget') THEN coalesce((SELECT jsonb_agg(jsonb_build_object('id', s.id, 'slug', s.slug, 'title', s.title,
      'image_key', s.image_key, 'image_url', s.image_url, 'price', s.price_azn, 'duration_min', s.duration_min) ORDER BY s.sort_order, s.slug)
      FROM public.supermama_services s WHERE s.partner_id = p.id AND s.is_active), '[]'::jsonb) ELSE '[]'::jsonb END)
  FROM public.supermama_partners p WHERE p.id = public._sm_partner_id()
$$;

CREATE OR REPLACE FUNCTION public.supermama_svc_widget_lead_v1(p jsonb, p_ip_hash text)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE v_phone text := public._sm_phone(p->>'phone'); svc uuid; recent integer; total integer; rid uuid; v_email text := lower(btrim(coalesce(p->>'email', '')));
  pref text := coalesce(p->>'contact_pref', 'call'); tm text := nullif(p->>'preferred_time', '');
BEGIN
  IF NOT public._sm_flag('website_widget') THEN RAISE EXCEPTION 'SM_FEATURE_OFF: website_widget' USING ERRCODE = '42501'; END IF;
  IF p_ip_hash IS NULL OR p_ip_hash !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'SM_IP' USING ERRCODE = '22023'; END IF;
  IF (p->>'consent') IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SM_CONSENT_REQUIRED' USING ERRCODE = '22023'; END IF;
  IF length(btrim(coalesce(p->>'name', ''))) NOT BETWEEN 2 AND 80 THEN RAISE EXCEPTION 'SM_NAME_INVALID' USING ERRCODE = '22023'; END IF;
  IF v_phone IS NULL OR v_phone = 'INVALID' THEN RAISE EXCEPTION 'SM_PHONE_INVALID' USING ERRCODE = '22023'; END IF;
  IF v_email <> '' AND v_email !~ '^[^@\s]{1,64}@[a-z0-9.-]{1,180}\.[a-z]{2,24}$' THEN RAISE EXCEPTION 'SM_EMAIL_INVALID' USING ERRCODE = '22023'; END IF;
  IF pref NOT IN ('call', 'whatsapp') THEN pref := 'call'; END IF;
  IF tm IS NOT NULL AND tm NOT IN ('morning', 'afternoon', 'evening', 'any') THEN tm := NULL; END IF;
  SELECT count(*) INTO recent FROM public.supermama_leads WHERE ip_hash = p_ip_hash AND created_at > now() - interval '1 hour';
  IF recent >= 5 THEN RAISE EXCEPTION 'SM_RATE_LIMIT' USING ERRCODE = '22023'; END IF;
  SELECT count(*) INTO total FROM public.supermama_leads WHERE source = 'widget' AND created_at > now() - interval '1 day';
  IF total >= 500 THEN RAISE EXCEPTION 'SM_RATE_LIMIT' USING ERRCODE = '22023'; END IF;
  IF nullif(p->>'service_id', '') IS NOT NULL AND (p->>'service_id') ~ '^[0-9a-f-]{36}$' THEN
    SELECT id INTO svc FROM public.supermama_services WHERE id = (p->>'service_id')::uuid AND partner_id = public._sm_partner_id() AND is_active;
  END IF;
  INSERT INTO public.supermama_leads (partner_id, source, service_id, name, phone, email, contact_pref, preferred_time, message,
    consent_version, consent_at, ip_hash)
  VALUES (public._sm_partner_id(), 'widget', svc, left(btrim(p->>'name'), 80), v_phone, nullif(v_email, ''), pref, tm,
    nullif(left(btrim(coalesce(p->>'message', '')), 1000), ''), 'supermama-widget-v1', now(), p_ip_hash)
  RETURNING id INTO rid;
  RETURN jsonb_build_object('id', rid);
END $$;

-- ── CRM (super.anacan.az): partner staff and Anacan admins only, checked in every call ─────────────
CREATE OR REPLACE FUNCTION public.supermama_crm_me_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE r text := public._sm_require_staff(false); p public.supermama_partners;
BEGIN
  SELECT * INTO p FROM public.supermama_partners WHERE id = public._sm_partner_id();
  RETURN jsonb_build_object('role', r, 'user_id', auth.uid(),
    'name', coalesce((SELECT s.display_name FROM public.supermama_staff s WHERE s.user_id = auth.uid() AND s.partner_id = p.id),
                     (SELECT pr.name FROM public.profiles pr WHERE pr.user_id = auth.uid() LIMIT 1), ''),
    'partner', jsonb_build_object('id', p.id, 'name', p.name, 'phone', p.phone, 'whatsapp', p.whatsapp, 'address', p.address,
      'instagram', p.instagram, 'working_hours', p.working_hours, 'sla_minutes', p.sla_minutes, 'website_origins', to_jsonb(p.website_origins)),
    'flags', public.supermama_flags_v1());
END $$;

CREATE OR REPLACE FUNCTION public._sm_lead_json(l public.supermama_leads)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  SELECT to_jsonb(l) - 'ip_hash' - 'partner_id' || jsonb_build_object(
    'service', (SELECT s.title->>'az' FROM public.supermama_services s WHERE s.id = l.service_id),
    'owner', (SELECT coalesce(st.display_name, '') FROM public.supermama_staff st WHERE st.id = l.owner_staff_id))
$$;

-- "Bu gün": requests waiting for an answer, people waiting to pay, this month's revenue, follow-ups and today's classes.
CREATE OR REPLACE FUNCTION public.supermama_crm_today_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE r text := public._sm_require_staff(false); pid uuid := public._sm_partner_id(); sla integer; manager boolean := r <> 'trainer';
  day_start timestamptz := date_trunc('day', now() AT TIME ZONE 'Asia/Baku') AT TIME ZONE 'Asia/Baku';
  month_start timestamptz := date_trunc('month', now() AT TIME ZONE 'Asia/Baku') AT TIME ZONE 'Asia/Baku';
BEGIN
  SELECT sla_minutes INTO sla FROM public.supermama_partners WHERE id = pid;
  RETURN jsonb_build_object('role', r, 'sla_minutes', sla,
    'waiting', CASE WHEN manager THEN coalesce((SELECT jsonb_agg(public._sm_lead_json(l) ORDER BY l.created_at)
      FROM public.supermama_leads l WHERE l.partner_id = pid AND l.stage = 'new'), '[]'::jsonb) ELSE '[]'::jsonb END,
    'awaiting_payment', CASE WHEN manager THEN coalesce((SELECT jsonb_agg(public._sm_lead_json(l) ORDER BY l.updated_at)
      FROM public.supermama_leads l WHERE l.partner_id = pid AND l.stage = 'scheduled'), '[]'::jsonb) ELSE '[]'::jsonb END,
    'follow_ups', CASE WHEN manager THEN coalesce((SELECT jsonb_agg(public._sm_lead_json(l) ORDER BY l.next_step_at)
      FROM public.supermama_leads l WHERE l.partner_id = pid AND l.stage NOT IN ('paid', 'lost') AND l.next_step_at IS NOT NULL
        AND l.next_step_at < day_start + interval '1 day'), '[]'::jsonb) ELSE '[]'::jsonb END,
    -- Checkouts opened in the last 7 days and not paid (no contact data: buyers did not agree to be contacted).
    'open_checkouts', CASE WHEN manager THEN (SELECT count(DISTINCT o.user_id) FROM public.supermama_orders o
      WHERE o.partner_id = pid AND o.status IN ('pending', 'failed') AND o.created_at > now() - interval '7 days'
        AND NOT EXISTS (SELECT 1 FROM public.supermama_course_access a WHERE a.user_id = o.user_id AND a.course_id = o.course_id)) ELSE 0 END,
    'revenue_month', CASE WHEN manager THEN (SELECT jsonb_build_object('gross', coalesce(sum(o.amount), 0), 'orders', count(*),
        'by_provider', coalesce((SELECT jsonb_object_agg(x.provider, x.total) FROM (SELECT o2.provider, sum(o2.amount) AS total FROM public.supermama_orders o2
          WHERE o2.partner_id = pid AND o2.status = 'paid' AND o2.paid_at >= month_start GROUP BY o2.provider) x), '{}'::jsonb))
      FROM public.supermama_orders o WHERE o.partner_id = pid AND o.status = 'paid' AND o.paid_at >= month_start) ELSE NULL END,
    'classes_today', coalesce((SELECT jsonb_agg(jsonb_build_object('id', c.id, 'title', c.title, 'starts_at', c.starts_at, 'capacity', c.capacity,
        'location', c.location, 'expert', (SELECT e.name FROM public.supermama_experts e WHERE e.id = c.expert_id),
        'booked', (SELECT count(*) FROM public.supermama_bookings b WHERE b.class_id = c.id AND b.status IN ('booked', 'attended')),
        'waitlist', (SELECT count(*) FROM public.supermama_bookings b WHERE b.class_id = c.id AND b.status = 'waitlist')) ORDER BY c.starts_at)
      FROM public.supermama_classes c WHERE c.partner_id = pid AND c.status = 'scheduled'
        AND c.starts_at >= day_start AND c.starts_at < day_start + interval '1 day'), '[]'::jsonb),
    'open_questions', (SELECT count(*) FROM public.supermama_questions q WHERE q.partner_id = pid AND q.status = 'open'));
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_leads_v1(p_limit integer DEFAULT 500)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._sm_require_staff(true);
  RETURN coalesce((SELECT jsonb_agg(public._sm_lead_json(l) ORDER BY l.created_at DESC)
    FROM (SELECT * FROM public.supermama_leads WHERE partner_id = public._sm_partner_id() ORDER BY created_at DESC
          LIMIT least(greatest(coalesce(p_limit, 500), 1), 2000)) l), '[]'::jsonb);
END $$;

-- Create (manual: call / Instagram / WhatsApp / walk-in) or update a lead. App and widget leads keep their source,
-- contact and consent; staff change stage, owner, notes, next step and lost reason.
CREATE OR REPLACE FUNCTION public.supermama_crm_lead_save_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE rid uuid := nullif(p->>'id', '')::uuid; l public.supermama_leads; v_phone text := public._sm_phone(p->>'phone'); pid uuid := public._sm_partner_id();
  svc uuid; own uuid; st text := coalesce(nullif(p->>'stage', ''), 'new');
BEGIN
  PERFORM public._sm_require_staff(true);
  IF st NOT IN ('new', 'contacted', 'scheduled', 'paid', 'lost') THEN RAISE EXCEPTION 'SM_STAGE_INVALID' USING ERRCODE = '22023'; END IF;
  IF nullif(p->>'service_id', '') IS NOT NULL THEN SELECT id INTO svc FROM public.supermama_services WHERE id = (p->>'service_id')::uuid AND partner_id = pid; END IF;
  IF nullif(p->>'owner_staff_id', '') IS NOT NULL THEN SELECT id INTO own FROM public.supermama_staff WHERE id = (p->>'owner_staff_id')::uuid AND partner_id = pid; END IF;
  IF rid IS NULL THEN
    IF coalesce(p->>'source', '') NOT IN ('instagram', 'whatsapp', 'call', 'walk_in', 'other') THEN RAISE EXCEPTION 'SM_SOURCE_INVALID' USING ERRCODE = '22023'; END IF;
    IF v_phone = 'INVALID' THEN RAISE EXCEPTION 'SM_PHONE_INVALID' USING ERRCODE = '22023'; END IF;
    INSERT INTO public.supermama_leads (partner_id, source, service_id, name, phone, contact_pref, preferred_time, message, stage, owner_staff_id, next_step_at, notes)
    VALUES (pid, p->>'source', svc, left(btrim(p->>'name'), 80), v_phone, CASE WHEN p->>'contact_pref' = 'whatsapp' THEN 'whatsapp' ELSE 'call' END,
      CASE WHEN p->>'preferred_time' IN ('morning', 'afternoon', 'evening', 'any') THEN p->>'preferred_time' END,
      nullif(left(btrim(coalesce(p->>'message', '')), 1000), ''), st, own, nullif(p->>'next_step_at', '')::timestamptz,
      nullif(left(coalesce(p->>'notes', ''), 4000), ''))
    RETURNING * INTO l;
  ELSE
    SELECT * INTO l FROM public.supermama_leads WHERE id = rid AND partner_id = pid FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'SM_LEAD_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
    UPDATE public.supermama_leads SET stage = st,
      service_id = CASE WHEN p ? 'service_id' THEN svc ELSE service_id END,
      owner_staff_id = CASE WHEN p ? 'owner_staff_id' THEN own ELSE owner_staff_id END,
      next_step_at = CASE WHEN p ? 'next_step_at' THEN nullif(p->>'next_step_at', '')::timestamptz ELSE next_step_at END,
      notes = CASE WHEN p ? 'notes' THEN nullif(left(coalesce(p->>'notes', ''), 4000), '') ELSE notes END,
      lost_reason = CASE WHEN st = 'lost' THEN nullif(left(coalesce(p->>'lost_reason', lost_reason, ''), 200), '') ELSE NULL END,
      -- Contact fields are editable only on leads staff created themselves.
      name = CASE WHEN source NOT IN ('app', 'widget') AND length(btrim(coalesce(p->>'name', ''))) > 0 THEN left(btrim(p->>'name'), 80) ELSE name END,
      phone = CASE WHEN source NOT IN ('app', 'widget') AND p ? 'phone' AND v_phone IS DISTINCT FROM 'INVALID' THEN v_phone ELSE phone END,
      updated_at = now()
    WHERE id = rid RETURNING * INTO l;
  END IF;
  RETURN public._sm_lead_json(l);
END $$;

-- One-click next step on a kanban card: new → contacted → scheduled → paid.
CREATE OR REPLACE FUNCTION public.supermama_crm_lead_next_v1(p_lead uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE l public.supermama_leads;
BEGIN
  PERFORM public._sm_require_staff(true);
  UPDATE public.supermama_leads SET stage = CASE stage WHEN 'new' THEN 'contacted' WHEN 'contacted' THEN 'scheduled' WHEN 'scheduled' THEN 'paid' ELSE stage END,
    owner_staff_id = coalesce(owner_staff_id, (SELECT s.id FROM public.supermama_staff s WHERE s.user_id = auth.uid() AND s.partner_id = public._sm_partner_id())),
    updated_at = now()
  WHERE id = p_lead AND partner_id = public._sm_partner_id() RETURNING * INTO l;
  IF l.id IS NULL THEN RAISE EXCEPTION 'SM_LEAD_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  RETURN public._sm_lead_json(l);
END $$;

-- Clients: people with consented contact data (requests and bookings), grouped by account or phone.
CREATE OR REPLACE FUNCTION public.supermama_crm_clients_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE pid uuid := public._sm_partner_id();
BEGIN
  PERFORM public._sm_require_staff(true);
  RETURN coalesce((SELECT jsonb_agg(x ORDER BY x->>'last_at' DESC) FROM (
    SELECT jsonb_build_object('key', k, 'name', (array_agg(name ORDER BY at DESC))[1], 'phone', (array_agg(phone ORDER BY at DESC) FILTER (WHERE phone IS NOT NULL))[1],
      'sources', to_jsonb(array_agg(DISTINCT src)), 'requests', count(*) FILTER (WHERE kind = 'lead'), 'bookings', count(*) FILTER (WHERE kind = 'booking'),
      'attended', count(*) FILTER (WHERE kind = 'booking' AND st = 'attended'), 'paid', bool_or(st = 'paid'), 'first_at', min(at), 'last_at', max(at)) AS x
    FROM (
      SELECT coalesce(l.user_id::text, regexp_replace(coalesce(l.phone, l.id::text), '\D', '', 'g')) AS k, l.name, l.phone, l.source AS src, 'lead' AS kind, l.stage AS st, l.created_at AS at
        FROM public.supermama_leads l WHERE l.partner_id = pid
      UNION ALL
      SELECT coalesce(b.user_id::text, regexp_replace(coalesce(b.phone, b.id::text), '\D', '', 'g')), b.name, b.phone, b.source, 'booking', b.status, b.created_at
        FROM public.supermama_bookings b JOIN public.supermama_classes c ON c.id = b.class_id WHERE c.partner_id = pid
    ) t GROUP BY k) s), '[]'::jsonb);
END $$;

-- ── CRM: calendar ──────────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.supermama_crm_classes_v1(p_from timestamptz, p_to timestamptz)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._sm_require_staff(false);
  IF p_to <= p_from OR p_to - p_from > interval '93 days' THEN RAISE EXCEPTION 'SM_RANGE_INVALID' USING ERRCODE = '22023'; END IF;
  RETURN coalesce((SELECT jsonb_agg(to_jsonb(c) - 'partner_id' || jsonb_build_object(
      'expert', (SELECT e.name FROM public.supermama_experts e WHERE e.id = c.expert_id),
      'bookings', coalesce((SELECT jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'phone', b.phone, 'status', b.status, 'source', b.source,
          'created_at', b.created_at) ORDER BY b.created_at) FROM public.supermama_bookings b WHERE b.class_id = c.id AND b.status <> 'cancelled'), '[]'::jsonb))
    ORDER BY c.starts_at)
    FROM public.supermama_classes c WHERE c.partner_id = public._sm_partner_id() AND c.starts_at >= p_from AND c.starts_at < p_to), '[]'::jsonb);
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_class_save_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE rid uuid := nullif(p->>'id', '')::uuid; pid uuid := public._sm_partner_id(); svc uuid; ex uuid; out public.supermama_classes;
BEGIN
  PERFORM public._sm_require_staff(true);
  IF nullif(p->>'service_id', '') IS NOT NULL THEN SELECT id INTO svc FROM public.supermama_services WHERE id = (p->>'service_id')::uuid AND partner_id = pid; END IF;
  IF nullif(p->>'expert_id', '') IS NOT NULL THEN SELECT id INTO ex FROM public.supermama_experts WHERE id = (p->>'expert_id')::uuid AND partner_id = pid; END IF;
  IF rid IS NULL THEN
    INSERT INTO public.supermama_classes (partner_id, service_id, expert_id, title, starts_at, duration_min, capacity, location, price_azn, notes, created_by)
    VALUES (pid, svc, ex, btrim(p->>'title'), (p->>'starts_at')::timestamptz, coalesce((p->>'duration_min')::integer, 60), coalesce((p->>'capacity')::integer, 10),
      coalesce(nullif(p->>'location', ''), 'studio'), nullif(p->>'price', '')::numeric, nullif(left(coalesce(p->>'notes', ''), 1000), ''), auth.uid())
    RETURNING * INTO out;
  ELSE
    UPDATE public.supermama_classes SET service_id = svc, expert_id = ex, title = btrim(p->>'title'), starts_at = (p->>'starts_at')::timestamptz,
      duration_min = coalesce((p->>'duration_min')::integer, duration_min), capacity = coalesce((p->>'capacity')::integer, capacity),
      location = coalesce(nullif(p->>'location', ''), location), price_azn = nullif(p->>'price', '')::numeric,
      notes = nullif(left(coalesce(p->>'notes', ''), 1000), ''), status = CASE WHEN p->>'status' IN ('scheduled', 'cancelled') THEN p->>'status' ELSE status END,
      updated_at = now()
    WHERE id = rid AND partner_id = pid RETURNING * INTO out;
    IF out.id IS NULL THEN RAISE EXCEPTION 'SM_CLASS_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
    PERFORM public._sm_promote_waitlist(out.id);
  END IF;
  RETURN to_jsonb(out) - 'partner_id';
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_class_delete_v1(p_id uuid)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._sm_require_staff(true);
  -- A class with bookings is cancelled (people keep the record); an empty one is removed.
  IF EXISTS (SELECT 1 FROM public.supermama_bookings WHERE class_id = p_id) THEN
    UPDATE public.supermama_classes SET status = 'cancelled', updated_at = now() WHERE id = p_id AND partner_id = public._sm_partner_id();
  ELSE
    DELETE FROM public.supermama_classes WHERE id = p_id AND partner_id = public._sm_partner_id();
  END IF;
END $$;

-- Add an attendee (phone call / walk-in) or change a booking: attended, no_show, cancelled, booked.
CREATE OR REPLACE FUNCTION public.supermama_crm_booking_save_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE rid uuid := nullif(p->>'id', '')::uuid; c public.supermama_classes; b public.supermama_bookings; st text := coalesce(nullif(p->>'status', ''), 'booked');
  v_phone text := public._sm_phone(p->>'phone'); taken integer; r text := public._sm_require_staff(false);
BEGIN
  IF st NOT IN ('booked', 'waitlist', 'cancelled', 'attended', 'no_show') THEN RAISE EXCEPTION 'SM_STATUS_INVALID' USING ERRCODE = '22023'; END IF;
  IF rid IS NULL THEN
    IF r = 'trainer' THEN RAISE EXCEPTION 'SM_MANAGER_ONLY' USING ERRCODE = '42501'; END IF;
    SELECT * INTO c FROM public.supermama_classes WHERE id = (p->>'class_id')::uuid AND partner_id = public._sm_partner_id() FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'SM_CLASS_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
    IF v_phone = 'INVALID' THEN RAISE EXCEPTION 'SM_PHONE_INVALID' USING ERRCODE = '22023'; END IF;
    SELECT count(*) INTO taken FROM public.supermama_bookings WHERE class_id = c.id AND status IN ('booked', 'attended');
    INSERT INTO public.supermama_bookings (class_id, name, phone, status, source)
    VALUES (c.id, left(btrim(p->>'name'), 80), v_phone, CASE WHEN st = 'booked' AND taken >= c.capacity THEN 'waitlist' ELSE st END, 'crm')
    RETURNING * INTO b;
  ELSE
    SELECT b2.* INTO b FROM public.supermama_bookings b2 JOIN public.supermama_classes c2 ON c2.id = b2.class_id
     WHERE b2.id = rid AND c2.partner_id = public._sm_partner_id() FOR UPDATE OF b2;
    IF NOT FOUND THEN RAISE EXCEPTION 'SM_BOOKING_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
    UPDATE public.supermama_bookings SET status = st, updated_at = now() WHERE id = rid RETURNING * INTO b;
    IF st IN ('cancelled', 'no_show') THEN PERFORM public._sm_promote_waitlist(b.class_id); END IF;
  END IF;
  RETURN to_jsonb(b) - 'user_id';
END $$;

-- ── CRM: sales ─────────────────────────────────────────────────────────────────────────────
-- Buyers are shown as a short anonymous reference: buying a course is not consent to be contacted.
CREATE OR REPLACE FUNCTION public.supermama_crm_orders_v1(p_from timestamptz, p_to timestamptz)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE pid uuid := public._sm_partner_id();
BEGIN
  PERFORM public._sm_require_staff(true);
  RETURN jsonb_build_object(
    'orders', coalesce((SELECT jsonb_agg(jsonb_build_object('id', o.id, 'buyer', upper(left(md5(coalesce(o.user_id::text, o.id::text)), 6)),
        'course', (SELECT c.title->>'az' FROM public.supermama_courses c WHERE c.id = o.course_id), 'provider', o.provider, 'platform', o.platform,
        'status', o.status, 'list_price', o.list_price, 'discount', o.discount, 'amount', o.amount, 'currency', o.currency, 'promo_code', o.promo_code,
        'created_at', o.created_at, 'paid_at', o.paid_at) ORDER BY o.created_at DESC)
      FROM public.supermama_orders o WHERE o.partner_id = pid AND o.created_at >= p_from AND o.created_at < p_to), '[]'::jsonb),
    'totals', (SELECT jsonb_build_object('paid', count(*) FILTER (WHERE status = 'paid'), 'gross', coalesce(sum(amount) FILTER (WHERE status = 'paid'), 0),
        'pending', count(*) FILTER (WHERE status = 'pending'), 'failed', count(*) FILTER (WHERE status = 'failed'))
      FROM public.supermama_orders WHERE partner_id = pid AND created_at >= p_from AND created_at < p_to),
    'daily', coalesce((SELECT jsonb_agg(jsonb_build_object('day', d, 'gross', g) ORDER BY d) FROM (
        SELECT (paid_at AT TIME ZONE 'Asia/Baku')::date AS d, sum(amount) AS g FROM public.supermama_orders
        WHERE partner_id = pid AND status = 'paid' AND paid_at >= p_from AND paid_at < p_to GROUP BY 1) t), '[]'::jsonb));
END $$;

-- ── CRM: video courses ─────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.supermama_crm_courses_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._sm_require_staff(true);
  RETURN coalesce((SELECT jsonb_agg(to_jsonb(c) - 'partner_id' || jsonb_build_object(
      'reviewed', c.medical_reviewer IS NOT NULL AND c.medical_reviewed_at IS NOT NULL,
      'buyers', (SELECT count(*) FROM public.supermama_course_access a WHERE a.course_id = c.id AND a.revoked_at IS NULL),
      'lesson_list', coalesce((SELECT jsonb_agg(jsonb_build_object('id', l.id, 'title', l.title, 'body', l.body, 'position', l.position,
          'duration_sec', l.duration_sec, 'is_free_preview', l.is_free_preview, 'has_video', l.video_path IS NOT NULL, 'video_size', l.video_size,
          'video_mime', l.video_mime) ORDER BY l.position, l.created_at)
        FROM public.supermama_lessons l WHERE l.course_id = c.id), '[]'::jsonb)) ORDER BY c.sort_order, c.created_at)
    FROM public.supermama_courses c WHERE c.partner_id = public._sm_partner_id()), '[]'::jsonb);
END $$;

-- Text, cover, expert and price of a course. Publishing state and the medical review are separate calls.
CREATE OR REPLACE FUNCTION public.supermama_crm_course_save_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE rid uuid := nullif(p->>'id', '')::uuid; pid uuid := public._sm_partner_id(); ex uuid; out public.supermama_courses; r text := public._sm_require_staff(true);
BEGIN
  IF nullif(p->>'expert_id', '') IS NOT NULL THEN SELECT id INTO ex FROM public.supermama_experts WHERE id = (p->>'expert_id')::uuid AND partner_id = pid; END IF;
  IF rid IS NULL THEN
    INSERT INTO public.supermama_courses (partner_id, title, body, cover_url, expert_id)
    VALUES (pid, public._sm_i18n(p->'title', 120), public._sm_i18n(p->'body', 4000), nullif(p->>'cover_url', ''), ex)
    RETURNING * INTO out;
  ELSE
    UPDATE public.supermama_courses SET title = public._sm_i18n(p->'title', 120), body = public._sm_i18n(p->'body', 4000),
      cover_url = nullif(p->>'cover_url', ''), expert_id = ex,
      -- Price changes stay with the owner (and Anacan admins): store prices must be changed with it.
      price_azn = CASE WHEN r IN ('owner', 'admin') AND nullif(p->>'price', '') IS NOT NULL THEN (p->>'price')::numeric ELSE price_azn END,
      compare_at_azn = CASE WHEN r IN ('owner', 'admin') AND p ? 'compare_at' THEN nullif(p->>'compare_at', '')::numeric ELSE compare_at_azn END,
      updated_at = now()
    WHERE id = rid AND partner_id = pid RETURNING * INTO out;
    IF out.id IS NULL THEN RAISE EXCEPTION 'SM_COURSE_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  END IF;
  RETURN to_jsonb(out) - 'partner_id';
END $$;

-- Publish needs: a recorded medical review (Anacan admin), at least one lesson and every lesson with a video file.
CREATE OR REPLACE FUNCTION public.supermama_crm_course_publish_v1(p_course uuid, p_publish boolean)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE c public.supermama_courses;
BEGIN
  PERFORM public._sm_require_staff(true);
  SELECT * INTO c FROM public.supermama_courses WHERE id = p_course AND partner_id = public._sm_partner_id() FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'SM_COURSE_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF p_publish THEN
    IF c.medical_reviewer IS NULL OR c.medical_reviewed_at IS NULL THEN RAISE EXCEPTION 'SM_MEDICAL_REVIEW_REQUIRED' USING ERRCODE = '22023'; END IF;
    IF NOT EXISTS (SELECT 1 FROM public.supermama_lessons WHERE course_id = c.id) THEN RAISE EXCEPTION 'SM_NO_LESSONS' USING ERRCODE = '22023'; END IF;
    IF EXISTS (SELECT 1 FROM public.supermama_lessons WHERE course_id = c.id AND video_path IS NULL) THEN RAISE EXCEPTION 'SM_LESSON_WITHOUT_VIDEO' USING ERRCODE = '22023'; END IF;
    IF c.title->>'az' LIKE '%{{NEEDED%' THEN RAISE EXCEPTION 'SM_TITLE_PLACEHOLDER' USING ERRCODE = '22023'; END IF;
    UPDATE public.supermama_courses SET status = 'published', updated_at = now() WHERE id = c.id;
  ELSE
    UPDATE public.supermama_courses SET status = CASE WHEN status = 'published' THEN 'unpublished' ELSE status END, updated_at = now() WHERE id = c.id;
  END IF;
  RETURN jsonb_build_object('status', (SELECT status FROM public.supermama_courses WHERE id = c.id));
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_lesson_save_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE rid uuid := nullif(p->>'id', '')::uuid; cid uuid; out public.supermama_lessons;
BEGIN
  PERFORM public._sm_require_staff(true);
  IF rid IS NULL THEN
    SELECT id INTO cid FROM public.supermama_courses WHERE id = (p->>'course_id')::uuid AND partner_id = public._sm_partner_id();
    IF cid IS NULL THEN RAISE EXCEPTION 'SM_COURSE_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
    INSERT INTO public.supermama_lessons (course_id, title, body, position, duration_sec, is_free_preview)
    VALUES (cid, public._sm_i18n(p->'title', 120), public._sm_i18n(p->'body', 2000),
      coalesce((SELECT max(position) + 1 FROM public.supermama_lessons WHERE course_id = cid), 1),
      nullif(p->>'duration_sec', '')::integer, coalesce((p->>'is_free_preview')::boolean, false))
    RETURNING * INTO out;
  ELSE
    UPDATE public.supermama_lessons l SET title = public._sm_i18n(p->'title', 120), body = public._sm_i18n(p->'body', 2000),
      duration_sec = nullif(p->>'duration_sec', '')::integer, is_free_preview = coalesce((p->>'is_free_preview')::boolean, l.is_free_preview), updated_at = now()
    FROM public.supermama_courses c WHERE l.id = rid AND c.id = l.course_id AND c.partner_id = public._sm_partner_id()
    RETURNING l.* INTO out;
    IF out.id IS NULL THEN RAISE EXCEPTION 'SM_LESSON_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  END IF;
  RETURN to_jsonb(out) - 'video_path';
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_lesson_delete_v1(p_lesson uuid)
RETURNS text LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE path text;
BEGIN
  PERFORM public._sm_require_staff(true);
  DELETE FROM public.supermama_lessons l USING public.supermama_courses c
   WHERE l.id = p_lesson AND c.id = l.course_id AND c.partner_id = public._sm_partner_id() AND c.status <> 'published'
  RETURNING l.video_path INTO path;
  IF NOT FOUND THEN RAISE EXCEPTION 'SM_LESSON_NOT_DELETABLE' USING ERRCODE = '22023'; END IF;
  RETURN path;
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_lessons_reorder_v1(p_course uuid, p_ids uuid[])
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE i integer;
BEGIN
  PERFORM public._sm_require_staff(true);
  IF NOT EXISTS (SELECT 1 FROM public.supermama_courses WHERE id = p_course AND partner_id = public._sm_partner_id()) THEN
    RAISE EXCEPTION 'SM_COURSE_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF (SELECT count(*) FROM public.supermama_lessons WHERE course_id = p_course) <> coalesce(cardinality(p_ids), 0)
     OR EXISTS (SELECT 1 FROM unnest(p_ids) AS x(id) WHERE NOT EXISTS (SELECT 1 FROM public.supermama_lessons l WHERE l.id = x.id AND l.course_id = p_course)) THEN
    RAISE EXCEPTION 'SM_ORDER_INVALID' USING ERRCODE = '22023';
  END IF;
  FOR i IN 1..cardinality(p_ids) LOOP
    UPDATE public.supermama_lessons SET position = i, updated_at = now() WHERE id = p_ids[i];
  END LOOP;
END $$;

-- After a signed upload finished: the path must be the one the server issued for this lesson (prefix check) and,
-- where storage.objects is visible, the object must exist. Returns the previous file path so the caller can remove it.
CREATE OR REPLACE FUNCTION public.supermama_crm_lesson_video_set_v1(p_lesson uuid, p_path text, p_mime text, p_size bigint, p_duration integer DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE l public.supermama_lessons; old text; found_obj boolean;
BEGIN
  PERFORM public._sm_require_staff(true);
  SELECT l2.* INTO l FROM public.supermama_lessons l2 JOIN public.supermama_courses c ON c.id = l2.course_id
   WHERE l2.id = p_lesson AND c.partner_id = public._sm_partner_id() FOR UPDATE OF l2;
  IF NOT FOUND THEN RAISE EXCEPTION 'SM_LESSON_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF coalesce(p_path, '') NOT LIKE l.course_id::text || '/' || l.id::text || '/%' THEN RAISE EXCEPTION 'SM_PATH_INVALID' USING ERRCODE = '22023'; END IF;
  IF to_regclass('storage.objects') IS NOT NULL THEN
    EXECUTE 'SELECT EXISTS (SELECT 1 FROM storage.objects WHERE bucket_id = $1 AND name = $2)' INTO found_obj USING 'supermama-videos', p_path;
    IF NOT found_obj THEN RAISE EXCEPTION 'SM_UPLOAD_MISSING' USING ERRCODE = '22023'; END IF;
  END IF;
  old := l.video_path;
  UPDATE public.supermama_lessons SET video_path = p_path, video_mime = p_mime, video_size = p_size,
    duration_sec = coalesce(p_duration, duration_sec), updated_at = now() WHERE id = l.id;
  RETURN jsonb_build_object('previous', old);
END $$;

-- ── CRM: promotion ─────────────────────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.supermama_crm_promos_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._sm_require_staff(true);
  RETURN jsonb_build_object(
    'promos', coalesce((SELECT jsonb_agg(to_jsonb(x) - 'partner_id' ORDER BY x.created_at DESC) FROM public.supermama_promo_codes x WHERE x.partner_id = public._sm_partner_id()), '[]'::jsonb),
    'pushes', coalesce((SELECT jsonb_agg(to_jsonb(x) - 'partner_id' - 'reviewed_by' ORDER BY x.created_at DESC) FROM public.supermama_push_requests x WHERE x.partner_id = public._sm_partner_id()), '[]'::jsonb),
    'banners', coalesce((SELECT jsonb_agg(to_jsonb(x) - 'partner_id' - 'reviewed_by' ORDER BY x.created_at DESC) FROM public.supermama_banners x WHERE x.partner_id = public._sm_partner_id()), '[]'::jsonb));
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_promo_save_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE rid uuid := nullif(p->>'id', '')::uuid; pid uuid := public._sm_partner_id(); cid uuid; out public.supermama_promo_codes;
BEGIN
  PERFORM public._sm_require_staff(true);
  IF nullif(p->>'course_id', '') IS NOT NULL THEN SELECT id INTO cid FROM public.supermama_courses WHERE id = (p->>'course_id')::uuid AND partner_id = pid; END IF;
  IF rid IS NULL THEN
    INSERT INTO public.supermama_promo_codes (partner_id, code, kind, value, scope, course_id, max_uses, starts_at, ends_at, is_active, label, created_by)
    VALUES (pid, upper(btrim(p->>'code')), p->>'kind', (p->>'value')::numeric, coalesce(nullif(p->>'scope', ''), 'course'), cid,
      nullif(p->>'max_uses', '')::integer, nullif(p->>'starts_at', '')::timestamptz, nullif(p->>'ends_at', '')::timestamptz,
      coalesce((p->>'is_active')::boolean, true), nullif(left(coalesce(p->>'label', ''), 80), ''), auth.uid())
    RETURNING * INTO out;
  ELSE
    -- The code and its kind stay fixed once created (orders refer to them); limits, dates, value and state change.
    UPDATE public.supermama_promo_codes SET value = coalesce(nullif(p->>'value', '')::numeric, value), course_id = cid,
      max_uses = nullif(p->>'max_uses', '')::integer, starts_at = nullif(p->>'starts_at', '')::timestamptz, ends_at = nullif(p->>'ends_at', '')::timestamptz,
      is_active = coalesce((p->>'is_active')::boolean, is_active), label = nullif(left(coalesce(p->>'label', ''), 80), ''), updated_at = now()
    WHERE id = rid AND partner_id = pid RETURNING * INTO out;
    IF out.id IS NULL THEN RAISE EXCEPTION 'SM_PROMO_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  END IF;
  RETURN to_jsonb(out) - 'partner_id';
END $$;

-- Push campaign request: Anacan admin reviews it (supermama_admin_push_review_v1) and sends it with the admin push tool.
CREATE OR REPLACE FUNCTION public.supermama_crm_push_request_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE out public.supermama_push_requests; stages jsonb;
BEGIN
  PERFORM public._sm_require_staff(true);
  PERFORM public._sm_require_flag('push_campaigns');
  IF (SELECT count(*) FROM public.supermama_push_requests WHERE partner_id = public._sm_partner_id() AND status = 'pending') >= 5 THEN
    RAISE EXCEPTION 'SM_TOO_MANY_PENDING' USING ERRCODE = '22023';
  END IF;
  stages := coalesce((SELECT jsonb_agg(DISTINCT s) FROM jsonb_array_elements_text(coalesce(p->'audience'->'stages', '[]'::jsonb)) s
                      WHERE s IN ('flow', 'bump', 'mommy')), '[]'::jsonb);
  INSERT INTO public.supermama_push_requests (partner_id, title, body, audience, target, send_after, requested_by)
  VALUES (public._sm_partner_id(), btrim(p->>'title'), btrim(p->>'body'),
    jsonb_build_object('stages', stages, 'baku_only', coalesce((p->'audience'->>'baku_only')::boolean, false)),
    CASE WHEN p->>'target' IN ('hub', 'course', 'schedule') THEN p->>'target' ELSE 'hub' END,
    nullif(p->>'send_after', '')::timestamptz, auth.uid())
  RETURNING * INTO out;
  RETURN to_jsonb(out) - 'partner_id';
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_push_withdraw_v1(p_id uuid)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._sm_require_staff(true);
  UPDATE public.supermama_push_requests SET status = 'withdrawn', updated_at = now() WHERE id = p_id AND partner_id = public._sm_partner_id() AND status = 'pending';
END $$;

-- Banner: every edit goes back to admin review; only approved + active banners reach the app.
CREATE OR REPLACE FUNCTION public.supermama_crm_banner_save_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE rid uuid := nullif(p->>'id', '')::uuid; pid uuid := public._sm_partner_id(); cid uuid; out public.supermama_banners;
BEGIN
  PERFORM public._sm_require_staff(true);
  IF nullif(p->>'course_id', '') IS NOT NULL THEN SELECT id INTO cid FROM public.supermama_courses WHERE id = (p->>'course_id')::uuid AND partner_id = pid; END IF;
  IF rid IS NULL THEN
    INSERT INTO public.supermama_banners (partner_id, title, subtitle, cta, image_url, target, course_id, is_active, starts_at, ends_at)
    VALUES (pid, public._sm_i18n(p->'title', 80), public._sm_i18n(p->'subtitle', 140), public._sm_i18n(p->'cta', 30), nullif(p->>'image_url', ''),
      CASE WHEN p->>'target' IN ('hub', 'course', 'schedule') THEN p->>'target' ELSE 'hub' END, cid, coalesce((p->>'is_active')::boolean, true),
      nullif(p->>'starts_at', '')::timestamptz, nullif(p->>'ends_at', '')::timestamptz)
    RETURNING * INTO out;
  ELSE
    UPDATE public.supermama_banners SET title = public._sm_i18n(p->'title', 80), subtitle = public._sm_i18n(p->'subtitle', 140), cta = public._sm_i18n(p->'cta', 30),
      image_url = nullif(p->>'image_url', ''), target = CASE WHEN p->>'target' IN ('hub', 'course', 'schedule') THEN p->>'target' ELSE target END,
      course_id = cid, is_active = coalesce((p->>'is_active')::boolean, is_active), starts_at = nullif(p->>'starts_at', '')::timestamptz,
      ends_at = nullif(p->>'ends_at', '')::timestamptz, status = 'pending', reviewed_at = NULL, reviewed_by = NULL, updated_at = now()
    WHERE id = rid AND partner_id = pid RETURNING * INTO out;
    IF out.id IS NULL THEN RAISE EXCEPTION 'SM_BANNER_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  END IF;
  RETURN to_jsonb(out) - 'partner_id';
END $$;

-- ── CRM: team, services, questions, settings ───────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.supermama_crm_team_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE r text := public._sm_require_staff(false); pid uuid := public._sm_partner_id();
BEGIN
  RETURN jsonb_build_object(
    'experts', coalesce((SELECT jsonb_agg(to_jsonb(e) - 'partner_id' ORDER BY e.sort_order, e.name) FROM public.supermama_experts e WHERE e.partner_id = pid), '[]'::jsonb),
    'services', coalesce((SELECT jsonb_agg(to_jsonb(s) - 'partner_id' ORDER BY s.sort_order, s.slug) FROM public.supermama_services s WHERE s.partner_id = pid), '[]'::jsonb),
    'staff', CASE WHEN r = 'trainer' THEN '[]'::jsonb ELSE coalesce((SELECT jsonb_agg(jsonb_build_object('id', s.id, 'role', s.role, 'display_name', s.display_name,
        'email', u.email, 'created_at', s.created_at) ORDER BY s.created_at)
      FROM public.supermama_staff s LEFT JOIN auth.users u ON u.id = s.user_id WHERE s.partner_id = pid), '[]'::jsonb) END);
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_expert_save_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE rid uuid := nullif(p->>'id', '')::uuid; pid uuid := public._sm_partner_id(); out public.supermama_experts;
BEGIN
  PERFORM public._sm_require_staff(true);
  IF rid IS NULL THEN
    INSERT INTO public.supermama_experts (partner_id, name, role, bio, photo_url, answers_questions, is_active, sort_order)
    VALUES (pid, btrim(p->>'name'), public._sm_i18n(p->'role', 120), public._sm_i18n(p->'bio', 1500), nullif(p->>'photo_url', ''),
      coalesce((p->>'answers_questions')::boolean, false), coalesce((p->>'is_active')::boolean, true), coalesce((p->>'sort_order')::integer, 0))
    RETURNING * INTO out;
  ELSE
    -- credentials_checked is set by Anacan admin only (supermama_admin_expert_check_v1).
    UPDATE public.supermama_experts SET name = btrim(p->>'name'), role = public._sm_i18n(p->'role', 120), bio = public._sm_i18n(p->'bio', 1500),
      photo_url = nullif(p->>'photo_url', ''), answers_questions = coalesce((p->>'answers_questions')::boolean, answers_questions),
      is_active = coalesce((p->>'is_active')::boolean, is_active), sort_order = coalesce((p->>'sort_order')::integer, sort_order), updated_at = now()
    WHERE id = rid AND partner_id = pid RETURNING * INTO out;
    IF out.id IS NULL THEN RAISE EXCEPTION 'SM_EXPERT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  END IF;
  RETURN to_jsonb(out) - 'partner_id';
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_service_save_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE rid uuid := nullif(p->>'id', '')::uuid; pid uuid := public._sm_partner_id(); out public.supermama_services;
BEGIN
  PERFORM public._sm_require_staff(true);
  IF rid IS NULL THEN
    INSERT INTO public.supermama_services (partner_id, slug, title, body, image_url, price_azn, duration_min, bookable, is_active, sort_order)
    VALUES (pid, lower(btrim(p->>'slug')), public._sm_i18n(p->'title', 80), public._sm_i18n(p->'body', 1500), nullif(p->>'image_url', ''),
      nullif(p->>'price', '')::numeric, nullif(p->>'duration_min', '')::integer, coalesce((p->>'bookable')::boolean, true),
      coalesce((p->>'is_active')::boolean, true), coalesce((p->>'sort_order')::integer, 0))
    RETURNING * INTO out;
  ELSE
    UPDATE public.supermama_services SET title = public._sm_i18n(p->'title', 80), body = public._sm_i18n(p->'body', 1500),
      image_url = CASE WHEN p ? 'image_url' THEN nullif(p->>'image_url', '') ELSE image_url END,
      price_azn = nullif(p->>'price', '')::numeric, duration_min = nullif(p->>'duration_min', '')::integer,
      bookable = coalesce((p->>'bookable')::boolean, bookable), is_active = coalesce((p->>'is_active')::boolean, is_active),
      sort_order = coalesce((p->>'sort_order')::integer, sort_order), updated_at = now()
    WHERE id = rid AND partner_id = pid RETURNING * INTO out;
    IF out.id IS NULL THEN RAISE EXCEPTION 'SM_SERVICE_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  END IF;
  RETURN to_jsonb(out) - 'partner_id';
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_questions_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._sm_require_staff(false);
  -- The asker stays anonymous to the partner (a question is not consent to be contacted).
  RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('id', q.id, 'question', q.question, 'answer', q.answer, 'status', q.status,
      'expert_id', q.expert_id, 'expert', (SELECT e.name FROM public.supermama_experts e WHERE e.id = q.expert_id),
      'asker', upper(left(md5(q.user_id::text), 6)), 'created_at', q.created_at, 'answered_at', q.answered_at) ORDER BY q.status = 'open' DESC, q.created_at DESC)
    FROM (SELECT * FROM public.supermama_questions WHERE partner_id = public._sm_partner_id() ORDER BY created_at DESC LIMIT 500) q), '[]'::jsonb);
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_question_answer_v1(p_id uuid, p_answer text, p_status text DEFAULT 'answered')
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._sm_require_staff(false);
  IF p_status NOT IN ('answered', 'declined') THEN RAISE EXCEPTION 'SM_STATUS_INVALID' USING ERRCODE = '22023'; END IF;
  UPDATE public.supermama_questions SET status = p_status, answer = CASE WHEN p_status = 'answered' THEN btrim(p_answer) ELSE answer END,
    answered_by = auth.uid(), answered_at = now()
  WHERE id = p_id AND partner_id = public._sm_partner_id();
  IF NOT FOUND THEN RAISE EXCEPTION 'SM_QUESTION_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
END $$;

CREATE OR REPLACE FUNCTION public.supermama_crm_settings_save_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE r text := public._sm_require_staff(true); origins text[]; o text; ph text := public._sm_phone(p->>'phone'); wa text := public._sm_phone(p->>'whatsapp');
BEGIN
  IF ph = 'INVALID' OR wa = 'INVALID' THEN RAISE EXCEPTION 'SM_PHONE_INVALID' USING ERRCODE = '22023'; END IF;
  origins := ARRAY(SELECT DISTINCT lower(btrim(x)) FROM jsonb_array_elements_text(coalesce(p->'website_origins', '[]'::jsonb)) x WHERE btrim(x) <> '');
  FOREACH o IN ARRAY origins LOOP
    IF o !~ '^https://[a-z0-9.-]+\.[a-z]{2,24}$' THEN RAISE EXCEPTION 'SM_ORIGIN_INVALID: %', o USING ERRCODE = '22023'; END IF;
  END LOOP;
  IF cardinality(origins) > 5 THEN RAISE EXCEPTION 'SM_ORIGIN_INVALID' USING ERRCODE = '22023'; END IF;
  UPDATE public.supermama_partners SET phone = ph, whatsapp = wa, address = nullif(left(btrim(coalesce(p->>'address', '')), 300), ''),
    instagram = nullif(regexp_replace(btrim(coalesce(p->>'instagram', '')), '^@', ''), ''),
    working_hours = CASE WHEN jsonb_typeof(p->'working_hours') = 'object' THEN p->'working_hours' ELSE working_hours END,
    sla_minutes = coalesce(nullif(p->>'sla_minutes', '')::integer, sla_minutes),
    -- Widget origins decide where the public form may be embedded: owner or Anacan admin only.
    website_origins = CASE WHEN r IN ('owner', 'admin') AND p ? 'website_origins' THEN origins ELSE website_origins END,
    updated_at = now()
  WHERE id = public._sm_partner_id();
  RETURN public.supermama_crm_me_v1();
END $$;

-- ── Anacan admin (Admin › Supermama) ────────────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.supermama_admin_overview_v1()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE pid uuid := public._sm_partner_id();
BEGIN
  PERFORM public._sm_require_admin();
  RETURN jsonb_build_object(
    'settings', (SELECT jsonb_object_agg(k, coalesce((public._sm_settings()->k) = 'true'::jsonb, false)) FROM unnest(public._sm_flag_keys()) AS k),
    'staff', coalesce((SELECT jsonb_agg(jsonb_build_object('id', s.id, 'user_id', s.user_id, 'email', u.email, 'role', s.role,
        'display_name', s.display_name, 'created_at', s.created_at) ORDER BY s.created_at)
      FROM public.supermama_staff s LEFT JOIN auth.users u ON u.id = s.user_id WHERE s.partner_id = pid), '[]'::jsonb),
    'courses', coalesce((SELECT jsonb_agg(jsonb_build_object('id', c.id, 'title', c.title->>'az', 'status', c.status, 'price', c.price_azn,
        'medical_reviewer', c.medical_reviewer, 'medical_reviewed_at', c.medical_reviewed_at, 'medical_review_note', c.medical_review_note,
        'lessons', (SELECT count(*) FROM public.supermama_lessons l WHERE l.course_id = c.id),
        'videos', (SELECT count(*) FROM public.supermama_lessons l WHERE l.course_id = c.id AND l.video_path IS NOT NULL)) ORDER BY c.created_at)
      FROM public.supermama_courses c WHERE c.partner_id = pid), '[]'::jsonb),
    'experts', coalesce((SELECT jsonb_agg(jsonb_build_object('id', e.id, 'name', e.name, 'role', e.role->>'az', 'credentials_checked', e.credentials_checked,
        'is_active', e.is_active) ORDER BY e.sort_order, e.name) FROM public.supermama_experts e WHERE e.partner_id = pid), '[]'::jsonb),
    'pushes', coalesce((SELECT jsonb_agg(to_jsonb(x) - 'partner_id' ORDER BY x.status = 'pending' DESC, x.created_at DESC)
      FROM (SELECT * FROM public.supermama_push_requests WHERE partner_id = pid ORDER BY created_at DESC LIMIT 50) x), '[]'::jsonb),
    'banners', coalesce((SELECT jsonb_agg(to_jsonb(x) - 'partner_id' ORDER BY x.status = 'pending' DESC, x.updated_at DESC)
      FROM public.supermama_banners x WHERE x.partner_id = pid), '[]'::jsonb),
    'counts', jsonb_build_object(
      'leads_new', (SELECT count(*) FROM public.supermama_leads WHERE partner_id = pid AND stage = 'new'),
      'orders_paid', (SELECT count(*) FROM public.supermama_orders WHERE partner_id = pid AND status = 'paid'),
      'questions_open', (SELECT count(*) FROM public.supermama_questions WHERE partner_id = pid AND status = 'open')));
END $$;

-- Saves every flag at once as strict booleans (unknown keys are dropped, missing keys become false).
CREATE OR REPLACE FUNCTION public.supermama_admin_set_flags_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE v jsonb;
BEGIN
  PERFORM public._sm_require_admin();
  IF p IS NULL OR jsonb_typeof(p) <> 'object' THEN RAISE EXCEPTION 'SM_FLAGS_INVALID' USING ERRCODE = '22023'; END IF;
  SELECT jsonb_object_agg(k, coalesce(p->k = 'true'::jsonb, false)) INTO v FROM unnest(public._sm_flag_keys()) AS k;
  UPDATE public.app_settings SET value = v WHERE key = 'supermama';
  IF NOT FOUND THEN INSERT INTO public.app_settings (key, value) VALUES ('supermama', v); END IF;
  RETURN v;
END $$;

CREATE OR REPLACE FUNCTION public.supermama_admin_set_staff_v1(p_email text, p_role text, p_add boolean, p_display_name text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE uid uuid;
BEGIN
  PERFORM public._sm_require_admin();
  SELECT u.id INTO uid FROM auth.users u WHERE lower(u.email) = lower(btrim(coalesce(p_email, ''))) LIMIT 1;
  IF uid IS NULL THEN RETURN jsonb_build_object('ok', false, 'error', 'no_account'); END IF;
  IF p_add THEN
    IF coalesce(p_role, '') NOT IN ('owner', 'manager', 'trainer') THEN RETURN jsonb_build_object('ok', false, 'error', 'role'); END IF;
    INSERT INTO public.supermama_staff (partner_id, user_id, role, display_name, created_by)
    VALUES (public._sm_partner_id(), uid, p_role, nullif(left(btrim(coalesce(p_display_name, '')), 80), ''), auth.uid())
    ON CONFLICT (partner_id, user_id) DO UPDATE SET role = EXCLUDED.role, display_name = coalesce(EXCLUDED.display_name, public.supermama_staff.display_name);
  ELSE
    DELETE FROM public.supermama_staff WHERE partner_id = public._sm_partner_id() AND user_id = uid;
  END IF;
  RETURN jsonb_build_object('ok', true);
END $$;

-- Medical review of a course (health safety): reviewer name + date; clearing it unpublishes the course.
CREATE OR REPLACE FUNCTION public.supermama_admin_course_review_v1(p_course uuid, p_reviewer text, p_note text, p_approved boolean)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._sm_require_admin();
  IF p_approved THEN
    IF length(btrim(coalesce(p_reviewer, ''))) < 2 THEN RAISE EXCEPTION 'SM_REVIEWER_REQUIRED' USING ERRCODE = '22023'; END IF;
    UPDATE public.supermama_courses SET medical_reviewer = left(btrim(p_reviewer), 120), medical_reviewed_at = now(),
      medical_review_note = nullif(left(btrim(coalesce(p_note, '')), 1000), ''), updated_at = now() WHERE id = p_course;
  ELSE
    UPDATE public.supermama_courses SET status = CASE WHEN status = 'published' THEN 'unpublished' ELSE status END,
      medical_reviewer = NULL, medical_reviewed_at = NULL, medical_review_note = nullif(left(btrim(coalesce(p_note, '')), 1000), ''), updated_at = now()
     WHERE id = p_course;
  END IF;
  IF NOT FOUND THEN RAISE EXCEPTION 'SM_COURSE_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
END $$;

CREATE OR REPLACE FUNCTION public.supermama_admin_expert_check_v1(p_expert uuid, p_checked boolean)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._sm_require_admin();
  UPDATE public.supermama_experts SET credentials_checked = coalesce(p_checked, false), updated_at = now() WHERE id = p_expert;
END $$;

CREATE OR REPLACE FUNCTION public.supermama_admin_push_review_v1(p_id uuid, p_status text, p_note text)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._sm_require_admin();
  IF p_status NOT IN ('approved', 'rejected', 'sent') THEN RAISE EXCEPTION 'SM_STATUS_INVALID' USING ERRCODE = '22023'; END IF;
  UPDATE public.supermama_push_requests SET status = p_status, review_note = nullif(left(btrim(coalesce(p_note, '')), 500), ''),
    reviewed_by = auth.uid(), reviewed_at = now(), updated_at = now() WHERE id = p_id AND status IN ('pending', 'approved');
  IF NOT FOUND THEN RAISE EXCEPTION 'SM_PUSH_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
END $$;

CREATE OR REPLACE FUNCTION public.supermama_admin_banner_review_v1(p_id uuid, p_approved boolean)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
  PERFORM public._sm_require_admin();
  UPDATE public.supermama_banners SET status = CASE WHEN p_approved THEN 'approved' ELSE 'rejected' END, reviewed_by = auth.uid(), reviewed_at = now(), updated_at = now()
   WHERE id = p_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'SM_BANNER_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
END $$;

-- ── Storage buckets ───────────────────────────────────────────────────────────────────────
-- supermama-videos is PRIVATE: no storage.objects policies are added, so clients cannot list or read it; files reach
-- people only through short-lived signed URLs from supermama-video, uploads only through signed upload URLs from
-- supermama-crm. supermama-media (covers, expert photos, banner images) is public read, written the same way.
DO $$
BEGIN
  IF to_regclass('storage.buckets') IS NOT NULL THEN
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
      VALUES ('supermama-videos', 'supermama-videos', false, 2147483648, ARRAY['video/mp4', 'video/webm', 'video/quicktime', 'video/x-m4v'])
      ON CONFLICT (id) DO UPDATE SET public = false;
    INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
      VALUES ('supermama-media', 'supermama-media', true, 5242880, ARRAY['image/jpeg', 'image/png', 'image/webp'])
      ON CONFLICT (id) DO NOTHING;
  END IF;
END $$;

-- ── Grants ─────────────────────────────────────────────────────────────────────────────────
DO $$
DECLARE f text;
BEGIN
  FOR f IN SELECT p.oid::regprocedure::text FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public' AND (p.proname LIKE 'supermama\_%' OR p.proname LIKE '\_sm\_%') LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', f);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', f);
  END LOOP;
  -- Signed-in callers (each function checks the user, the feature flag and, for CRM/admin, the role).
  FOR f IN SELECT p.oid::regprocedure::text FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
            WHERE n.nspname = 'public' AND p.proname LIKE 'supermama\_%' AND p.proname NOT LIKE 'supermama\_svc\_%' LOOP
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', f);
  END LOOP;
  GRANT EXECUTE ON FUNCTION public.supermama_flags_v1() TO anon;
END $$;

-- ── Verification ───────────────────────────────────────────────────────────────────────────
DO $$
BEGIN
  IF (SELECT count(*) FROM _anacan_gcp_migration.guarded_relations WHERE schema_name = 'public' AND table_name LIKE 'supermama\_%') <> 16 THEN
    RAISE EXCEPTION 'SUPERMAMA_GUARD_ENROLLMENT_INCOMPLETE';
  END IF;
  IF (SELECT count(*) FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND NOT t.tgisinternal AND t.tgname IN ('anacan_gcp_writer_guard', 'anacan_gcp_change', 'anacan_gcp_truncate')
        AND c.relname LIKE 'supermama\_%') <> 48 THEN
    RAISE EXCEPTION 'SUPERMAMA_GUARD_TRIGGERS_INCOMPLETE';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
             WHERE n.nspname = 'public' AND c.relname LIKE 'supermama\_%' AND c.relkind = 'r' AND NOT c.relrowsecurity) THEN
    RAISE EXCEPTION 'SUPERMAMA_RLS_OFF';
  END IF;
  IF has_table_privilege('authenticated', 'public.supermama_orders', 'SELECT') OR has_table_privilege('anon', 'public.supermama_leads', 'INSERT')
     OR has_table_privilege('authenticated', 'public.supermama_course_access', 'INSERT')
     OR has_function_privilege('authenticated', 'public.supermama_svc_order_paid_v1(uuid,numeric,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.supermama_catalog_v1(text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public._sm_price(uuid,text,boolean)', 'EXECUTE') THEN
    RAISE EXCEPTION 'SUPERMAMA_GRANTS_TOO_WIDE';
  END IF;
  IF public._sm_flag('enabled') AND NOT EXISTS (SELECT 1 FROM public.app_settings WHERE key = 'supermama' AND value ? 'enabled') THEN
    RAISE EXCEPTION 'SUPERMAMA_FLAGS_UNEXPECTED';
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
