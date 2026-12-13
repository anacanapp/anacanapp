// ============================================================
// personal-data.ts: single inventory of per-user rows and files, used by
// delete-user-account (erasure, GDPR art. 17) and export-my-data (access and
// portability, art. 15/20). Keep docs/privacy/GDPR.md in sync when editing.
//
// Pure data, no Deno APIs (the frontend test suite imports it).
// ============================================================

export interface PersonalTable {
  table: string;
  /** Columns that hold the data subject's auth user ID. */
  columns: string[];
  /** Included in export-my-data. */
  exported: boolean;
  /** Deleted by delete-user-account. */
  erased: boolean;
}

const t = (table: string, columns: string[] = ['user_id'], exported = true, erased = true): PersonalTable =>
  ({ table, columns, exported, erased });

/**
 * Order matters for erasure: dependent rows (likes, comments, reactions) come
 * before the rows they point to, and profiles/user_roles come last.
 */
export const PERSONAL_DATA_TABLES: PersonalTable[] = [
  // Health: cycle, pregnancy, baby, wellbeing
  t('cycle_history'), t('flow_daily_logs'), t('period_day_logs'), t('flow_reminders'),
  t('daily_logs'), t('daily_summaries', ['user_id', 'partner_user_id']), t('mood_checkins'), t('epds_assessments'),
  t('kick_sessions'), t('contractions'), t('fetal_growth_scans'), t('weight_entries'),
  t('blood_sugar_logs'), t('blood_pressure_logs'), t('appointments'),
  t('baby_logs'), t('baby_growth'), t('baby_milestones'), t('child_vaccinations'), t('user_teething_logs'),
  t('cry_analyses'), t('poop_analyses'), t('noise_measurements'), t('play_activity_logs'),
  t('vitamin_intake_logs'), t('user_vitamin_schedules'), t('meal_logs'), t('exercise_logs'),
  t('user_children'), t('hospital_bag_items'), t('favorite_names'), t('name_votes'),
  // Photos and generated content (files are removed via USER_STORAGE_PREFIXES)
  t('baby_photos'), t('pregnancy_album_photos'), t('fairy_tales'), t('horoscope_readings'),
  t('weather_clothing_logs'), t('ai_chat_messages'),
  // Community and messaging
  t('chat_message_reactions'), t('story_likes'), t('story_views'), t('story_replies'),
  t('post_likes'), t('comment_likes'), t('post_comments'),
  t('community_post_bookmarks'), t('community_post_reads'), t('post_reports', ['reporter_id']),
  t('community_stories'), t('community_posts'), t('community_follows', ['follower_id', 'following_id']),
  t('group_messages', ['sender_id']), t('group_chat_access'), t('group_memberships'),
  t('direct_messages', ['sender_id', 'receiver_id']), t('partner_messages', ['sender_id', 'receiver_id']),
  t('sos_alerts', ['sender_id', 'receiver_id']),
  t('marketplace_messages', ['sender_id', 'receiver_id']), t('marketplace_listings'),
  t('blog_comment_likes'), t('blog_comments'), t('blog_post_likes'), t('blog_post_saves'),
  t('place_reviews'), t('place_verifications'), t('healthcare_provider_reviews'),
  t('public_profile_cards'),
  // Partner features
  t('partner_sharing_settings'), t('partner_missions'), t('partner_surprises'), t('partner_redemptions'),
  t('shopping_items'),
  // App usage, notifications, support
  t('notifications'), t('notification_send_log'), t('admin_notification_deliveries'),
  t('communication_push_claims', ['target_user_id']), t('device_tokens', ['user_id'], false),
  t('analytics_events'), t('banner_impressions'), t('community_ad_deliveries'), t('ad_delivery_receipts', ['actor_id']),
  t('crash_reports'), t('app_rating_prompts'), t('usage_tracking'),
  t('game_scores'), t('game_score_receipts'), t('user_achievements'), t('user_badges'), t('user_play_inventory'),
  t('support_ticket_replies'), t('support_tickets'),
  t('referral_codes'), t('referrals', ['referrer_user_id', 'referred_user_id']),
  t('saved_affiliate_products'), t('cart_items'), t('cake_orders'),
  t('user_preferences'),
  // Exported, but kept on erasure (legal obligation / fraud and abuse prevention).
  t('subscriptions', ['user_id'], true, false),
  t('subscription_cancellations', ['user_id'], true, false),
  t('payment_transactions', ['user_id'], true, false),
  t('orders', ['user_id'], true, false),
  t('album_orders', ['user_id'], true, false),
  t('coupon_usage', ['user_id'], true, false),
  t('moderator_appeals', ['user_id'], true, false),
  // Daily activity marker (retention cohorts): user id + date only.
  t('user_activity_days'),
  // Supermama partner (docs/SUPERMAMA.md): bookings before the requests they point to; orders kept for accounting.
  t('supermama_bookings'), t('supermama_leads'), t('supermama_questions'),
  t('supermama_lesson_progress'), t('supermama_course_access'), t('supermama_staff'), t('supermama_notify_outbox'),
  t('supermama_orders', ['user_id'], true, false),
  // Last
  t('user_roles', ['user_id'], false), t('profiles'),
];

/**
 * Deliberately NOT erased here:
 * - customerio_sync_queue / customerio_audience_facts: the queue carries the
 *   "User Deleted" command to Customer.io after the profile row is removed.
 * - moderator_actions / moderator_warnings / moderator_restrictions /
 *   moderator_ip_observations / user_blocks: abuse prevention records.
 * - ad_brand_* : business (brand portal) accounts, handled separately.
 * Rows that reference auth.users with ON DELETE CASCADE also go when the auth
 * account is deleted.
 */
export const RETAINED_ON_ERASURE = [
  'customerio_sync_queue', 'customerio_audience_facts', 'moderator_actions', 'moderator_warnings',
  'moderator_restrictions', 'moderator_ip_observations', 'user_blocks', 'ad_brand_members', 'ad_brand_audit',
];

export const PERSONAL_DATA_DELETIONS = PERSONAL_DATA_TABLES
  .filter((entry) => entry.erased)
  .flatMap((entry) => entry.columns.map((column) => ({ table: entry.table, column })));

/** Storage folders the app writes as `<userId>/...` (or under a per-user folder). */
export const USER_STORAGE_PREFIXES = (userId: string) => [
  { bucket: 'baby-photos', prefix: userId },
  { bucket: 'baby-album', prefix: userId },
  { bucket: 'pregnancy-album', prefix: userId },
  { bucket: 'chat-media', prefix: userId },
  { bucket: 'conversation-media', prefix: userId },
  { bucket: 'community-media', prefix: userId },
  { bucket: 'assets', prefix: `album-proofs/${userId}` },
];
