import { useMemo, useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { CalendarDays, RefreshCw } from 'lucide-react';
import { useAuth } from '@/hooks/useAuth';
import { getBackendConfig } from '@/integrations/supabase/backend-config';
import { Button } from '@/components/ui/button';
import { adminErrorText } from '@/lib/admin-insights';
import { CURVE_WEEKS, DAY_METRICS, curvePoint, fetchRetention, headline, heatColor, rate, type DayMetric, type RetentionPoint } from '@/lib/admin-retention';
import { getLocaleTag } from '@/lib/i18n';

// Retention (migration 20261212120000_user_activity_days): weekly signup cohorts from our own database.
// Activity = app open/resume (user_activity_days); admin accounts and the Anacan AI bot are excluded server-side.
const METRIC_LABEL: Record<DayMetric, string> = { d1: 'D1', d7: 'D7', d30: 'D30' };
const METRIC_NOTE: Record<DayMetric, string> = {
  d1: 'Qeydiyyatdan sonrakı gün tətbiqi açanlar',
  d7: 'Qeydiyyatdan 7 gün sonra tətbiqi açanlar',
  d30: 'Qeydiyyatdan 30 gün sonra tətbiqi açanlar',
};
const inputSelect = 'h-10 rounded-lg border border-input bg-background px-3 text-sm';
const number = (value: number) => value.toLocaleString(getLocaleTag());
const pctText = (value: number | null) => value === null ? '—' : `${value.toLocaleString(getLocaleTag(), { maximumFractionDigits: 1 })}%`;
const weekLabel = (iso: string) => {
  const start = new Date(`${iso.slice(0, 10)}T00:00:00Z`);
  return Number.isFinite(start.getTime()) ? start.toLocaleDateString(getLocaleTag(), { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' }) : iso;
};

function Cell({ value, max }: { value: RetentionPoint | undefined; max: number }) {
  const pct = rate(value), background = heatColor(pct, max);
  return <td data-testid="retention-cell" data-heat={background ? 'on' : 'off'} title={value && value.eligible > 0 ? `${number(value.retained)} / ${number(value.eligible)}` : 'Hələ tamamlanmayıb'}
    style={{ background, textAlign: 'center', fontVariantNumeric: 'tabular-nums' }}>
    {pctText(pct)}
  </td>;
}

export default function AdminRetention() {
  const { user, isAdmin } = useAuth(), backend = getBackendConfig();
  const [weeks, setWeeks] = useState(12);
  const query = useQuery({
    queryKey: ['admin-retention', backend.url, user?.id, weeks],
    queryFn: () => fetchRetention(weeks),
    enabled: !!user && isAdmin, retry: false, staleTime: 60_000,
  });
  const report = query.data;
  const heads = useMemo(() => report ? DAY_METRICS.map(metric => headline(report, metric)) : [], [report]);
  const max = useMemo(() => {
    let top = 0;
    for (const cohort of report?.cohorts ?? []) {
      for (const metric of DAY_METRICS) top = Math.max(top, rate(cohort[metric]) ?? 0);
      for (const item of cohort.curve) top = Math.max(top, rate(item) ?? 0);
    }
    return top;
  }, [report]);

  return <div className="admin-page" data-testid="admin-retention">
    <div className="admin-page-heading"><div><h1>Retensiya</h1>
      <p>Həftəlik qeydiyyat kohortları: qeydiyyatdan sonra neçə nəfər tətbiqə qayıdır. Mənbə: öz bazamız (tətbiqin açılması), Firebase və ya reklam alətləri deyil.</p></div>
      <div className="admin-page-actions">
        <label className="text-sm flex items-center gap-2">Müddət
          <select aria-label="Kohort həftələri" className={inputSelect} value={weeks} onChange={event => setWeeks(Number(event.target.value))}>
            <option value={8}>Son 8 həftə</option><option value={12}>Son 12 həftə</option><option value={26}>Son 26 həftə</option><option value={52}>Son 52 həftə</option>
          </select></label>
        <Button variant="outline" disabled={query.isFetching} onClick={() => void query.refetch()}><RefreshCw size={15} className={`me-2 ${query.isFetching ? 'animate-spin' : ''}`} />Yenilə</Button>
      </div>
    </div>

    {query.isError && <div className="admin-error" role="alert">{adminErrorText(query.error)}<Button size="sm" onClick={() => void query.refetch()}>Yenidən yoxla</Button></div>}
    {query.isLoading && <div className="admin-kpis">{DAY_METRICS.map(metric => <div key={metric} className="admin-kpi animate-pulse h-28 bg-muted/50" />)}</div>}

    {report && <>
      <div className="admin-kpis" data-testid="retention-headline">
        {heads.map(item => <div className="admin-kpi" key={item.metric} data-accent={item.metric === 'd30'}>
          <span className="metric-label">{METRIC_LABEL[item.metric]} retensiya</span>
          <strong>{pctText(item.pct)}</strong>
          <small>{item.cohort ? `${weekLabel(item.cohort.week)} həftəsi · ${number(item.cohort.users)} nəfər` : 'Tamamlanmış kohort hələ yoxdur'}</small>
          <small>{METRIC_NOTE[item.metric]}</small>
        </div>)}
        <div className="admin-kpi"><span className="metric-label">İzləmə başlanğıcı</span>
          <strong>{report.trackingSince ? weekLabel(report.trackingSince) : '—'}</strong>
          <small>{number(report.excludedInternal)} admin / bot hesabı çıxarılıb</small></div>
      </div>

      {!report.trackingSince && <p className="admin-panel-note">Aktivlik qeydləri hələ yoxdur. Miqrasiya tətbiq olunduqdan və istifadəçilər tətbiqi açdıqdan sonra kohortlar dolacaq.</p>}

      <section className="admin-panel">
        <div className="flex flex-wrap items-center justify-between gap-3 mb-4"><div><h2>Kohort cədvəli</h2>
          <p className="admin-panel-note">D1/D7/D30: dəqiq həmin gün aktiv olanlar. H1–H{CURVE_WEEKS}: qeydiyyatdan sonrakı k-cı həftənin hər hansı günü aktiv olanlar. Faiz yalnız həmin günə çatmış istifadəçilərdən hesablanır; xananın üzərində say görünür.</p></div></div>
        {report.cohorts.length ? <div className="admin-table-scroll"><table className="admin-data-table" style={{ minWidth: 860 }}>
          <thead><tr><th>Kohort həftəsi</th><th>Qeydiyyat</th>{DAY_METRICS.map(metric => <th key={metric} style={{ textAlign: 'center' }}>{METRIC_LABEL[metric]}</th>)}
            {Array.from({ length: CURVE_WEEKS }, (_, index) => <th key={index} style={{ textAlign: 'center' }}>H{index + 1}</th>)}</tr></thead>
          <tbody>{report.cohorts.map(cohort => <tr key={cohort.week} data-tracked={cohort.tracked} style={cohort.tracked ? undefined : { opacity: 0.55 }}>
            <td><strong>{weekLabel(cohort.week)}</strong>{!cohort.tracked && <small>İzləmədən əvvəl · natamam</small>}</td>
            <td>{number(cohort.users)}</td>
            {DAY_METRICS.map(metric => <Cell key={metric} value={cohort[metric]} max={max} />)}
            {Array.from({ length: CURVE_WEEKS }, (_, index) => <Cell key={index} value={curvePoint(cohort, index + 1)} max={max} />)}
          </tr>)}</tbody>
        </table></div> : <p className="admin-empty">Seçilmiş müddətdə qeydiyyat yoxdur.</p>}
      </section>
      <p className="admin-panel-note"><CalendarDays size={13} className="inline me-1" />Gün sərhədi: {report.timezone}. Son tam gün: {report.lastCompleteDay}. Son yenilənmə: {new Date(report.generatedAt).toLocaleString(getLocaleTag())}.</p>
    </>}
  </div>;
}
