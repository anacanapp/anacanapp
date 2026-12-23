-- ============================================================
-- Partner venue PIN hashes are server-only.
--
-- Venue PINs are hashed by the admin-partner-venue-save edge function and
-- checked by partner-verify-redemption, both with the service role. No client
-- role needs to read partner_venues.pin_hash, so client roles keep column-level
-- SELECT on every other column and lose it on pin_hash. RLS policies are
-- unchanged. The admin panel lists venues with an explicit column list.
--
-- Columns are computed when the migration runs, so every existing column
-- (including localized *_xx columns) stays readable. A column added to
-- partner_venues later must be granted to anon/authenticated explicitly if a
-- client or a security_invoker view needs it.
-- ============================================================
DO $$
DECLARE
  r text;
  cols text;
BEGIN
  SELECT string_agg(quote_ident(column_name), ', ' ORDER BY ordinal_position)
    INTO cols
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'partner_venues' AND column_name <> 'pin_hash';

  IF cols IS NULL THEN
    RAISE NOTICE 'public.partner_venues not found; nothing to do';
    RETURN;
  END IF;

  FOREACH r IN ARRAY ARRAY['anon', 'authenticated'] LOOP
    -- Only narrow roles that can read the table today; never widen access.
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r)
       AND has_table_privilege(r, 'public.partner_venues', 'SELECT') THEN
      EXECUTE format('REVOKE SELECT ON public.partner_venues FROM %I', r);
      EXECUTE format('REVOKE SELECT (pin_hash) ON public.partner_venues FROM %I', r);
      EXECUTE format('GRANT SELECT (%s) ON public.partner_venues TO %I', cols, r);
    END IF;
  END LOOP;
END
$$;
