// Typed calls to the Supermama RPCs and functions. Takes the client as a parameter so the app (main client) and the
// super.anacan.az CRM (its own client and session) share one implementation. The database decides everything
// (flags, staff roles, prices); these wrappers only shape the answers.
import { parseSupermamaFlags, type SupermamaFlags } from './flags';

export interface SmClient {
  rpc: unknown;
  functions: { invoke: (name: string, options: { body?: unknown; method?: 'GET' | 'POST' }) => Promise<{ data: unknown; error: unknown }> };
}

export class SmError extends Error {
  constructor(readonly code: string) { super(code); this.name = 'SmError'; }
}

/** Stable code of a database refusal (SM_FEATURE_OFF, SM_RATE_LIMIT, ADMIN_ONLY, ...). */
export function smCode(message: unknown): string {
  const match = typeof message === 'string' ? /\b(SM_[A-Z_]+|ADMIN_ONLY)\b/.exec(message) : null;
  return match ? match[1] : 'SM_UNAVAILABLE';
}

type RpcFn = (name: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: { message?: string } | null }>;

/** Calls that can queue a Supermama notification in the database (20261213170000_supermama_notify.sql): an answer,
 *  a waitlist place, a cancelled class, a new request. After one succeeds, the queued pushes are sent right away. */
export const SM_NOTIFY_RPCS: ReadonlySet<string> = new Set([
  'supermama_request_v1', 'supermama_booking_cancel_v1', 'supermama_crm_question_answer_v1', 'supermama_crm_booking_save_v1',
  'supermama_crm_class_save_v1', 'supermama_crm_class_delete_v1',
]);

/** Fire and forget: the 15-minute server timer sends anything this misses. Never throws. */
export function smFlushNotifications(client: SmClient): void {
  try {
    void client.functions.invoke('supermama-crm', { body: { action: 'notify_flush' } }).then(undefined, () => undefined);
  } catch { /* offline or no session */ }
}

export async function smRpc<T>(client: SmClient, name: string, args?: Record<string, unknown>): Promise<T> {
  const rpc = (client.rpc as RpcFn).bind(client);
  const { data, error } = await rpc(name, args);
  if (error) throw new SmError(smCode(error.message));
  if (SM_NOTIFY_RPCS.has(name)) smFlushNotifications(client);
  return data as T;
}

/** Calls an edge function and returns its JSON, or throws SmError with the function's `error` code. */
export async function smInvoke<T>(client: SmClient, name: string, body: Record<string, unknown>): Promise<T> {
  const { data, error } = await client.functions.invoke(name, { body });
  if (!error) return data as T;
  let code = 'SM_UNAVAILABLE';
  const context = (error as { context?: unknown }).context;
  if (context instanceof Response) {
    try { const parsed = await context.clone().json() as { error?: unknown }; if (typeof parsed.error === 'string') code = parsed.error; } catch { /* not JSON */ }
  }
  throw new SmError(code);
}

export type SmLanguage = 'az' | 'ru' | 'en';
/** Server copy exists in az, ru and en; other app languages read English. */
export const smLanguage = (language: string): SmLanguage => (language === 'az' || language === 'ru' ? language : 'en');

export const CONTACT_CONSENT = 'supermama-contact-v1';
export const QUESTION_CONSENT = 'supermama-question-v1';

export interface SmService { id: string; slug: string; title: string; body: string; image_key: string | null; image_url: string | null; price: number | null; duration_min: number | null; bookable: boolean }
export interface SmExpert { id: string; name: string; role: string; bio: string; photo_url: string | null; answers_questions: boolean }
export interface SmCourse {
  id: string; title: string; body: string; cover_url: string | null; cover_key: string | null; price: number; compare_at: number | null;
  currency: string; lessons: number; free_lessons: number; duration_sec: number; owned: boolean; completed?: number;
  medical_reviewer: string | null; medical_reviewed_at: string | null;
}
export interface SmBanner { id: string; title: string; subtitle: string; cta: string; image_url: string | null; target: 'hub' | 'course' | 'schedule'; course_id: string | null }
export interface SmCatalog {
  enabled: boolean; flags?: SupermamaFlags;
  partner?: { name: string; phone: string | null; whatsapp: string | null; address: string | null; instagram: string | null; working_hours: Record<string, string> };
  services?: SmService[]; experts?: SmExpert[]; courses?: SmCourse[]; banner?: SmBanner | null;
}
export interface SmClass {
  id: string; title: string; service_id: string | null; expert_id: string | null; expert: string | null; starts_at: string; duration_min: number;
  location: 'studio' | 'online'; price: number | null; capacity: number; free: number; my_booking: { id: string; status: 'booked' | 'waitlist' } | null;
}
export interface SmLesson {
  id: string; title: string; body: string; position: number; duration_sec: number | null; has_video: boolean; free_preview: boolean;
  playable: boolean; progress: { position_sec: number; completed: boolean } | null;
}
export interface SmCourseDetail extends SmCourse {
  purchase: boolean; promo_codes: boolean; expert: { id: string; name: string; role: string; photo_url: string | null } | null; lesson_list: SmLesson[];
}
export interface SmQuote { course_id: string; list: number; compare_at: number | null; discount: number; amount: number; currency: string; promo_code: string | null; promo_error: string | null }
export interface SmQuestion { id: string; question: string; answer: string | null; status: 'open' | 'answered' | 'declined'; expert: string | null; created_at: string; answered_at: string | null }
export interface SmActivity {
  requests: Array<{ id: string; service_id: string | null; stage: string; created_at: string }>;
  bookings: Array<{ id: string; status: string; class_id: string; title: string; starts_at: string; location: string; class_status: string }>;
}
export interface SmRequestInput {
  name: string; phone: string; service_id?: string | null; contact_pref?: 'call' | 'whatsapp'; preferred_time?: 'morning' | 'afternoon' | 'evening' | 'any' | null;
  message?: string; stage_note?: string; share_stage?: boolean;
}

export function createSupermamaApi(client: SmClient) {
  return {
    flags: async (): Promise<SupermamaFlags> => parseSupermamaFlags(await smRpc<unknown>(client, 'supermama_flags_v1')),
    catalog: (language: string) => smRpc<SmCatalog>(client, 'supermama_catalog_v1', { p_language: smLanguage(language) }),
    schedule: (days = 14) => smRpc<SmClass[]>(client, 'supermama_schedule_v1', { p_days: days }),
    book: (classId: string, name: string, phone: string) =>
      smRpc<{ id: string; status: 'booked' | 'waitlist'; already: boolean }>(client, 'supermama_book_v1',
        { p_class: classId, p_name: name, p_phone: phone, p_consent: CONTACT_CONSENT }),
    cancelBooking: (bookingId: string) => smRpc<void>(client, 'supermama_booking_cancel_v1', { p_booking: bookingId }),
    request: (input: SmRequestInput) => smRpc<{ id: string }>(client, 'supermama_request_v1', { p: { ...input, consent: CONTACT_CONSENT } }),
    activity: () => smRpc<SmActivity>(client, 'supermama_my_activity_v1'),
    course: (courseId: string, language: string) =>
      smRpc<SmCourseDetail>(client, 'supermama_course_v1', { p_course: courseId, p_language: smLanguage(language) }),
    myCourses: (language: string) => smRpc<SmCourse[]>(client, 'supermama_my_courses_v1', { p_language: smLanguage(language) }),
    quote: (courseId: string, promo?: string | null) => smRpc<SmQuote>(client, 'supermama_quote_v1', { p_course: courseId, p_promo: promo || null }),
    saveProgress: (lessonId: string, position: number, completed = false) =>
      smRpc<void>(client, 'supermama_progress_save_v1', { p_lesson: lessonId, p_position: Math.max(0, Math.floor(position)), p_completed: completed }),
    ask: (expertId: string | null, question: string) =>
      smRpc<{ id: string }>(client, 'supermama_ask_v1', { p_expert: expertId, p_question: question, p_consent: QUESTION_CONSENT }),
    myQuestions: () => smRpc<SmQuestion[]>(client, 'supermama_my_questions_v1'),
    staffLabels: (userIds: string[]) => smRpc<string[]>(client, 'supermama_staff_labels_v1', { p_users: userIds }),
    videoUrl: (lessonId: string) => smInvoke<{ url: string; expires_at: string; mime: string | null }>(client, 'supermama-video', { lesson_id: lessonId }),
    epointStart: (courseId: string, promo: string | null, language: string, platform: 'web' | 'ios' | 'android' = 'web') =>
      smInvoke<{ checkout_url?: string; free?: boolean; order_id: string; amount?: number }>(client, 'supermama-pay',
        { action: 'epoint_start', course_id: courseId, promo, language, platform }),
    epointReady: async (): Promise<boolean> => {
      try {
        const { data, error } = await client.functions.invoke('supermama-pay', { method: 'GET' });
        return !error && (data as { epoint?: unknown } | null)?.epoint === true;
      } catch { return false; }
    },
    orderStatus: (orderId: string) => smInvoke<{ status: string; course_id: string; amount: number }>(client, 'supermama-pay', { action: 'order_status', order_id: orderId }),
  };
}
export type SupermamaApi = ReturnType<typeof createSupermamaApi>;
