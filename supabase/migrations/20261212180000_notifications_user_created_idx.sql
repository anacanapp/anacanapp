-- Notifications list for one user, newest first.
--
-- The app reads notifications with `user_id = ? ORDER BY created_at DESC`.
-- Without this index the query scanned the whole table, which became the
-- largest load on the database during the signup surge on 2026-12-12.
--
-- Production already has this index: it was created on 2026-12-12 with
-- CREATE INDEX CONCURRENTLY so the table stayed writable. IF NOT EXISTS makes
-- this file a no-op there and creates the index on fresh databases.

CREATE INDEX IF NOT EXISTS notifications_user_created_idx
  ON public.notifications (user_id, created_at DESC);
