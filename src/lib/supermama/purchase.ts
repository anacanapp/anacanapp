// Buying a course. Native apps: App Store / Google Play through RevenueCat (non-subscription product), then the server
// confirms the transaction with RevenueCat and grants access. Web: Epoint card checkout priced on the server.
// The client never decides access: it only reloads the course after the server said so.
import { classifyPurchaseError } from '@/lib/purchase-errors';
import { getPlatform, hasRevenueCatPlugin, withNativeTimeout } from '@/lib/revenuecat';
import { SmError, type SupermamaApi } from './api';
import { storeProductFor } from './store';

export type PurchaseChannel = 'store' | 'epoint' | 'none';

/** Which way this device can pay: store products configured on native, Epoint card on the web, otherwise none. */
export function purchaseChannel(courseId: string, platform: 'ios' | 'android' | 'web', nativeStore: boolean, epointReady: boolean): PurchaseChannel {
  if (platform === 'web') return epointReady ? 'epoint' : 'none';
  return nativeStore && storeProductFor(courseId, platform) ? 'store' : 'none';
}

export type StoreOutcome = 'granted' | 'cancelled' | 'pending' | 'failed';

export async function buyWithStore(api: SupermamaApi, courseId: string): Promise<StoreOutcome> {
  const platform = getPlatform();
  if (platform === 'web' || !hasRevenueCatPlugin()) return 'failed';
  const productId = storeProductFor(courseId, platform);
  if (!productId) return 'failed';
  try {
    const { Purchases, PRODUCT_CATEGORY } = await import('@revenuecat/purchases-capacitor');
    const { products } = await withNativeTimeout(Purchases.getProducts({ productIdentifiers: [productId], type: PRODUCT_CATEGORY.NON_SUBSCRIPTION }));
    const product = products.find((p) => p.identifier === productId);
    if (!product) return 'failed';
    await Purchases.purchaseStoreProduct({ product });
  } catch (error) {
    const code = classifyPurchaseError(error);
    if (code === 'USER_CANCELLED') return 'cancelled';
    if (code === 'PURCHASE_PENDING') return 'pending';
    if (code !== 'ALREADY_OWNED') return 'failed';
  }
  return confirmStorePurchase(api, courseId, platform);
}

/** The store receipt can reach RevenueCat a moment after the purchase sheet closes: try a few times. */
export async function confirmStorePurchase(api: SupermamaApi, courseId: string, platform: 'ios' | 'android',
  waits: number[] = [0, 1500, 4000, 8000], sleep = (ms: number) => new Promise((r) => setTimeout(r, ms))): Promise<StoreOutcome> {
  for (const wait of waits) {
    if (wait) await sleep(wait);
    try {
      const result = await api.storeConfirm(courseId, platform);
      if (result.ok) return 'granted';
    } catch (error) {
      if (!(error instanceof SmError) || error.code !== 'purchase_not_found') return 'failed';
    }
  }
  return 'pending';
}

export type WebOutcome = { kind: 'redirect'; url: string } | { kind: 'free' } | { kind: 'error'; code: string };

export async function startWebCheckout(api: SupermamaApi, courseId: string, promo: string | null, language: string): Promise<WebOutcome> {
  try {
    const result = await api.epointStart(courseId, promo, language);
    if (result.free) return { kind: 'free' };
    if (result.checkout_url && /^https:\/\//.test(result.checkout_url)) return { kind: 'redirect', url: result.checkout_url };
    return { kind: 'error', code: 'checkout_unavailable' };
  } catch (error) {
    return { kind: 'error', code: error instanceof SmError ? error.code : 'SM_UNAVAILABLE' };
  }
}
