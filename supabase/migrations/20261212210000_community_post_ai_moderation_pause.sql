-- Owner switch to pause the automatic (AI) review of community posts.
--
-- app_settings 'community_post_ai_moderation' = {"paused": true|false}. Default false: every new or edited post is
-- hidden as 'checking' until the moderation worker approves it, as before.
-- While paused, a new or edited post is published at once as 'approved' with no review row, so the worker has
-- nothing to check. Validation, media ownership, community blocks (trg_block_check), moderator removals and the
-- Anacan AI reply queue keep working. The hourly post limit counts posts instead of review rows.
-- Resume: UPDATE public.app_settings SET value = jsonb_set(value, '{paused}', 'false') WHERE key = 'community_post_ai_moderation';
-- Posts published while paused are not re-checked when the review is resumed.

INSERT INTO public.app_settings (key, value, description)
VALUES ('community_post_ai_moderation', '{"paused": false}'::jsonb, 'Pause automatic AI review of community posts (owner switch)')
ON CONFLICT (key) DO NOTHING;

CREATE OR REPLACE FUNCTION public.community_ad_post_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE changed boolean; current_payload jsonb; paused boolean;
BEGIN
  -- Offline migration/CDC replay is an operator write, not a client submission.
  IF auth.uid() IS NULL AND coalesce(auth.role(),'') NOT IN ('authenticated','service_role') THEN RETURN NEW; END IF;
  IF TG_OP='UPDATE' AND current_setting('anacan.ad_moderation_transition',true)=NEW.id::text THEN RETURN NEW; END IF;
  IF TG_OP='UPDATE' AND (NEW.id IS DISTINCT FROM OLD.id OR NEW.user_id IS DISTINCT FROM OLD.user_id) THEN
    RAISE EXCEPTION 'MODERATION_POST_IDENTITY_IMMUTABLE' USING ERRCODE='42501';
  END IF;
  current_payload:=public.community_ad_payload_v1(to_jsonb(NEW));
  changed:=TG_OP='INSERT';
  IF TG_OP='UPDATE' THEN
    changed:=current_payload IS DISTINCT FROM public.community_ad_payload_v1(to_jsonb(OLD));
    IF NEW.ad_moderation_state IS DISTINCT FROM OLD.ad_moderation_state OR NEW.ad_moderation_revision IS DISTINCT FROM OLD.ad_moderation_revision
      OR NEW.ad_moderated_at IS DISTINCT FROM OLD.ad_moderated_at THEN RAISE EXCEPTION 'MODERATION_SERVER_FIELDS_ONLY' USING ERRCODE='42501'; END IF;
    IF NOT changed THEN
      IF OLD.ad_moderation_state IN ('checking','review','rejected') AND NEW.is_active IS DISTINCT FROM false THEN
        RAISE EXCEPTION 'MODERATION_PUBLICATION_DENIED' USING ERRCODE='42501';
      END IF;
      RETURN NEW;
    END IF;
  END IF;
  IF NEW.content IS NULL OR length(NEW.content)>20000 OR cardinality(NEW.media_urls)>10 OR array_position(NEW.media_urls,NULL) IS NOT NULL
    OR EXISTS(SELECT 1 FROM unnest(NEW.media_urls) u WHERE length(u)>2048) THEN RAISE EXCEPTION 'MODERATION_INVALID_POST' USING ERRCODE='22023'; END IF;
  IF TG_OP='INSERT' THEN
    IF NOT public.community_ad_media_ready_v1(NEW.media_urls,NEW.user_id) THEN RAISE EXCEPTION 'MODERATION_MEDIA_REUPLOAD_REQUIRED'; END IF;
  ELSIF NEW.media_urls IS DISTINCT FROM OLD.media_urls THEN
    IF NOT public.community_ad_media_ready_v1(NEW.media_urls,NEW.user_id) THEN RAISE EXCEPTION 'MODERATION_MEDIA_REUPLOAD_REQUIRED'; END IF;
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.user_id::text,322));
  paused:=coalesce((SELECT (s.value->>'paused')::boolean FROM public.app_settings s WHERE s.key='community_post_ai_moderation'),false);
  IF paused THEN
    IF (SELECT count(*) FROM public.community_posts WHERE user_id=NEW.user_id AND created_at>now()-interval '1 hour')
       +(SELECT count(*) FROM public.community_ad_reviews WHERE author_id=NEW.user_id AND created_at>now()-interval '1 hour')>=60 THEN
      RAISE EXCEPTION 'COMMUNITY_POST_RATE_LIMIT' USING ERRCODE='54000';
    END IF;
    IF TG_OP='INSERT' THEN
      NEW.is_active:=NEW.moderation_removed_at IS NULL;
    ELSIF OLD.ad_moderation_state IN ('checking','review','rejected') THEN
      NEW.is_active:=NEW.moderation_removed_at IS NULL;
    END IF;
    NEW.ad_moderation_state:='approved';
    NEW.ad_moderation_revision:=CASE WHEN TG_OP='INSERT' THEN 1 ELSE coalesce(OLD.ad_moderation_revision,0)+1 END;
    NEW.ad_moderated_at:=now();
    RETURN NEW;
  END IF;
  IF (SELECT count(*) FROM public.community_ad_reviews WHERE author_id=NEW.user_id AND created_at>now()-interval '1 hour')>=60 THEN
    RAISE EXCEPTION 'COMMUNITY_POST_RATE_LIMIT' USING ERRCODE='54000';
  END IF;
  NEW.is_active:=false; NEW.ad_moderation_state:='checking';
  NEW.ad_moderation_revision:=CASE WHEN TG_OP='INSERT' THEN 1 ELSE coalesce(OLD.ad_moderation_revision,0)+1 END;
  NEW.ad_moderated_at:=NULL;
  RETURN NEW;
END $function$;
