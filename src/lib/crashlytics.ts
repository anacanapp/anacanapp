/**
 * Firebase Crashlytics bridge (native iOS/Android only; a no-op on web).
 *
 * - Native crashes are caught by the SDK itself. JS errors (window errors, unhandled
 *   rejections, React error boundaries) are sent here as non-fatal exceptions with a
 *   parsed JS stack, next to the existing crash_reports table (crashReporter.ts).
 * - Opt-in, same as analytics: collection is disabled in Info.plist / AndroidManifest
 *   and is switched on only when the person allows analytics (privacyConsent.ts).
 *   When consent is withdrawn, unsent reports are deleted.
 * - Only the internal user UUID is attached. Never an email, name, phone or health value.
 */
import { Capacitor } from '@capacitor/core';
import { getPrivacyConsent, subscribePrivacyConsent } from '@/lib/privacyConsent';

export interface JsStackFrame { functionName?: string; fileName?: string; lineNumber?: number }

type CrashlyticsPlugin = typeof import('@capacitor-firebase/crashlytics')['FirebaseCrashlytics'];

let pluginPromise: Promise<CrashlyticsPlugin | null> | null = null;
let enabled = false;
let initialized = false;

const isNative = () => {
  try { return Capacitor.isNativePlatform(); } catch { return false; }
};

function plugin(): Promise<CrashlyticsPlugin | null> {
  if (!isNative()) return Promise.resolve(null);
  if (!pluginPromise) {
    pluginPromise = import('@capacitor-firebase/crashlytics')
      .then(m => m.FirebaseCrashlytics)
      .catch(() => null);
  }
  return pluginPromise;
}

const MAX_FRAMES = 40;
// V8 (Android WebView): "    at fn (https://localhost/assets/index-abc.js:12:345)" or "    at https://…:12:345"
const V8_FRAME = /^\s*at (?:(.+?) \()?(.+?):(\d+):\d+\)?\s*$/;
// JavaScriptCore (iOS WKWebView): "fn@capacitor://localhost/assets/index-abc.js:12:345"
const JSC_FRAME = /^(.*?)@(.+?):(\d+):\d+\s*$/;

/** Turns an Error.stack string into the frame list Crashlytics expects. Unknown lines are skipped. */
export function parseStack(stack: string | undefined | null): JsStackFrame[] {
  if (!stack) return [];
  const frames: JsStackFrame[] = [];
  for (const line of stack.split('\n')) {
    const match = V8_FRAME.exec(line) || JSC_FRAME.exec(line);
    if (!match) continue;
    const [, fn, file, lineNo] = match;
    frames.push({
      functionName: fn && fn.trim() ? fn.trim() : '<anonymous>',
      fileName: stripOrigin(file),
      lineNumber: Number(lineNo),
    });
    if (frames.length >= MAX_FRAMES) break;
  }
  return frames;
}

/** Keeps the bundle path only (drops capacitor://localhost, query strings). */
function stripOrigin(file: string): string {
  return file.replace(/^[a-z-]+:\/\/[^/]+/i, '').replace(/[?#].*$/, '');
}

async function applyConsent(allowed: boolean): Promise<void> {
  const crashlytics = await plugin();
  if (!crashlytics) return;
  try {
    await crashlytics.setEnabled({ enabled: allowed });
    if (!allowed && enabled) await crashlytics.deleteUnsentReports();
    enabled = allowed;
  } catch { /* Crashlytics must never break the app */ }
}

/** Starts consent-driven collection and sets the non-personal custom keys. Safe to call more than once. */
export async function initCrashlytics(meta: { appVersion?: string; locale?: string } = {}): Promise<void> {
  if (initialized || !isNative()) return;
  initialized = true;
  await applyConsent(getPrivacyConsent().analytics);
  subscribePrivacyConsent(() => { void applyConsent(getPrivacyConsent().analytics); });
  const crashlytics = await plugin();
  if (!crashlytics) return;
  try {
    await crashlytics.setCustomKey({ key: 'platform', value: Capacitor.getPlatform(), type: 'string' });
    if (meta.appVersion) await crashlytics.setCustomKey({ key: 'web_bundle_version', value: meta.appVersion, type: 'string' });
    if (meta.locale) await crashlytics.setCustomKey({ key: 'app_language', value: meta.locale, type: 'string' });
  } catch { /* best effort */ }
}

/** Internal account UUID only; pass null on sign-out. */
export async function setCrashlyticsUser(userId: string | null): Promise<void> {
  const crashlytics = await plugin();
  if (!crashlytics) return;
  try { await crashlytics.setUserId({ userId: userId ?? '' }); } catch { /* best effort */ }
}

export async function setCrashlyticsLanguage(locale: string): Promise<void> {
  const crashlytics = await plugin();
  if (!crashlytics) return;
  try { await crashlytics.setCustomKey({ key: 'app_language', value: locale, type: 'string' }); } catch { /* best effort */ }
}

/** Breadcrumb that shows up with the next report. Keep it free of personal or health data. */
export async function crashlyticsLog(message: string): Promise<void> {
  if (!enabled) return;
  const crashlytics = await plugin();
  if (!crashlytics) return;
  try { await crashlytics.log({ message: message.slice(0, 500) }); } catch { /* best effort */ }
}

/** Records a JS error as a non-fatal exception. Ignored until analytics consent is given. */
export async function recordJsException(error: { message: string; stack?: string }, kind: string): Promise<void> {
  if (!enabled) return;
  const crashlytics = await plugin();
  if (!crashlytics) return;
  try {
    const stacktrace = parseStack(error.stack);
    await crashlytics.recordException({
      message: `[${kind}] ${error.message}`.slice(0, 1000),
      ...(stacktrace.length ? { stacktrace } : {}),
    });
  } catch { /* best effort */ }
}

/** Test hook. */
export function __resetCrashlyticsForTests() {
  pluginPromise = null;
  enabled = false;
  initialized = false;
}
