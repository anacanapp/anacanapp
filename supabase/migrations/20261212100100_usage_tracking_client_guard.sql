-- ============================================================
-- usage_tracking: client sessions may only move counters forward.
--
-- Free-tier daily limits for paid AI features are enforced server-side
-- (supabase/functions/_shared/usage-limit.ts) from usage_tracking. The app
-- itself also writes this table (useSubscription.ts) and only ever increments
-- usage_count / usage_seconds. This trigger keeps that contract for end-user
-- sessions: identity columns cannot be changed on UPDATE and counters never
-- decrease. Values are clamped, not rejected, so no client request starts
-- failing. Service-role writes (edge functions, admin tooling) are unaffected.
-- ============================================================
CREATE OR REPLACE FUNCTION public.usage_tracking_client_guard()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF current_user = 'authenticated' OR current_user = 'anon' THEN
    NEW.user_id := OLD.user_id;
    NEW.feature_type := OLD.feature_type;
    NEW.usage_date := OLD.usage_date;
    NEW.usage_count := GREATEST(COALESCE(NEW.usage_count, 0), COALESCE(OLD.usage_count, 0));
    NEW.usage_seconds := GREATEST(COALESCE(NEW.usage_seconds, 0), COALESCE(OLD.usage_seconds, 0));
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS usage_tracking_client_guard ON public.usage_tracking;
CREATE TRIGGER usage_tracking_client_guard
  BEFORE UPDATE ON public.usage_tracking
  FOR EACH ROW EXECUTE FUNCTION public.usage_tracking_client_guard();
