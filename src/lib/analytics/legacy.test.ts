import { beforeEach, describe, expect, it, vi } from 'vitest';

const dispatch = vi.hoisted(() => vi.fn(async () => {}));
vi.mock('@/lib/analytics/track', () => ({ dispatchAnalyticsEvent: dispatch, track: vi.fn() }));

import { analytics, logEvent } from '@/lib/analytics';

describe('legacy analytics helpers delegate to the unified layer', () => {
  beforeEach(() => dispatch.mockClear());

  it('logEvent forwards name and params unchanged', async () => {
    await logEvent('tool_opened', { tool_id: 'water', tool_name: 'Su' });
    expect(dispatch).toHaveBeenCalledWith('tool_opened', { tool_id: 'water', tool_name: 'Su' });
  });

  it('convenience helpers use the catalog event names', async () => {
    await analytics.logLogin('google');
    await analytics.logPaywallShown('billing');
    analytics.logPremiumSubscribed('yearly', 24.99, 'AZN');
    expect(dispatch.mock.calls.map(call => (call as unknown[])[0])).toEqual(['login', 'premium_paywall_shown', 'premium_subscribed', 'purchase']);
  });
});
