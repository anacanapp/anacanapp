// Supermama notifications (20261213170000_supermama_notify.sql): database triggers queue the in-app row and an outbox
// row; this sends the outbox to FCM. Called by supermama-crm {action:'notify_flush'}, supermama-widget after a website
// request, and the 15-minute web-premium-renew nudge timer as the safety net. Never logs user ids, tokens or texts.
import { fcmFromEnv, pushToUser } from './premium-lifecycle-push.ts';

// deno-lint-ignore no-explicit-any
// eslint-disable-next-line @typescript-eslint/no-explicit-any
type Admin = any;
type Due = { id: string; user_id: string; kind: string; title: string; body: string; deeplink: string | null };

export async function drainSupermamaNotifications(admin: Admin, limit = 50) {
  const summary = { due: 0, push: 0, errors: 0, push_issues: {} as Record<string, number> };
  const { data, error } = await admin.rpc('supermama_svc_notify_due_v1', { p_limit: limit });
  if (error) { summary.errors += 1; return summary; }
  const due: Due[] = Array.isArray(data) ? data : [];
  summary.due = due.length;
  if (!due.length) return summary;
  const fcm = await fcmFromEnv();
  for (const row of due) {
    try {
      if (!fcm) { summary.push_issues.fcm_unavailable = (summary.push_issues.fcm_unavailable ?? 0) + 1; await admin.rpc('supermama_svc_notify_retry_v1', { p_id: row.id }); continue; }
      const payload: Record<string, string> = { type: row.kind };
      if (row.deeplink) payload.deeplink = row.deeplink;
      const sent = await pushToUser(admin, fcm, row.user_id, { title: row.title, body: row.body }, payload, summary.push_issues);
      summary.push += sent;
      await admin.rpc('supermama_svc_notify_done_v1', { p_id: row.id, p_delivered: sent });
    } catch {
      summary.errors += 1;
      try { await admin.rpc('supermama_svc_notify_retry_v1', { p_id: row.id }); } catch { /* the 2-minute claim expires */ }
    }
  }
  return summary;
}
