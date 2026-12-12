import { beforeEach, describe, expect, it, vi } from 'vitest';
import { createTracker, cleanParams, type ConsentSource } from './track';
import { ALL_SINKS, type Sink } from './events';
import type { SinkFn } from './sinks';

function setup(consent: Partial<Record<'analytics' | 'attribution', boolean>> = {}) {
  const calls: Array<{ sink: Sink; name: string; params: unknown; context: unknown }> = [];
  const sinks = Object.fromEntries(ALL_SINKS.map(sink => [sink, vi.fn<SinkFn>((name, params, context) => { calls.push({ sink, name, params, context }); })])) as Record<Sink, ReturnType<typeof vi.fn<SinkFn>>>;
  const source: ConsentSource = { analytics: () => !!consent.analytics, attribution: () => !!consent.attribution };
  const tracker = createTracker({ sinks, consent: source });
  const hit = (name?: string) => calls.filter(call => !name || call.name === name).map(call => call.sink).sort();
  return { tracker, sinks, calls, hit };
}

describe('track fan-out', () => {
  beforeEach(() => vi.restoreAllMocks());

  it('sends nothing to consent-gated sinks without consent', async () => {
    const { tracker, hit } = setup();
    await tracker.dispatch('sign_up', { method: 'email' });
    await tracker.dispatch('cycle_logged', { kind: 'period', days: 2 });
    expect(hit()).toEqual([]);
  });

  it('analytics consent reaches Firebase, internal and Mixpanel only', async () => {
    const { tracker, hit } = setup({ analytics: true });
    await tracker.dispatch('sign_up', { method: 'google' });
    expect(hit()).toEqual(['firebase', 'internal', 'mixpanel']);
  });

  it('attribution consent reaches Meta and TikTok only for events they map', async () => {
    const { tracker, hit } = setup({ attribution: true });
    await tracker.dispatch('sign_up', { method: 'apple' });
    expect(hit('sign_up')).toEqual(['meta', 'tiktok']);
    await tracker.dispatch('premium_paywall_shown', { source: 'billing' });
    expect(hit('premium_paywall_shown')).toEqual(['meta']);
    await tracker.dispatch('baby_log_added', { log_type: 'sleep', queued: false });
    expect(hit('baby_log_added')).toEqual([]);
  });

  it('with full consent a health event still never reaches ad sinks', async () => {
    const { tracker, hit } = setup({ analytics: true, attribution: true });
    await tracker.dispatch('pregnancy_tracker_viewed', { trimester: 2 });
    expect(hit()).toEqual(['firebase', 'internal', 'mixpanel']);
  });

  it('hands Customer.io its context independently of local consent', async () => {
    const { tracker, calls } = setup();
    const context = { customerio: { userId: 'u1', backend: 'https://api.example', operationId: 'op1' } };
    tracker.track('community_post_created', { in_group: true, has_media: false }, context);
    await vi.waitFor(() => expect(calls).toHaveLength(1));
    expect(calls[0]).toMatchObject({ sink: 'customerio', name: 'community_post_created', context });
  });

  it('keeps the legacy fan-out for events outside the catalog', async () => {
    const { tracker, hit } = setup({ analytics: true, attribution: true });
    await tracker.dispatch('tool_opened', { tool_id: 'water' });
    expect(hit()).toEqual(['firebase', 'internal', 'meta', 'mixpanel', 'tiktok']);
  });

  it('drops undefined properties and passes the rest unchanged', async () => {
    const { tracker, calls } = setup({ analytics: true });
    await tracker.dispatch('premium_trial_started', { plan: 'yearly', price: undefined, currency: 'AZN' });
    expect(calls[0].params).toEqual({ plan: 'yearly', currency: 'AZN' });
    expect(cleanParams(undefined)).toBeUndefined();
  });

  it('a failing sink never rejects or stops the others', async () => {
    const { tracker, sinks, hit } = setup({ analytics: true });
    sinks.firebase.mockImplementation(async () => { throw new Error('sdk down'); });
    sinks.internal.mockImplementation(() => { throw new Error('sync failure'); });
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    await expect(tracker.dispatch('login', { method: 'email' })).resolves.toBeUndefined();
    expect(hit()).toEqual(['mixpanel']);
    expect(sinks.firebase).toHaveBeenCalled();
  });

  it('treats a throwing consent check as no consent', async () => {
    const calls: Sink[] = [];
    const sinks = Object.fromEntries(ALL_SINKS.map(sink => [sink, () => { calls.push(sink); }])) as unknown as Record<Sink, SinkFn>;
    const tracker = createTracker({ sinks, consent: { analytics: () => { throw new Error('x'); }, attribution: () => false } });
    await tracker.dispatch('login', { method: 'email' });
    expect(calls).toEqual([]);
  });
});
