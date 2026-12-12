import { beforeEach, describe, expect, it, vi } from 'vitest';

const mocks = vi.hoisted(() => ({
  native: true,
  consent: { analytics: false, ads: false, attribution: false, decidedAt: null as string | null },
  listeners: new Set<() => void>(),
  plugin: {
    setEnabled: vi.fn(async () => {}),
    deleteUnsentReports: vi.fn(async () => {}),
    setCustomKey: vi.fn(async () => {}),
    setUserId: vi.fn(async () => {}),
    log: vi.fn(async () => {}),
    recordException: vi.fn(async () => {}),
  },
}));

vi.mock('@capacitor/core', () => ({
  Capacitor: { isNativePlatform: () => mocks.native, getPlatform: () => (mocks.native ? 'ios' : 'web') },
}));
vi.mock('@capacitor-firebase/crashlytics', () => ({ FirebaseCrashlytics: mocks.plugin }));
vi.mock('@/lib/privacyConsent', () => ({
  getPrivacyConsent: () => mocks.consent,
  subscribePrivacyConsent: (fn: () => void) => { mocks.listeners.add(fn); return () => mocks.listeners.delete(fn); },
}));

import { __resetCrashlyticsForTests, initCrashlytics, parseStack, recordJsException, setCrashlyticsUser } from './crashlytics';

const flush = () => new Promise(resolve => setTimeout(resolve, 0));

describe('crashlytics', () => {
  beforeEach(() => {
    __resetCrashlyticsForTests();
    mocks.native = true;
    mocks.consent = { analytics: false, ads: false, attribution: false, decidedAt: null };
    mocks.listeners.clear();
    Object.values(mocks.plugin).forEach(fn => fn.mockClear());
  });

  it('parses V8 and JavaScriptCore stacks without the origin', () => {
    const v8 = 'TypeError: x\n    at render (https://localhost/assets/index-abc.js:12:345)\n    at https://localhost/assets/vendor.js?v=1:7:8';
    expect(parseStack(v8)).toEqual([
      { functionName: 'render', fileName: '/assets/index-abc.js', lineNumber: 12 },
      { functionName: '<anonymous>', fileName: '/assets/vendor.js', lineNumber: 7 },
    ]);
    const jsc = 'render@capacitor://localhost/assets/index-abc.js:12:345\n@capacitor://localhost/assets/app.js:3:1';
    expect(parseStack(jsc)).toEqual([
      { functionName: 'render', fileName: '/assets/index-abc.js', lineNumber: 12 },
      { functionName: '<anonymous>', fileName: '/assets/app.js', lineNumber: 3 },
    ]);
    expect(parseStack(undefined)).toEqual([]);
  });

  it('stays disabled and records nothing without analytics consent', async () => {
    await initCrashlytics({ appVersion: '1.0.0', locale: 'az' });
    expect(mocks.plugin.setEnabled).toHaveBeenCalledWith({ enabled: false });
    await recordJsException({ message: 'boom' }, 'uncaught_error');
    expect(mocks.plugin.recordException).not.toHaveBeenCalled();
  });

  it('enables on consent, records non-fatals, and deletes unsent reports on withdrawal', async () => {
    await initCrashlytics({ appVersion: '1.0.0', locale: 'az' });
    mocks.consent = { ...mocks.consent, analytics: true, decidedAt: 'now' };
    mocks.listeners.forEach(fn => fn());
    await flush();
    expect(mocks.plugin.setEnabled).toHaveBeenLastCalledWith({ enabled: true });

    await recordJsException({ message: 'boom', stack: 'at f (https://localhost/a.js:1:2)' }, 'react_error_boundary');
    expect(mocks.plugin.recordException).toHaveBeenCalledWith({
      message: '[react_error_boundary] boom',
      stacktrace: [{ functionName: 'f', fileName: '/a.js', lineNumber: 1 }],
    });

    mocks.consent = { ...mocks.consent, analytics: false };
    mocks.listeners.forEach(fn => fn());
    await flush();
    expect(mocks.plugin.deleteUnsentReports).toHaveBeenCalled();
  });

  it('sets only non-personal custom keys', async () => {
    await initCrashlytics({ appVersion: '2.1.0', locale: 'nl' });
    const keys = (mocks.plugin.setCustomKey.mock.calls as unknown as Array<[{ key: string }]>).map(call => call[0].key);
    expect(keys.sort()).toEqual(['app_language', 'platform', 'web_bundle_version']);
  });

  it('is a no-op on web', async () => {
    mocks.native = false;
    await initCrashlytics();
    await setCrashlyticsUser('uuid');
    expect(mocks.plugin.setEnabled).not.toHaveBeenCalled();
    expect(mocks.plugin.setUserId).not.toHaveBeenCalled();
  });
});
