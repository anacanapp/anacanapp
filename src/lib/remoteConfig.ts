/**
 * Feature flags and A/B experiments on Firebase Remote Config.
 *
 * - Every flag has a typed default here. The app works with the defaults when Remote
 *   Config is unreachable, on web, or before the first fetch: a missing or malformed
 *   remote value never changes behaviour.
 * - Native only (iOS/Android). Firebase A/B Testing assigns the variant through Remote
 *   Config, so experiments are created in the Firebase console, not in code.
 *   Setup and rules: docs/EXPERIMENTS.md.
 * - Values are read once per launch (activated at start-up) so a screen never changes
 *   variant while it is open.
 * - Flags only switch presentation (order, default plan, which steps are shown). Prices,
 *   entitlements, medical content and safety copy are never controlled from here.
 */
import { useSyncExternalStore } from 'react';
import { Capacitor } from '@capacitor/core';

export const FLAG_DEFAULTS = {
  /** Plan pre-selected on the paywall. */
  paywall_default_plan: 'yearly' as 'yearly' | 'monthly',
  /** Paywall experiment name reported with exposures ("control" = no experiment). */
  paywall_variant: 'control',
  /** "short" hides the separate Premium features step in onboarding (results → paywall). */
  onboarding_variant: 'control' as 'control' | 'short',
};
export type FlagKey = keyof typeof FLAG_DEFAULTS;
export type Flags = { [K in FlagKey]: (typeof FLAG_DEFAULTS)[K] };

/** Allowed values per flag. Anything else from the server falls back to the default. */
const ALLOWED: { [K in FlagKey]: (value: string) => boolean } = {
  paywall_default_plan: v => v === 'yearly' || v === 'monthly',
  paywall_variant: v => /^[a-z0-9_]{1,40}$/.test(v),
  onboarding_variant: v => v === 'control' || v === 'short',
};

const FETCH_TIMEOUT_S = 5;
// Firebase recommends ≥ 12 h in production; the throttled fetch is cheap after the first one.
const MIN_FETCH_INTERVAL_S = 12 * 60 * 60;

let flags: Flags = { ...FLAG_DEFAULTS };
let started: Promise<void> | null = null;
const listeners = new Set<() => void>();
const exposed = new Set<string>();

export function sanitizeFlag<K extends FlagKey>(key: K, raw: string | null | undefined): Flags[K] {
  if (typeof raw === 'string' && raw !== '' && ALLOWED[key](raw)) return raw as Flags[K];
  return FLAG_DEFAULTS[key];
}

export function getFlag<K extends FlagKey>(key: K): Flags[K] { return flags[key]; }
export function getFlags(): Flags { return flags; }

function subscribe(listener: () => void) { listeners.add(listener); return () => { listeners.delete(listener); }; }
export function useFlag<K extends FlagKey>(key: K): Flags[K] {
  return useSyncExternalStore(subscribe, () => flags[key], () => FLAG_DEFAULTS[key]);
}

/**
 * Activates the last fetched values and fetches new ones for the next launch.
 * Never throws; safe to call more than once.
 */
export function initRemoteConfig(): Promise<void> {
  if (started) return started;
  started = (async () => {
    let isNative = false;
    try { isNative = Capacitor.isNativePlatform(); } catch { /* web */ }
    if (!isNative) return;
    try {
      const { FirebaseRemoteConfig } = await import('@capacitor-firebase/remote-config');
      await FirebaseRemoteConfig.setSettings({ fetchTimeoutInSeconds: FETCH_TIMEOUT_S, minimumFetchIntervalInSeconds: MIN_FETCH_INTERVAL_S });
      await FirebaseRemoteConfig.setDefaults({ defaults: { ...FLAG_DEFAULTS } });
      // Values fetched on the previous launch: applied now, before any screen reads them.
      await FirebaseRemoteConfig.activate().catch(() => {});
      await readAll(FirebaseRemoteConfig);
      // New values are fetched in the background and used from the next launch.
      void FirebaseRemoteConfig.fetchConfig({ minimumFetchIntervalInSeconds: MIN_FETCH_INTERVAL_S }).catch(() => {});
    } catch { /* keep defaults */ }
  })();
  return started;
}

async function readAll(rc: { getString(o: { key: string }): Promise<{ value: string }> }) {
  const next = { ...FLAG_DEFAULTS } as Flags;
  for (const key of Object.keys(FLAG_DEFAULTS) as FlagKey[]) {
    try {
      const { value } = await rc.getString({ key });
      (next as Record<FlagKey, string>)[key] = sanitizeFlag(key, value);
    } catch { /* default */ }
  }
  flags = next;
  listeners.forEach(listener => { try { listener(); } catch { /* ignore */ } });
}

/**
 * Logs one exposure per launch per flag when a user actually sees the variant
 * (Mixpanel / internal stats). Firebase A/B Testing counts its own exposures.
 */
export function trackExposure(key: FlagKey, surface: string): void {
  if (exposed.has(key)) return;
  exposed.add(key);
  const value = String(flags[key]);
  void import('@/lib/analytics')
    .then(m => m.logEvent('experiment_exposure', { flag: key, variant: value, surface }))
    .catch(() => {});
}

/** Test hook. */
export function __resetRemoteConfigForTests(next: Partial<Flags> = {}) {
  flags = { ...FLAG_DEFAULTS, ...next };
  started = null;
  exposed.clear();
  listeners.clear();
}
