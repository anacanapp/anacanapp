/**
 * Legacy analytics helpers. Every helper here delegates to the unified event layer in src/lib/analytics/
 * (typed catalog in events.ts, consent-aware fan-out in track.ts). New code should call `track()` from
 * '@/lib/analytics/track' with a catalog event; see docs/analytics/EVENTS.md.
 */

import { Capacitor } from '@capacitor/core';
import { isAnalyticsAllowed } from './privacyConsent';
import { initWebAnalytics } from './analytics/firebase-web';
import { dispatchAnalyticsEvent } from './analytics/track';
import type { CatalogEvent } from './analytics/events';
import type { AnalyticsParams } from './analytics/sinks';

export type { AnalyticsParams } from './analytics/sinks';

// Analytics events types
export type AnalyticsEvent = 
  | 'page_view'
  | 'screen_view'
  | 'login'
  | 'sign_up'
  | 'tool_opened'
  | 'tool_used'
  | 'blog_read'
  | 'blog_liked'
  | 'blog_saved'
  | 'community_post_created'
  | 'community_post_liked'
  | 'ai_chat_started'
  | 'ai_chat_message'
  | 'partner_linked'
  | 'premium_subscribed'
  | 'premium_trial_started'
  | 'purchase'
  | 'premium_cancelled'
  | 'premium_paywall_shown'
  | 'premium_paywall_clicked'
  | 'notification_received'
  | 'notification_clicked'
  | 'water_logged'
  | 'symptom_logged'
  | 'weight_logged'
  | 'kick_counted'
  | 'contraction_timed'
  | 'meal_logged'
  | 'exercise_completed'
  | 'baby_photo_generated'
  | 'shopping_item_added'
  | 'appointment_created'
  | 'mood_logged'
  | 'cry_analyzed'
  | 'poop_analyzed'
  | 'fairy_tale_generated'
  | 'breathing_exercise_done'
  | 'white_noise_played'
  | 'horoscope_viewed'
  | 'recipe_viewed'
  | 'name_searched'
  | 'baby_growth_logged'
  | 'place_viewed'
  | 'product_viewed'
  | 'books_store_viewed'
  | 'book_viewed'
  | 'book_added_to_cart'
  | 'book_removed_from_cart'
  | 'books_collection_added'
  | 'books_checkout_started'
  | 'books_checkout_unavailable'
  | 'books_purchase_confirmed'
  | 'book_downloaded'
  | 'books_reco_clicked'
  | 'book_preview_opened'
  | 'play_together_opened'
  | 'play_game_viewed'
  | 'play_game_done'
  | 'play_book_clicked'
  | 'kid_exercises_opened'
  | 'kid_exercise_viewed'
  | 'kid_exercise_done'
  | 'qc_wallet_view'
  | 'qc_redeem_toggle'
  | 'qc_redeem_commit'
  | 'qc_premium_redeem'
  | 'recap_opened'
  | 'recap_completed'
  | 'recap_exported'
  | 'recap_shared'
  | 'experiment_exposure'
  | 'custom_event'
  | CatalogEvent;

/**
 * Log an analytics event through the unified layer (same sinks and consent gates as track()).
 * Catalog events get their catalog sinks; any other event keeps the previous fan-out.
 */
export const logEvent = (eventName: AnalyticsEvent, params?: AnalyticsParams): Promise<void> =>
  dispatchAnalyticsEvent(eventName, params);

/**
 * Set user ID for analytics
 */
export const setUserId = async (userId: string | null): Promise<void> => {
  if (userId && !isAnalyticsAllowed()) return;
  try {
    if (Capacitor.isNativePlatform()) {
      const { FirebaseAnalytics } = await import('@capacitor-firebase/analytics');
      await FirebaseAnalytics.setUserId({ userId: userId || '' });
    } else {
      const webAnalytics = await initWebAnalytics();
      if (webAnalytics) {
        webAnalytics.setUserId(webAnalytics.analytics, userId);
      }
    }
  } catch (error) {
    console.warn('Failed to set analytics user ID:', error);
  }
};

/**
 * Set user properties
 */
export const setUserProperties = async (properties: Record<string, string>): Promise<void> => {
  if (!isAnalyticsAllowed()) return;
  try {
    if (Capacitor.isNativePlatform()) {
      const { FirebaseAnalytics } = await import('@capacitor-firebase/analytics');
      for (const [key, value] of Object.entries(properties)) {
        await FirebaseAnalytics.setUserProperty({ key, value });
      }
    } else {
      const webAnalytics = await initWebAnalytics();
      if (webAnalytics) {
        webAnalytics.setUserProperties(webAnalytics.analytics, properties);
      }
    }
  } catch (error) {
    console.warn('Failed to set analytics user properties:', error);
  }
};

/**
 * Log screen view
 * Native-də GA4-ün RƏSMİ screen reporting-i üçün setCurrentScreen çağırılır
 * (əvvəllər yalnız custom screen_view eventi gedirdi → GA4 "Screens" hesabatı boş qalırdı).
 * screen_view eventi Mixpanel/internal DB üçün saxlanılır.
 */
export const logScreenView = async (screenName: string, screenClass?: string): Promise<void> => {
  if (!isAnalyticsAllowed()) return;
  void import('./customerio').then(({ customerIo }) => customerIo.screen(screenName, screenClass)).catch(() => {});
  if (Capacitor.isNativePlatform()) {
    try {
      const { FirebaseAnalytics } = await import('@capacitor-firebase/analytics');
      await FirebaseAnalytics.setCurrentScreen({
        screenName,
        screenClassOverride: screenClass || screenName,
      });
    } catch (error) {
      console.warn('setCurrentScreen failed:', error);
    }
  }

  await logEvent('screen_view', {
    screen_name: screenName,
    screen_class: screenClass || screenName,
  });
};

// Convenience methods for common events
export const analytics = {
  logEvent,
  setUserId,
  setUserProperties,
  logScreenView,
  
  // Auth events
  logLogin: (method: string) => logEvent('login', { method }),
  logSignUp: (method: string) => logEvent('sign_up', { method }),
  
  // Tool events
  logToolOpened: (toolId: string, toolName?: string) => logEvent('tool_opened', { tool_id: toolId, tool_name: toolName }),
  /** One 'session' per tool visit with the time spent (seconds, capped at 1 h) — real usage, not just opens. */
  logToolSession: (toolId: string, seconds: number) =>
    logEvent('tool_used', { tool_id: toolId, action: 'session', duration_s: Math.min(3600, Math.max(0, Math.round(seconds))) }),
  logToolUsed: (toolId: string, action: string, itemId?: string) =>
    logEvent('tool_used', itemId ? { tool_id: toolId, action, item_id: itemId } : { tool_id: toolId, action }),
  
  // Blog events
  logBlogRead: (postId: string, category: string) => logEvent('blog_read', { post_id: postId, category }),
  logBlogLiked: (postId: string) => logEvent('blog_liked', { post_id: postId }),
  logBlogSaved: (postId: string) => logEvent('blog_saved', { post_id: postId }),
  
  // Community events
  logPostCreated: (groupId?: string) => logEvent('community_post_created', { group_id: groupId }),
  logPostLiked: (postId: string) => logEvent('community_post_liked', { post_id: postId }),
  
  // AI events
  logAIChatStarted: (chatType: string) => logEvent('ai_chat_started', { chat_type: chatType }),
  logAIChatMessage: (chatType: string) => logEvent('ai_chat_message', { chat_type: chatType }),
  
  // Health tracking events
  logWaterIntake: (glasses: number) => logEvent('water_logged', { glasses }),
  logSymptom: (symptoms: string[]) => logEvent('symptom_logged', { symptom_count: symptoms.length }),
  logWeight: (_weight: number) => logEvent('weight_logged'), // values stay on the device/server, never in analytics
  logKickCount: (_count: number) => logEvent('kick_counted'),
  logContraction: (_durationSec: number) => logEvent('contraction_timed'),
  logMeal: (mealType: string, _calories: number) => logEvent('meal_logged', { meal_type: mealType }),
  logExercise: (exerciseId: string, durationMin: number) => logEvent('exercise_completed', { exercise_id: exerciseId, duration_min: durationMin }),
  logMood: (_moodValue: number) => logEvent('mood_logged'),
  logBabyGrowth: () => logEvent('baby_growth_logged'),
  
  // Feature events
  logBabyPhotoGenerated: (style: string) => logEvent('baby_photo_generated', { style }),
  logShoppingItemAdded: () => logEvent('shopping_item_added'),
  logAppointmentCreated: (type: string) => logEvent('appointment_created', { appointment_type: type }),
  logCryAnalyzed: () => logEvent('cry_analyzed'),
  logPoopAnalyzed: () => logEvent('poop_analyzed'),
  logFairyTaleGenerated: () => logEvent('fairy_tale_generated'),
  logBreathingExercise: (exerciseId: string) => logEvent('breathing_exercise_done', { exercise_id: exerciseId }),
  logWhiteNoisePlayed: (soundId: string) => logEvent('white_noise_played', { sound_id: soundId }),
  logHoroscopeViewed: () => logEvent('horoscope_viewed'),
  logRecipeViewed: (recipeId: string) => logEvent('recipe_viewed', { recipe_id: recipeId }),
  logNameSearched: (_query: string) => logEvent('name_searched'),
  logPlaceViewed: (placeId: string) => logEvent('place_viewed', { place_id: placeId }),
  logProductViewed: (productId: string) => logEvent('product_viewed', { product_id: productId }),
  
  // Premium events
  // price/currency ötürülsə: (1) FB Subscribe _valueToSum alır,
  // (2) GA4 standart 'purchase' eventi də göndərilir (value-based optimization + gəlir hesabatı)
  logPremiumSubscribed: (plan: string, price?: number, currency?: string) => {
    void logEvent('premium_subscribed', { plan, price, currency });
    if (price && price > 0) {
      void logEvent('purchase', {
        value: price,
        currency: currency || 'USD',
        item_id: plan,
        transaction_id: `sub_${Date.now()}`
      });
    }
  },
  logTrialStarted: (plan: string, price?: number, currency?: string) =>
  logEvent('premium_trial_started', { plan, price, currency }),
  logPremiumCancelled: () => logEvent('premium_cancelled'),
  logPaywallShown: (source: string) => logEvent('premium_paywall_shown', { source }),
  logPaywallClicked: (source: string, plan: string) => logEvent('premium_paywall_clicked', { source, plan }),
  logPartnerLinked: () => logEvent('partner_linked'),
};

export default analytics;
