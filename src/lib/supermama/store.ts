// Native (App Store / Google Play) products for Supermama courses, bought through RevenueCat as non-subscription
// purchases and confirmed on the server (supermama-pay store_confirm, which reads SUPERMAMA_STORE_PRODUCTS).
// Until the products exist in both stores and in RevenueCat, these stay placeholders and the native app hides purchase.

export const SUPERMAMA_STORE_ENTITLEMENT = '{{NEEDED: RevenueCat entitlement id for Supermama courses}}';

/** course id → store product ids. Fill in after the store setup in docs/SUPERMAMA.md. */
export const SUPERMAMA_STORE_PRODUCTS: Record<string, { ios: string; android: string }> = {
  // '<course uuid>': { ios: '{{NEEDED: App Store product id}}', android: '{{NEEDED: Google Play product id}}' },
};

export const isConfiguredId = (value: string | undefined | null): value is string =>
  typeof value === 'string' && /^[A-Za-z0-9._:-]{3,160}$/.test(value);

export function storeProductFor(courseId: string, platform: 'ios' | 'android' | 'web',
  products: Record<string, { ios: string; android: string }> = SUPERMAMA_STORE_PRODUCTS,
  entitlement: string = SUPERMAMA_STORE_ENTITLEMENT): string | null {
  if (platform === 'web' || !isConfiguredId(entitlement)) return null;
  const id = products[courseId]?.[platform];
  return isConfiguredId(id) ? id : null;
}
