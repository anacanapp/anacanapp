/**
 * Admin Retention report (admin_retention_cohorts_v1, migration 20261212120000_user_activity_days.sql).
 * Definitions are in the migration header and docs/analytics/retention.sql; this file only validates and summarises.
 */
import { adminRpc } from './admin-insights';

export interface RetentionPoint { eligible: number; retained: number }
export interface RetentionCohort {
  week: string; users: number; tracked: boolean;
  d1: RetentionPoint; d7: RetentionPoint; d30: RetentionPoint;
  curve: Array<RetentionPoint & { week: number }>;
}
export interface RetentionReport {
  schema: 'anacan-admin-retention-v1'; generatedAt: string; timezone: string; today: string; lastCompleteDay: string;
  firstWeek: string; weeks: number; trackingSince: string | null; excludedInternal: number; cohorts: RetentionCohort[];
}
export type DayMetric = 'd1' | 'd7' | 'd30';
export const DAY_METRICS: DayMetric[] = ['d1', 'd7', 'd30'];
export const CURVE_WEEKS = 8;

const count = (value: unknown) => typeof value === 'number' && Number.isInteger(value) && value >= 0;
/* eslint-disable @typescript-eslint/no-explicit-any -- runtime shape validation of an untyped RPC payload */
const point = (value: any) => !!value && count(value.eligible) && count(value.retained) && value.retained <= value.eligible;
const isDate = (value: unknown) => typeof value === 'string' && /^\d{4}-\d{2}-\d{2}/.test(value);

export function isRetentionReport(value: any): value is RetentionReport {
  return !!value && value.schema === 'anacan-admin-retention-v1' && Array.isArray(value.cohorts) && isDate(value.lastCompleteDay)
    && (value.trackingSince === null || isDate(value.trackingSince))
    && value.cohorts.every((cohort: Record<string, any>) => isDate(cohort?.week) && count(cohort.users) && typeof cohort.tracked === 'boolean'
      && DAY_METRICS.every(metric => point(cohort[metric]) && cohort[metric].eligible <= cohort.users)
      && Array.isArray(cohort.curve) && cohort.curve.every((item: Record<string, any>) => count(item?.week) && point(item)));
}
/* eslint-enable @typescript-eslint/no-explicit-any */

export async function fetchRetention(weeks: number): Promise<RetentionReport> {
  const data = await adminRpc<unknown>('admin_retention_cohorts_v1', { p_weeks: weeks });
  if (!isRetentionReport(data)) throw new Error('admin_invalid_response');
  return data;
}

/** Percentage 0..100 (one decimal), or null when nobody is eligible yet. */
export function rate(value: RetentionPoint | undefined): number | null {
  if (!value || value.eligible <= 0) return null;
  return Math.round((value.retained / value.eligible) * 1000) / 10;
}

export interface Headline { metric: DayMetric; cohort: RetentionCohort | null; pct: number | null }
/**
 * The headline for Dn is the most recent tracked cohort in which every member has reached day n
 * (eligible === users), so a still-maturing cohort never shows a partial number.
 */
export function headline(report: RetentionReport, metric: DayMetric): Headline {
  const cohort = [...report.cohorts].sort((a, b) => b.week.localeCompare(a.week))
    .find(item => item.tracked && item.users > 0 && item[metric].eligible === item.users) ?? null;
  return { metric, cohort, pct: cohort ? rate(cohort[metric]) : null };
}

/**
 * Cell colour for a retention percentage: a single-hue scale (light to the admin accent), scaled to the
 * highest value in the table so early-week and late-week cells stay readable. Null renders as empty.
 */
export function heatColor(pct: number | null, max: number): string | undefined {
  if (pct === null || !(max > 0)) return undefined;
  const share = Math.max(0, Math.min(1, pct / max));
  return `color-mix(in srgb, var(--ad-accent, #f28155) ${Math.round(8 + share * 62)}%, transparent)`;
}

export function curvePoint(cohort: RetentionCohort, week: number): RetentionPoint | undefined {
  return cohort.curve.find(item => item.week === week);
}
