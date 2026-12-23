import { describe, expect, it, vi } from 'vitest';

vi.mock('@/integrations/supabase/client', () => ({ supabase: {} }));
import { headline, heatColor, isRetentionReport, rate, type RetentionCohort, type RetentionReport } from './admin-retention';

const p = (eligible: number, retained: number) => ({ eligible, retained });
const curve = (eligible: number, retained: number[]) => retained.map((value, index) => ({ week: index + 1, ...p(eligible, Math.min(value, eligible)) }));
export const cohort = (week: string, users: number, patch: Partial<RetentionCohort> = {}): RetentionCohort => ({
  week, users, tracked: true, d1: p(users, Math.round(users * 0.4)), d7: p(users, Math.round(users * 0.2)), d30: p(users, Math.round(users * 0.1)),
  curve: curve(users, [5, 4, 3, 3, 2, 2, 2, 1]), ...patch,
});
export const report = (cohorts: RetentionCohort[], patch: Partial<RetentionReport> = {}): RetentionReport => ({
  schema: 'anacan-admin-retention-v1', generatedAt: '2026-12-12T10:00:00Z', timezone: 'Asia/Baku', today: '2026-12-12', lastCompleteDay: '2026-12-11',
  firstWeek: '2026-09-21', weeks: 12, trackingSince: '2026-09-01', excludedInternal: 3, cohorts, ...patch,
});

describe('admin retention helpers', () => {
  it('rates retained over eligible with one decimal, null when nobody is eligible', () => {
    expect(rate(p(3, 1))).toBe(33.3);
    expect(rate(p(0, 0))).toBeNull();
    expect(rate(undefined)).toBeNull();
  });

  it('headline uses the newest tracked cohort where everyone reached day n', () => {
    const data = report([
      cohort('2026-12-07', 50, { d1: p(30, 12), d7: p(0, 0), d30: p(0, 0) }),          // still maturing
      cohort('2026-11-30', 40, { d1: p(40, 20), d7: p(28, 10), d30: p(0, 0) }),
      cohort('2026-11-23', 30, { d1: p(30, 9), d7: p(30, 6), d30: p(0, 0) }),
      cohort('2026-11-02', 20, { d30: p(20, 5) }),
      cohort('2026-10-26', 10, { tracked: false, d30: p(10, 9) }),                     // before tracking: never quoted
    ]);
    expect(headline(data, 'd1')).toMatchObject({ pct: 50, cohort: { week: '2026-11-30' } });
    expect(headline(data, 'd7')).toMatchObject({ pct: 20, cohort: { week: '2026-11-23' } });
    expect(headline(data, 'd30')).toMatchObject({ pct: 25, cohort: { week: '2026-11-02' } });
    expect(headline(report([cohort('2026-12-07', 5, { d30: p(0, 0) })]), 'd30')).toEqual({ metric: 'd30', cohort: null, pct: null });
  });

  it('validates the RPC payload', () => {
    expect(isRetentionReport(report([cohort('2026-11-30', 4)]))).toBe(true);
    expect(isRetentionReport(report([], { trackingSince: null }))).toBe(true);
    expect(isRetentionReport({ ...report([]), schema: 'other' })).toBe(false);
    expect(isRetentionReport(report([cohort('2026-11-30', 4, { d1: p(2, 3) })]))).toBe(false);   // retained > eligible
    expect(isRetentionReport(report([cohort('2026-11-30', 4, { d7: p(5, 1) })]))).toBe(false);   // eligible > users
    expect(isRetentionReport(null)).toBe(false);
  });

  it('colours cells on one scale relative to the table maximum', () => {
    expect(heatColor(null, 50)).toBeUndefined();
    expect(heatColor(10, 0)).toBeUndefined();
    const low = heatColor(5, 50)!, high = heatColor(50, 50)!;
    expect(low).toMatch(/color-mix/);
    expect(Number(/(\d+)%/.exec(high)![1])).toBeGreaterThan(Number(/(\d+)%/.exec(low)![1]));
    expect(heatColor(80, 50)).toBe(high);
  });
});
