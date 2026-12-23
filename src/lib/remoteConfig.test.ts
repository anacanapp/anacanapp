import { beforeEach, describe, expect, it, vi } from 'vitest';

const mocks = vi.hoisted(() => ({
  native: true,
  values: {} as Record<string, string>,
  logEvent: vi.fn(async () => {}),
  rc: {
    setSettings: vi.fn(async () => {}),
    setDefaults: vi.fn(async () => {}),
    activate: vi.fn(async () => {}),
    fetchConfig: vi.fn(async () => {}),
    getString: vi.fn(async ({ key }: { key: string }) => ({ value: mocks.values[key] ?? '' })),
  },
}));

vi.mock('@capacitor/core', () => ({ Capacitor: { isNativePlatform: () => mocks.native } }));
vi.mock('@capacitor-firebase/remote-config', () => ({ FirebaseRemoteConfig: mocks.rc }));
vi.mock('@/lib/analytics', () => ({ logEvent: mocks.logEvent }));

import { FLAG_DEFAULTS, __resetRemoteConfigForTests, getFlag, initRemoteConfig, sanitizeFlag, trackExposure } from './remoteConfig';
import { onboardingSteps } from './onboarding-model';

const flush = () => new Promise(resolve => setTimeout(resolve, 0));

describe('remoteConfig', () => {
  beforeEach(() => {
    __resetRemoteConfigForTests();
    mocks.native = true;
    mocks.values = {};
    Object.values(mocks.rc).forEach(fn => fn.mockClear());
    mocks.logEvent.mockClear();
  });

  it('rejects values outside the allowed set', () => {
    expect(sanitizeFlag('paywall_default_plan', 'monthly')).toBe('monthly');
    expect(sanitizeFlag('paywall_default_plan', 'lifetime')).toBe('yearly');
    expect(sanitizeFlag('onboarding_variant', '')).toBe('control');
    expect(sanitizeFlag('paywall_variant', 'Price Test!')).toBe('control');
    expect(sanitizeFlag('paywall_variant', 'annual_first_v2')).toBe('annual_first_v2');
  });

  it('activates the fetched values on native and fetches for the next launch', async () => {
    mocks.values = { paywall_default_plan: 'monthly', onboarding_variant: 'short', paywall_variant: 'nope nope' };
    await initRemoteConfig();
    expect(mocks.rc.setDefaults).toHaveBeenCalledWith({ defaults: FLAG_DEFAULTS });
    expect(mocks.rc.activate).toHaveBeenCalled();
    expect(mocks.rc.fetchConfig).toHaveBeenCalled();
    expect(getFlag('paywall_default_plan')).toBe('monthly');
    expect(getFlag('onboarding_variant')).toBe('short');
    expect(getFlag('paywall_variant')).toBe('control');
  });

  it('keeps defaults on web and when the SDK fails', async () => {
    mocks.native = false;
    await initRemoteConfig();
    expect(mocks.rc.setSettings).not.toHaveBeenCalled();
    expect(getFlag('paywall_default_plan')).toBe('yearly');

    __resetRemoteConfigForTests();
    mocks.native = true;
    mocks.rc.setSettings.mockRejectedValueOnce(new Error('offline'));
    await initRemoteConfig();
    expect(getFlag('onboarding_variant')).toBe('control');
  });

  it('logs one exposure per flag per launch', async () => {
    trackExposure('onboarding_variant', 'onboarding');
    trackExposure('onboarding_variant', 'onboarding');
    await flush();
    expect(mocks.logEvent).toHaveBeenCalledTimes(1);
    expect(mocks.logEvent).toHaveBeenCalledWith('experiment_exposure', { flag: 'onboarding_variant', variant: 'control', surface: 'onboarding' });
  });

  it('short onboarding drops only the features step', () => {
    const full = onboardingSteps('bump', true);
    const short = onboardingSteps('bump', true, { short: true });
    expect(full).toContain('features');
    expect(short).not.toContain('features');
    expect(short).toEqual(full.filter(step => step !== 'features'));
    expect(short.slice(-2)).toEqual(['results', 'paywall']);
  });
});
