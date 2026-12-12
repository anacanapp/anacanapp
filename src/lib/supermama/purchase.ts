// Buying a course: Epoint card checkout priced on the server, on the web and in the native app alike (no App Store /
// Google Play purchase). The client never decides access: it only reloads the course after the server said so.
import { SmError, type SupermamaApi } from './api';

export type PurchaseChannel = 'epoint' | 'none';

/** Card payment when the Epoint merchant is live, otherwise none. */
export function purchaseChannel(epointReady: boolean): PurchaseChannel {
  return epointReady ? 'epoint' : 'none';
}

export type WebOutcome = { kind: 'redirect'; url: string } | { kind: 'free' } | { kind: 'error'; code: string };

export async function startWebCheckout(api: SupermamaApi, courseId: string, promo: string | null, language: string,
  platform: 'web' | 'ios' | 'android' = 'web'): Promise<WebOutcome> {
  try {
    const result = await api.epointStart(courseId, promo, language, platform);
    if (result.free) return { kind: 'free' };
    if (result.checkout_url && /^https:\/\//.test(result.checkout_url)) return { kind: 'redirect', url: result.checkout_url };
    return { kind: 'error', code: 'checkout_unavailable' };
  } catch (error) {
    return { kind: 'error', code: error instanceof SmError ? error.code : 'SM_UNAVAILABLE' };
  }
}
