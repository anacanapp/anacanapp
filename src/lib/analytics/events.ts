/**
 * Typed analytics event catalog: the single list of the app's core product events, their properties and the
 * sinks that receive them. `track()` (./track.ts) only accepts these names with exactly these properties.
 *
 * Privacy rules (see docs/analytics/EVENTS.md):
 *  - No personal data in properties: no names, e-mails, free text, search queries or health values
 *    (weights, moods, symptoms, dates). Only enums, ids of app content, counts and prices.
 *  - Health-related usage events (cycle_logged, pregnancy_tracker_viewed, baby_log_added) go to the
 *    analytics sinks only (Firebase / internal / Mixpanel), never to the ad sinks (Meta / TikTok).
 *  - Every sink is gated by consent in track.ts; this file only declares where an event may go.
 */
import type { OnboardingOutcome, OnboardingStage, OnboardingStep } from '@/lib/onboarding-model';

/** Where an event can be delivered. */
export type Sink = 'firebase' | 'internal' | 'mixpanel' | 'meta' | 'tiktok' | 'customerio';
export const ALL_SINKS: readonly Sink[] = ['firebase', 'internal', 'mixpanel', 'meta', 'tiktok', 'customerio'];

/**
 * Consent each sink needs (src/lib/privacyConsent.ts):
 *  - analytics:   Firebase Analytics, the internal analytics_events table, Mixpanel (currently a no-op)
 *  - attribution: Meta App Events, TikTok Business SDK
 *  - own:         Customer.io checks its own server-side consent (user_preferences.privacy_share_analytics)
 *                 and only tracks an identified, consenting user (src/lib/customerio-tracking.ts).
 */
export const SINK_CONSENT: Record<Sink, 'analytics' | 'attribution' | 'own'> = {
  firebase: 'analytics', internal: 'analytics', mixpanel: 'analytics',
  meta: 'attribution', tiktok: 'attribution', customerio: 'own',
};

export type AuthMethod = 'email' | 'google' | 'apple';
export type FailureReason = 'cancelled' | 'pending' | 'activation_pending' | 'error';
export type BabyLogType = 'feeding' | 'sleep' | 'diaper';

/** Properties of each catalog event. Values are flat primitives (Firebase / Meta / TikTok accept no nesting). */
export interface EventPropsMap {
  app_opened: { trigger: 'launch' | 'resume' };
  sign_up: { method: AuthMethod };
  login: { method: AuthMethod };
  onboarding_step_viewed: { step: OnboardingStep; step_index: number; step_count: number; stage?: OnboardingStage };
  onboarding_completed: { outcome: OnboardingOutcome; stage?: OnboardingStage };
  premium_paywall_shown: { source: string };
  premium_paywall_clicked: { source: string; plan: string };
  purchase_started: { source: string; plan: string };
  premium_trial_started: { plan: string; price?: number; currency?: string };
  premium_subscribed: { plan: string; price?: number; currency?: string };
  purchase: { value: number; currency: string; item_id: string; transaction_id: string };
  purchase_failed: { plan: string; reason: FailureReason };
  cycle_logged: { kind: 'period' | 'daily_log'; days: number };
  pregnancy_tracker_viewed: { trimester: 1 | 2 | 3 };
  baby_log_added: { log_type: BabyLogType; queued: boolean };
  ai_chat_message: { chat_type: string; has_image: boolean };
  community_post_created: { in_group: boolean; has_media: boolean };
}
export type CatalogEvent = keyof EventPropsMap;

export type FunnelStage = 'acquisition' | 'activation' | 'monetization' | 'engagement';
export interface EventDefinition {
  /** When the event fires (copied into docs/analytics/EVENTS.md). */
  fires: string;
  /** analytics_events.event_category for the internal sink. */
  category: string;
  funnel: FunnelStage;
  sinks: readonly Sink[];
}

const ANALYTICS: readonly Sink[] = ['firebase', 'internal', 'mixpanel'];
const WITH_ADS: readonly Sink[] = [...ANALYTICS, 'meta', 'tiktok'];

export const EVENT_CATALOG: { readonly [E in CatalogEvent]: EventDefinition } = {
  app_opened: { fires: 'App launch with a signed-in user, and each return to the foreground (at most once per 30 min).', category: 'session', funnel: 'engagement', sinks: ANALYTICS },
  sign_up: { fires: 'E-mail sign-up request accepted by the auth server.', category: 'auth', funnel: 'acquisition', sinks: WITH_ADS },
  login: { fires: 'Successful e-mail, Google or Apple sign-in (social sign-ins include first-time accounts).', category: 'auth', funnel: 'acquisition', sinks: WITH_ADS },
  onboarding_step_viewed: { fires: 'An onboarding step becomes visible (once per step per mount).', category: 'onboarding', funnel: 'activation', sinks: ANALYTICS },
  onboarding_completed: { fires: 'Server confirmed onboarding completion (free, purchased, restored or existing Premium).', category: 'onboarding', funnel: 'activation', sinks: ANALYTICS },
  premium_paywall_shown: { fires: 'Premium paywall opened (modal or onboarding paywall).', category: 'premium', funnel: 'monetization', sinks: [...ANALYTICS, 'meta'] },
  premium_paywall_clicked: { fires: 'Buy button tapped on a paywall.', category: 'premium', funnel: 'monetization', sinks: WITH_ADS },
  purchase_started: { fires: 'Store purchase sheet requested after the buy tap.', category: 'premium', funnel: 'monetization', sinks: ANALYTICS },
  premium_trial_started: { fires: 'Store purchase confirmed by the server and the entitlement is a trial.', category: 'premium', funnel: 'monetization', sinks: WITH_ADS },
  premium_subscribed: { fires: 'Store purchase confirmed by the server (paid period).', category: 'premium', funnel: 'monetization', sinks: WITH_ADS },
  purchase: { fires: 'Paired with premium_subscribed when a price is known (GA4 revenue event).', category: 'premium', funnel: 'monetization', sinks: [...ANALYTICS, 'meta'] },
  purchase_failed: { fires: 'Store purchase did not complete: cancelled, pending, activation pending or error.', category: 'premium', funnel: 'monetization', sinks: ANALYTICS },
  cycle_logged: { fires: 'Period days or a cycle daily log saved on the server.', category: 'health', funnel: 'engagement', sinks: ANALYTICS },
  pregnancy_tracker_viewed: { fires: 'Pregnancy home (day/week tracker) shown.', category: 'health', funnel: 'engagement', sinks: ANALYTICS },
  baby_log_added: { fires: 'Feeding, sleep or diaper entry saved or queued offline.', category: 'health', funnel: 'engagement', sinks: ANALYTICS },
  ai_chat_message: { fires: 'User sends a message to Anacan AI (after the free-limit check).', category: 'ai', funnel: 'engagement', sinks: [...ANALYTICS, 'meta'] },
  community_post_created: { fires: 'Community post accepted by the moderation RPC.', category: 'community', funnel: 'engagement', sinks: [...ANALYTICS, 'meta', 'customerio'] },
};

export const CATALOG_EVENTS = Object.keys(EVENT_CATALOG) as CatalogEvent[];
export const isCatalogEvent = (name: string): name is CatalogEvent => Object.prototype.hasOwnProperty.call(EVENT_CATALOG, name);

/** Sinks for events outside the catalog (legacy analytics.logEvent call sites): the same fan-out as before the
 * catalog existed. Meta and TikTok still drop every event their own maps do not list. */
export const LEGACY_SINKS: readonly Sink[] = ['firebase', 'internal', 'mixpanel', 'meta', 'tiktok'];

export const sinksFor = (name: string): readonly Sink[] => isCatalogEvent(name) ? EVENT_CATALOG[name].sinks : LEGACY_SINKS;

/** Firebase rules: 1-40 chars, letter first, letters/digits/underscore, no reserved prefixes. */
export const FIREBASE_EVENT_NAME = /^[A-Za-z][A-Za-z0-9_]{0,39}$/;
export const FIREBASE_RESERVED_PREFIXES = ['firebase_', 'google_', 'ga_'];
