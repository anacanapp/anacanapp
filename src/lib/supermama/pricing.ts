// Promo pricing, the same rules as public._sm_discount in the database (the server always prices the real order;
// this copy is for previews in the CRM promo editor). Amounts are AZN with 2 decimals.

export type PromoKind = 'pct' | 'fixed' | 'price';

const cents = (value: number) => Math.round(value * 100);

/** pct: percent of the list price (rounded to cents) · fixed: an amount off · price: a fixed final price. Never below 0. */
export function promoDiscount(kind: PromoKind, value: number, list: number): number {
  if (!Number.isFinite(value) || !Number.isFinite(list) || list <= 0) return 0;
  const listC = cents(list);
  let off: number;
  if (kind === 'pct') off = Math.round(listC * Math.min(Math.max(value, 0), 100) / 100);
  else if (kind === 'fixed') off = cents(value);
  else off = listC - cents(value);
  return Math.min(listC, Math.max(0, off)) / 100;
}

export function promoPrice(kind: PromoKind, value: number, list: number): number {
  return (cents(list) - cents(promoDiscount(kind, value, list))) / 100;
}

export const formatAzn = (value: number, language = 'az'): string =>
  `${new Intl.NumberFormat(language === 'az' ? 'az-Latn-AZ' : language, { minimumFractionDigits: 2, maximumFractionDigits: 2 }).format(value)} ₼`;

/** Promo code from a QR link (/tool/supermama?promo=CODE); empty when absent or malformed. */
export function promoFromUrl(search = typeof window === 'undefined' ? '' : window.location.search): string {
  const code = new URLSearchParams(search).get('promo')?.trim().toUpperCase() ?? '';
  return /^[A-Z0-9][A-Z0-9-]{2,31}$/.test(code) ? code : '';
}
