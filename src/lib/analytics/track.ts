/**
 * One entry point for product analytics: `track(name, props)` fans an event out to the existing sinks
 * (Firebase Analytics, internal analytics_events, Mixpanel no-op, Meta App Events, TikTok, Customer.io),
 * each behind the consent it needs. Never throws and never blocks the caller.
 *
 * Consent model (unchanged from the previous analytics.logEvent):
 *  - analytics consent   → Firebase, internal table, Mixpanel
 *  - attribution consent → Meta, TikTok (both also re-check consent and their own event allowlists;
 *                          iOS App Tracking Transparency is handled inside those modules)
 *  - Customer.io         → its own server-side consent and identity gate (customerio-tracking.ts)
 */
import { isAnalyticsAllowed, isAttributionAllowed } from '@/lib/privacyConsent';
import { SINK_CONSENT, sinksFor, type CatalogEvent, type EventPropsMap, type Sink } from './events';
import { DEFAULT_SINKS, type AnalyticsParams, type SinkFn, type TrackContext } from './sinks';

export type { AnalyticsParams, TrackContext } from './sinks';

export interface ConsentSource { analytics(): boolean; attribution(): boolean }
export interface TrackerDeps { sinks: Record<Sink, SinkFn>; consent: ConsentSource; debug?: boolean }

const allowed = (sink: Sink, consent: ConsentSource): boolean => {
  const kind = SINK_CONSENT[sink];
  if (kind === 'own') return true;
  try { return kind === 'analytics' ? consent.analytics() : consent.attribution(); } catch { return false; }
};

/** Drops undefined values so optional properties never reach an SDK as "undefined". */
export function cleanParams(params?: AnalyticsParams): AnalyticsParams | undefined {
  if (!params) return undefined;
  const out: AnalyticsParams = {};
  for (const [key, value] of Object.entries(params)) if (value !== undefined) out[key] = value;
  return out;
}

export function createTracker({ sinks, consent, debug = false }: TrackerDeps) {
  /**
   * Untyped dispatch used by the legacy analytics.logEvent helpers. Resolves once the awaited sinks (Firebase) have
   * been attempted; fire-and-forget sinks are started before it resolves. Never rejects.
   */
  const dispatch = async (name: string, params?: AnalyticsParams, context?: TrackContext): Promise<void> => {
    const targets = sinksFor(name).filter(sink => allowed(sink, consent));
    const props = cleanParams(params);
    const runs = targets.map(async sink => {
      try { await sinks[sink](name, props, context); }
      catch (error) { if (sink === 'firebase') console.warn('Failed to log analytics event:', error); }
    });
    await Promise.all(runs);
    if (debug && targets.length) console.log(`📊 Analytics: ${name}`, props, targets);
  };

  /** Typed product event. Fire-and-forget: safe to call from render paths, effects and handlers. */
  function track<E extends CatalogEvent>(name: E, props: EventPropsMap[E], context?: TrackContext): void {
    void dispatch(name, props as unknown as AnalyticsParams, context);
  }

  return { track, dispatch };
}

const tracker = createTracker({
  sinks: DEFAULT_SINKS,
  consent: { analytics: isAnalyticsAllowed, attribution: isAttributionAllowed },
  debug: import.meta.env.DEV,
});

export const track = tracker.track;
export const dispatchAnalyticsEvent = tracker.dispatch;
