/**
 * Firebase Analytics for the web build (lazy loaded, attempted only once per session).
 * Native iOS/Android use @capacitor-firebase/analytics instead (see sinks.ts).
 */
export interface WebAnalyticsHandle {
  analytics: import('firebase/analytics').Analytics;
  logEvent: typeof import('firebase/analytics').logEvent;
  setUserId: typeof import('firebase/analytics').setUserId;
  setUserProperties: typeof import('firebase/analytics').setUserProperties;
}

let webAnalyticsHandle: WebAnalyticsHandle | null = null;
// Bir dəfə "konfiqurasiya yoxdur/init alınmadı" nəticəsi çıxsa, bunu keşləyirik —
// əvvəllər hər tək analytics çağırışında (hər ekran keçidi, hər hadisə) firebase/app
// və firebase/analytics YENİDƏN dinamik import olunur və konsola xəbərdarlıq yazılırdı.
let webAnalyticsAttempted = false;

export const initWebAnalytics = async (): Promise<WebAnalyticsHandle | null> => {
  if (webAnalyticsHandle) return webAnalyticsHandle;
  if (webAnalyticsAttempted) return null;
  webAnalyticsAttempted = true;

  try {
    const { initializeApp, getApps } = await import('firebase/app');
    const { getAnalytics, logEvent: firebaseLogEvent, setUserId: firebaseSetUserId, setUserProperties: firebaseSetUserProps } = await import('firebase/analytics');

    const firebaseConfig = {
      apiKey: import.meta.env.VITE_FIREBASE_API_KEY || '',
      authDomain: import.meta.env.VITE_FIREBASE_AUTH_DOMAIN || '',
      projectId: import.meta.env.VITE_FIREBASE_PROJECT_ID || '',
      storageBucket: import.meta.env.VITE_FIREBASE_STORAGE_BUCKET || '',
      messagingSenderId: import.meta.env.VITE_FIREBASE_MESSAGING_SENDER_ID || '',
      appId: import.meta.env.VITE_FIREBASE_APP_ID || '',
      measurementId: import.meta.env.VITE_FIREBASE_MEASUREMENT_ID || '',
    };

    if (!firebaseConfig.apiKey || !firebaseConfig.projectId) {
      console.warn('[Firebase Analytics] Web app not configured — set VITE_FIREBASE_* in .env (see .env.example). Native Android/iOS tracking is unaffected.');
      return null;
    }

    const app = getApps().length === 0 ? initializeApp(firebaseConfig) : getApps()[0];
    const analytics = getAnalytics(app);

    console.log('Firebase Analytics initialized for web');
    webAnalyticsHandle = { analytics, logEvent: firebaseLogEvent, setUserId: firebaseSetUserId, setUserProperties: firebaseSetUserProps };
    return webAnalyticsHandle;
  } catch (error) {
    console.warn('Firebase Analytics initialization failed:', error);
    return null;
  }
};
