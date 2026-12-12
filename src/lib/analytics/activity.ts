/**
 * Daily activity marker for retention (migration 20261212120000_user_activity_days.sql).
 *
 * On app open / resume the signed-in user inserts one row (user_id, day) into public.user_activity_days. The day is
 * set by the database (Asia/Baku calendar day, the same day boundary as the admin reports), the insert ignores an
 * existing row, and RLS only allows the caller's own id for today. No other data is sent: no device, version,
 * location or event properties. This is first-party product operation data and does not depend on the optional
 * analytics/attribution consent, which only governs the third-party and event-level analytics in track.ts.
 *
 * Never throws and never blocks: retention data must not break the app.
 */
import { supabase } from '@/integrations/supabase/client';

const STORAGE_PREFIX = 'anacan_activity_day_v1:';
const BAKU_OFFSET_MS = 4 * 60 * 60 * 1000; // Asia/Baku is UTC+4 all year (no DST since 2016).

/** The Asia/Baku calendar day (YYYY-MM-DD) the server will record for `now`. */
export function activityDay(now: Date = new Date()): string {
  return new Date(now.getTime() + BAKU_OFFSET_MS).toISOString().slice(0, 10);
}

const recorded = new Map<string, string>();
const inFlight = new Map<string, Promise<boolean>>();

function storedDay(userId: string): string | null {
  try { return globalThis.localStorage?.getItem(STORAGE_PREFIX + userId) ?? null; } catch { return null; }
}
function rememberDay(userId: string, day: string) {
  recorded.set(userId, day);
  try { globalThis.localStorage?.setItem(STORAGE_PREFIX + userId, day); } catch { /* private mode */ }
}

/**
 * Records today's activity row once per user per day. Resolves true when a row was written (or already existed
 * server-side), false when skipped or failed. Safe to call on every open/resume.
 */
export function recordActivityDay(userId: string | null | undefined, now: Date = new Date()): Promise<boolean> {
  if (!userId) return Promise.resolve(false);
  const day = activityDay(now);
  if (recorded.get(userId) === day || storedDay(userId) === day) { recorded.set(userId, day); return Promise.resolve(false); }
  const key = `${userId}|${day}`;
  const pending = inFlight.get(key);
  if (pending) return pending;
  const run = (async () => {
    try {
      const { error } = await (supabase as unknown as { from: (table: string) => { upsert: (row: Record<string, string>, options: Record<string, unknown>) => PromiseLike<{ error: unknown }> } })
        .from('user_activity_days')
        .upsert({ user_id: userId }, { onConflict: 'user_id,day', ignoreDuplicates: true });
      if (error) return false;
      rememberDay(userId, day);
      return true;
    } catch {
      return false;
    } finally {
      inFlight.delete(key);
    }
  })();
  inFlight.set(key, run);
  return run;
}

/** Test hook. */
export function __resetActivityForTests() { recorded.clear(); inFlight.clear(); }
