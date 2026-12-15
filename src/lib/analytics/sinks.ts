/**
 * The existing analytics destinations, unchanged in behaviour, behind one signature so track.ts can fan out.
 * Consent is checked in track.ts before a sink is called (Meta/TikTok also re-check it themselves).
 * Third-party SDK modules stay behind dynamic imports so they never enter the app's entry chunk.
 */
import { Capacitor } from '@capacitor/core';
import { supabase } from '@/integrations/supabase/client';
import { EVENT_CATALOG, isCatalogEvent, type Sink } from './events';
import { initWebAnalytics } from './firebase-web';

export type AnalyticsValue = string | number | boolean | undefined;
export type AnalyticsParams = Record<string, AnalyticsValue>;
/** Extra data a sink needs that is not an event property (never sent as a property). */
export interface TrackContext {
  /** Customer.io de-duplicates community posts per account + backend + operation. */
  customerio?: { userId: string; backend: string; operationId: string };
}
export type SinkFn = (name: string, params: AnalyticsParams | undefined, context: TrackContext | undefined) => void | Promise<void>;

/** analytics_events.event_category for events that are not in the catalog (kept from the previous analytics.ts). */
export const LEGACY_EVENT_CATEGORIES: Record<string, string> = {
  login: 'auth', sign_up: 'auth',
  tool_opened: 'tools', tool_used: 'tools',
  blog_read: 'content', blog_liked: 'content', blog_saved: 'content',
  community_post_created: 'community', community_post_liked: 'community',
  ai_chat_started: 'ai', ai_chat_message: 'ai',
  premium_subscribed: 'premium', premium_cancelled: 'premium',
  premium_trial_started: 'premium', purchase: 'premium',
  premium_paywall_shown: 'premium', premium_paywall_clicked: 'premium',
  water_logged: 'health', symptom_logged: 'health', weight_logged: 'health',
  kick_counted: 'health', contraction_timed: 'health', meal_logged: 'health',
  exercise_completed: 'health', mood_logged: 'health', baby_growth_logged: 'health',
  baby_photo_generated: 'tools', cry_analyzed: 'tools', poop_analyzed: 'tools',
  fairy_tale_generated: 'tools', breathing_exercise_done: 'tools',
  white_noise_played: 'tools', horoscope_viewed: 'tools',
  recipe_viewed: 'content', name_searched: 'tools',
  place_viewed: 'content', product_viewed: 'content',
  books_store_viewed: 'commerce', book_viewed: 'commerce', book_added_to_cart: 'commerce', book_removed_from_cart: 'commerce', books_collection_added: 'commerce', books_checkout_started: 'commerce', books_checkout_unavailable: 'commerce', books_purchase_confirmed: 'commerce', book_downloaded: 'commerce', books_reco_clicked: 'commerce', book_preview_opened: 'commerce',
  qc_wallet_view: 'commerce', qc_redeem_toggle: 'commerce', qc_redeem_commit: 'commerce', qc_premium_redeem: 'commerce',
  recap_opened: 'recap', recap_completed: 'recap', recap_exported: 'recap', recap_shared: 'recap',
  shopping_item_added: 'tools', appointment_created: 'tools',
  partner_linked: 'social',
  screen_view: 'navigation', page_view: 'navigation',
  notification_received: 'notification', notification_clicked: 'notification',
};

export const eventCategory = (name: string): string =>
  isCatalogEvent(name) ? EVENT_CATALOG[name].category : LEGACY_EVENT_CATEGORIES[name] || 'general';

/** Internal analytics_events row (consent-gated product analytics; not the retention source of truth). */
const internalSink: SinkFn = async (name, params) => {
  try {
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return;
    const { data: profile } = await supabase
      .from('profiles')
      .select('life_stage, is_premium')
      .eq('user_id', user.id)
      .single();
    await supabase.from('analytics_events').insert({
      user_id: user.id,
      event_name: name,
      event_category: eventCategory(name),
      event_data: params || {},
      platform: Capacitor.isNativePlatform() ? Capacitor.getPlatform() : 'web',
      life_stage: profile?.life_stage || null,
      is_premium: profile?.is_premium || false,
    });
  } catch {
    // Silent fail - analytics should never break the app
  }
};

const firebaseSink: SinkFn = async (name, params) => {
  if (Capacitor.isNativePlatform()) {
    const { FirebaseAnalytics } = await import('@capacitor-firebase/analytics');
    await FirebaseAnalytics.logEvent({ name, params: (params as Record<string, string | number | boolean>) || {} });
  } else {
    const webAnalytics = await initWebAnalytics();
    if (webAnalytics) webAnalytics.logEvent(webAnalytics.analytics, name, params);
  }
};

// Mixpanel is currently a no-op (src/lib/mixpanel.ts); kept so re-enabling it needs no call-site change.
const mixpanelSink: SinkFn = (name, params) => {
  import('@/lib/mixpanel').then(({ trackMixpanelEvent }) => trackMixpanelEvent(name, params as Record<string, string | number | boolean>)).catch(() => {});
};

const metaSink: SinkFn = (name, params) => {
  import('@/lib/facebook-events').then(({ logFacebookEvent }) => { void logFacebookEvent(name, params as Record<string, string | number | boolean>); }).catch(() => {});
};

const tiktokSink: SinkFn = (name, params) => {
  import('@/lib/tiktok-events').then(({ logTikTokEvent }) => { void logTikTokEvent(name, params as Record<string, unknown>); }).catch(() => {});
};

/** Customer.io receives a fixed behavioural event only (no properties from the call site). */
const customerioSink: SinkFn = (name, _params, context) => {
  const target = context?.customerio;
  if (name !== 'community_post_created' || !target?.userId || !target.backend || !target.operationId) return;
  import('@/lib/customerio').then(({ customerIo }) => customerIo.postCreated(target.userId, target.backend, target.operationId)).catch(() => {});
};

export const DEFAULT_SINKS: Record<Sink, SinkFn> = {
  firebase: firebaseSink, internal: internalSink, mixpanel: mixpanelSink,
  meta: metaSink, tiktok: tiktokSink, customerio: customerioSink,
};
