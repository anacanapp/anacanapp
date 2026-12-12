import { act, render } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';

const mocks = vi.hoisted(() => ({ user: null as { id: string } | null, record: vi.fn(), track: vi.fn() }));
vi.mock('@/hooks/useAuth', () => ({ useAuth: () => ({ user: mocks.user }) }));
vi.mock('@/lib/analytics/activity', () => ({ recordActivityDay: mocks.record }));
vi.mock('@/lib/analytics/track', () => ({ track: mocks.track }));

import ActivitySession, { APP_OPEN_RESUME_GAP_MS } from './ActivitySession';

const setVisibility = (state: 'visible' | 'hidden') => {
  Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => state });
  document.dispatchEvent(new Event('visibilitychange'));
};

describe('ActivitySession', () => {
  beforeEach(() => { mocks.user = null; mocks.record.mockReset().mockResolvedValue(true); mocks.track.mockReset(); vi.useRealTimers(); });

  it('does nothing while signed out', () => {
    render(<ActivitySession />);
    expect(mocks.record).not.toHaveBeenCalled();
    expect(mocks.track).not.toHaveBeenCalled();
  });

  it('records the day and app_opened on launch for the signed-in user', () => {
    mocks.user = { id: 'user-1' };
    render(<ActivitySession />);
    expect(mocks.record).toHaveBeenCalledWith('user-1');
    expect(mocks.track).toHaveBeenCalledWith('app_opened', { trigger: 'launch' });
  });

  it('records the day on every resume but repeats app_opened only after the visit gap', () => {
    vi.useFakeTimers({ now: new Date('2026-12-12T10:00:00Z') });
    mocks.user = { id: 'user-1' };
    const view = render(<ActivitySession />);
    act(() => setVisibility('visible'));
    expect(mocks.record).toHaveBeenCalledTimes(2);
    expect(mocks.track).toHaveBeenCalledTimes(1);
    vi.setSystemTime(Date.now() + APP_OPEN_RESUME_GAP_MS + 1);
    act(() => setVisibility('hidden'));
    act(() => setVisibility('visible'));
    expect(mocks.record).toHaveBeenCalledTimes(3);
    expect(mocks.track).toHaveBeenLastCalledWith('app_opened', { trigger: 'resume' });
    view.unmount();
    act(() => setVisibility('visible'));
    expect(mocks.record).toHaveBeenCalledTimes(3);
  });
});
