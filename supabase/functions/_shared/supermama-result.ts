// Supermama video-course orders paid by card share the Epoint merchant Result URL (epoint-payment ?action=callback).
// epoint-payment has already checked the callback signature. Here the payment is re-confirmed with get-status, and
// supermama_svc_order_paid_v1 grants access only when the paid amount equals the server-priced order and the order
// still belongs to an existing account.
import { epointRequest, type EpointConfig } from './epoint.ts';

/** Only rpc is used, so any supabase-js client version fits (epoint-payment imports a different one). */
export interface RpcClient {
  rpc: (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: { message?: string } | null }>;
}

const ORDER_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export async function isSupermamaOrder(admin: RpcClient, orderId: unknown): Promise<boolean> {
  if (typeof orderId !== 'string' || !ORDER_ID.test(orderId)) return false;
  const { data } = await admin.rpc('supermama_svc_order_get_v1', { p_order: orderId });
  return !!data && typeof data === 'object' && (data as Record<string, unknown>).provider === 'epoint';
}

export type SupermamaResult = 'paid' | 'duplicate' | 'failed' | 'not_found' | 'not_confirmed' | 'rejected';

export async function applySupermamaResult(admin: RpcClient, config: EpointConfig, payload: Record<string, unknown>): Promise<SupermamaResult> {
  const orderId = typeof payload.order_id === 'string' && ORDER_ID.test(payload.order_id) ? payload.order_id : null;
  if (!orderId) return 'not_found';
  if (payload.status !== 'success') {
    await admin.rpc('supermama_svc_order_failed_v1', { p_order: orderId, p_status: typeof payload.status === 'string' ? payload.status : 'failed' });
    return 'failed';
  }
  const { result: status } = await epointRequest(config, 'get-status', { order_id: orderId });
  const paid = Number(status.amount ?? payload.amount);
  if (status.status !== 'success' || (status.currency !== undefined && status.currency !== 'AZN') || !Number.isFinite(paid)) return 'not_confirmed';
  const transaction = typeof payload.transaction === 'string' ? payload.transaction.slice(0, 128) : '';
  const { data, error } = await admin.rpc('supermama_svc_order_paid_v1', { p_order: orderId, p_amount: paid, p_transaction: transaction });
  if (error) return 'not_confirmed';
  if (data === 'paid' || data === 'duplicate' || data === 'not_found') return data;
  // amount_mismatch / no_owner / not_payable: acknowledged (no retry would change it) and left for the team to reconcile.
  console.error('[supermama] order not granted:', String(data).slice(0, 40));
  return 'rejected';
}
