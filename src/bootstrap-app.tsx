// Loaded only AFTER backend admission. Every app service below can import the SDK.
import { createRoot } from 'react-dom/client';
import { initializeNativeFeatures } from './lib/native';
import { installTouchGuards } from './lib/touch-guards';
import { initCrashReporter } from './lib/crashReporter';
import { initCrashlytics, setCrashlyticsUser } from './lib/crashlytics';
import { initRemoteConfig } from './lib/remoteConfig';
import { initFacebookEvents } from './lib/facebook-events';
import { loadPrivacyConsent } from './lib/privacyConsent';
import { NativeSessionRecoveryPendingError, restoreAdmittedNativeSession, startNativeSessionSync } from './lib/session-persistence';
import { Preferences } from '@capacitor/preferences';
import { useUserStore } from '@/store/userStore';
import { ensureLanguageReady } from '@/lib/i18n';
import { applyDocumentDirection } from '@/lib/rtl';
import { watchBackendAdmission } from '@/integrations/supabase/backend-bootstrap';
import { supabase } from '@/integrations/supabase/client';
import { usesSourceFirstBootstrap } from '@/integrations/supabase/backend-config';
import { normalizeAppLanguage } from '@/lib/app-languages';
import RootErrorBoundary from '@/components/RootErrorBoundary';

async function restorePreferences() {
  try {
    const { value: storedLang } = await Preferences.get({ key: 'anacan_app_language' });
    if (storedLang) useUserStore.getState().setLanguage(storedLang);
    const { value: storedSelected } = await Preferences.get({ key: 'anacan_has_selected_language' });
    if (storedSelected === 'true') useUserStore.getState().setHasSelectedLanguage(true);
    const { value: storedIntro } = await Preferences.get({ key: 'anacan_has_seen_intro' });
    if (storedIntro === 'true') useUserStore.getState().setHasSeenIntro(true);
  } catch { console.warn('[bootstrap] restorePreferences failed'); }
}

async function prepareStartupLanguage(): Promise<void> {
  // The selected realm's backup is restored before React can show a login screen.
  // Bounded: a stuck native Preferences bridge must not hold the startup screen.
  await Promise.race([restorePreferences(), new Promise(resolve => setTimeout(resolve, 3000))]);
  try {
    const storedLanguage = useUserStore.getState().language;
    const lang = normalizeAppLanguage(storedLanguage);
    if (lang !== storedLanguage) useUserStore.getState().setLanguage(lang);
    applyDocumentDirection(lang);
    // Local UI seed + copy only; content packs load in the background (content-i18n.ts).
    await ensureLanguageReady(lang);
  } catch (error) {
    // Bundled native seeds work offline. If a web chunk is unavailable, show
    // the SDK-free localized retry screen instead of mounting the wrong language.
    console.warn('[bootstrap] local language preparation failed');
    throw error;
  }
}

export async function startApp() {
  // Before any await: the startup/login screens must already have the native
  // no-selection/no-callout styling and the game/long-press guards.
  try {
    const cap = (window as any)?.Capacitor;
    if (typeof cap?.isNativePlatform === 'function' && cap.isNativePlatform()) document.body.classList.add('native-app');
  } catch { /* Native styling is optional. */ }
  installTouchGuards();
  // Language preferences and the bundled UI seed do not depend on the session, so
  // they are prepared while it restores instead of after it (startup on weak phones).
  const languageReady = prepareStartupLanguage();
  languageReady.catch(() => { /* awaited below, after the session decision */ });
  // A transient refresh failure must not mount the login form. Bound startup even
  // when the SDK is retrying an unavailable grant; keep the backup for next boot.
  let recoveryTimer: ReturnType<typeof setTimeout> | undefined;
  try {
    // Always bounded: on a slow/captive network an unbounded token refresh kept
    // the startup screen up forever. The retry screen is shown instead.
    const restoration = restoreAdmittedNativeSession();
    await Promise.race([restoration, new Promise<never>((_, reject) => {
      recoveryTimer = setTimeout(() => reject(new NativeSessionRecoveryPendingError()), usesSourceFirstBootstrap() ? 8000 : 15000);
    })]);
  } catch (error) {
    await Promise.race([supabase.auth.stopAutoRefresh(), new Promise(resolve => setTimeout(resolve, 1000))]);
    throw error;
  } finally { clearTimeout(recoveryTimer); }

  initCrashReporter();
  // Feature flags / A/B variants: last fetched values, bounded so start-up never waits long.
  await Promise.race([initRemoteConfig(), new Promise(resolve => setTimeout(resolve, 1500))]);
  void initCrashlytics({ appVersion: import.meta.env.VITE_APP_VERSION, locale: useUserStore.getState().language });
  // Internal UUID only (never email/phone) so a crash can be matched to a support ticket.
  try {
    supabase.auth.onAuthStateChange((_event, session) => { void setCrashlyticsUser(session?.user?.id ?? null); });
  } catch { /* optional */ }
  initFacebookEvents();
  void loadPrivacyConsent();
  initializeNativeFeatures().catch(console.error);
  import('./lib/backButton').then(m => m.initBackButtonHandler()).catch(console.error);

  startNativeSessionSync();
  // The main App chunk loads in parallel with the (usually finished) language step.
  const appModule = import('./App');
  appModule.catch(() => { /* awaited below */ });
  await languageReady;
  const { default: App } = await appModule;
  const root = createRoot(document.getElementById('root')!);
  root.render(<RootErrorBoundary><App /></RootErrorBoundary>);
  // 53.0 bridge: mirror local-only state into Preferences for the Flutter app (native only,
  // after first render; the module's own first export waits until startup writes settle).
  import('./lib/migration-export').then(m => { m.startMigrationExport(); }).catch(() => { /* optional */ });
  watchBackendAdmission(async () => {
    root.unmount();
    // Do not sign out or delete credentials to change authorities. A restart is
    // mandatory so all REST/Functions/Storage/Realtime callers choose together.
    await Promise.race([
      Promise.allSettled([supabase.auth.stopAutoRefresh(), supabase.removeAllChannels(),
        import('./lib/ads/native').then(module => module.removeNativeAdmobBanner())]),
      new Promise(resolve => setTimeout(resolve, 1000)),
    ]);
    window.location.reload();
  });
}
