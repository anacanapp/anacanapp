import { useMemo, useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { BadgePercent, Copy, Plus, RefreshCw, Users } from 'lucide-react';
import { toast } from 'sonner';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Button } from '@/components/ui/button';
import { Switch } from '@/components/ui/switch';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import { Badge } from '@/components/ui/badge';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { PROMO_CODE_RE, promoRpc, type PromoState } from '@/lib/promo';
import { promoLink } from './AdminPromoQr';

// Endirim kodları: an influencer's code points the app paywall at its own RevenueCat offering (discounted store
// products) and every purchase after the code is attributed to it (premium_purchases.source = influencer:<code>).
// Setup and limits: docs/DISCOUNT_CODES.md.
export interface DiscountCampaign {
  id: string; code: string; title: string; partner_name: string | null; offering_id: string; percent_off: number | null;
  eligibility: 'new_users' | 'everyone'; new_user_days: number; max_uses: number | null; starts_at: string; ends_at: string | null;
  is_active: boolean; notes: string | null; created_at: string; state: PromoState;
  applied: number; purchases: number; buyers: number; revenue: Record<string, number> | null; renewals: number; last_purchase_at: string | null;
}
interface Application { id: string; user_id: string; applied_at: string; name: string | null; email: string | null; purchased_at: string | null; plan: string | null }

export const OFFERING_RE = /^[A-Za-z0-9_.-]{1,64}$/;
const STATE_LABEL: Record<PromoState, { label: string; cls: string }> = {
  active: { label: 'Aktiv', cls: 'bg-emerald-100 text-emerald-800' },
  inactive: { label: 'Söndürülüb', cls: 'bg-zinc-200 text-zinc-700' },
  not_started: { label: 'Başlamayıb', cls: 'bg-sky-100 text-sky-800' },
  expired: { label: 'Bitib', cls: 'bg-zinc-200 text-zinc-700' },
  full: { label: 'Limit dolub', cls: 'bg-amber-100 text-amber-800' },
};
const PLAN_LABEL: Record<string, string> = { yearly: 'İllik', monthly: 'Aylıq', lifetime: 'Ömürlük' };
const fmt = (value: string | null) => value ? new Date(value).toLocaleString('az-AZ', { dateStyle: 'medium', timeStyle: 'short' }) : '—';
const toLocalInput = (value: string | null) => {
  if (!value) return '';
  const d = new Date(value);
  return new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 16);
};
const fromLocalInput = (value: string) => value ? new Date(value).toISOString() : '';

/** "14.99 USD · 30 AZN": revenue per store currency, never added across currencies. */
export const revenueText = (revenue: Record<string, number> | null | undefined) => {
  const parts = Object.entries(revenue ?? {}).filter(([, v]) => Number(v) > 0).sort(([a], [b]) => a.localeCompare(b))
    .map(([cur, v]) => `${Number(v).toLocaleString('en-US', { maximumFractionDigits: 2 })} ${cur}`);
  return parts.length ? parts.join(' · ') : '—';
};
/** Share of people who applied the code and then bought, in whole percent. */
export const conversion = (c: Pick<DiscountCampaign, 'applied' | 'buyers'>) => Number(c.applied) > 0 ? Math.round((Number(c.buyers) / Number(c.applied)) * 100) : 0;

export type Draft = {
  code: string; title: string; partner_name: string; offering_id: string; percent_off: string; eligibility: 'new_users' | 'everyone';
  new_user_days: string; max_uses: string; starts_at: string; ends_at: string; is_active: boolean; notes: string;
};
const emptyDraft = (): Draft => ({ code: '', title: '', partner_name: '', offering_id: '', percent_off: '', eligibility: 'everyone', new_user_days: '7',
  max_uses: '', starts_at: toLocalInput(new Date().toISOString()), ends_at: '', is_active: true, notes: '' });
const draftOf = (c: DiscountCampaign): Draft => ({ code: c.code, title: c.title, partner_name: c.partner_name ?? '', offering_id: c.offering_id,
  percent_off: c.percent_off == null ? '' : String(c.percent_off), eligibility: c.eligibility, new_user_days: String(c.new_user_days),
  max_uses: c.max_uses == null ? '' : String(c.max_uses), starts_at: toLocalInput(c.starts_at), ends_at: toLocalInput(c.ends_at), is_active: c.is_active, notes: c.notes ?? '' });

/** Validation shared by the form and its tests. Returns an Azerbaijani message or null. */
export function validateDraft(d: Draft, isNew: boolean): string | null {
  if (isNew && !PROMO_CODE_RE.test(d.code)) return 'Kod 3–32 simvol olmalıdır: böyük hərf, rəqəm və "-".';
  if (!d.title.trim()) return 'Paywall-da görünən adı yazın.';
  if (!OFFERING_RE.test(d.offering_id.trim())) return 'RevenueCat offering ID-ni yazın (hərf, rəqəm, "_", "-", ".").';
  const pct = Number(d.percent_off);
  if (d.percent_off && (!Number.isInteger(pct) || pct < 1 || pct > 95)) return 'Endirim faizi 1–95 olmalıdır.';
  const days = Number(d.new_user_days);
  if (d.eligibility === 'new_users' && (!Number.isInteger(days) || days < 1 || days > 90)) return 'Yeni hesab müddəti 1–90 gün olmalıdır.';
  if (d.max_uses && (!Number.isInteger(Number(d.max_uses)) || Number(d.max_uses) < 1)) return 'Limit müsbət tam ədəd olmalıdır.';
  if (d.ends_at && d.starts_at && new Date(d.ends_at) <= new Date(d.starts_at)) return 'Bitmə tarixi başlanğıcdan sonra olmalıdır.';
  return null;
}

function DiscountForm({ campaign, onDone }: { campaign: DiscountCampaign | null; onDone: () => void }) {
  const [d, setD] = useState<Draft>(() => campaign ? draftOf(campaign) : emptyDraft());
  const [busy, setBusy] = useState(false);
  const set = <K extends keyof Draft>(key: K, value: Draft[K]) => setD((prev) => ({ ...prev, [key]: value }));
  const save = async () => {
    const problem = validateDraft(d, !campaign);
    if (problem) { toast.error(problem); return; }
    setBusy(true);
    const payload = { title: d.title.trim(), partner_name: d.partner_name, offering_id: d.offering_id.trim(), percent_off: d.percent_off,
      eligibility: d.eligibility, new_user_days: Number(d.new_user_days) || 7, max_uses: d.max_uses, starts_at: fromLocalInput(d.starts_at),
      ends_at: fromLocalInput(d.ends_at), is_active: d.is_active, notes: d.notes, ...(campaign ? {} : { code: d.code }) };
    const { error } = await promoRpc('discount_admin_save_v1', { p_id: campaign?.id ?? null, p_data: payload });
    setBusy(false);
    if (error) {
      const taken = /duplicate|DISCOUNT_CODE_TAKEN|PROMO_CODE_TAKEN/.test(error.message ?? '');
      toast.error(taken ? 'Bu kod artıq var (endirim və ya QR kampaniyada).' : `Saxlanmadı: ${error.message}`);
      return;
    }
    toast.success('Saxlanıldı');
    onDone();
  };
  return (
    <div className="grid gap-3">
      <div className="grid grid-cols-2 gap-3">
        <div className="grid gap-1.5">
          <Label>Kod</Label>
          <Input value={d.code} disabled={!!campaign} placeholder="LEYLA20" className="font-mono uppercase"
            onChange={(e) => set('code', e.target.value.toUpperCase().replace(/[^A-Z0-9-]/g, '').slice(0, 32))} />
        </div>
        <div className="grid gap-1.5">
          <Label>İnfluenser / partnyor</Label>
          <Input value={d.partner_name} maxLength={120} placeholder="Ad, Instagram səhifəsi" onChange={(e) => set('partner_name', e.target.value)} />
        </div>
      </div>
      <div className="grid gap-1.5">
        <Label>Paywall-da görünən ad</Label>
        <Input value={d.title} maxLength={80} placeholder="Leyla ilə xüsusi qiymət" onChange={(e) => set('title', e.target.value)} />
      </div>
      <div className="grid grid-cols-2 gap-3">
        <div className="grid gap-1.5">
          <Label>RevenueCat offering ID</Label>
          <Input value={d.offering_id} placeholder="influencer_20" className="font-mono" onChange={(e) => set('offering_id', e.target.value.trim().slice(0, 64))} />
        </div>
        <div className="grid gap-1.5">
          <Label>Endirim faizi (yalnız hesabat üçün)</Label>
          <Input type="number" min={1} max={95} value={d.percent_off} placeholder="20" onChange={(e) => set('percent_off', e.target.value)} />
        </div>
      </div>
      <div className="grid grid-cols-2 gap-3">
        <div className="grid gap-1.5">
          <Label>Kim istifadə edə bilər</Label>
          <Select value={d.eligibility} onValueChange={(v) => set('eligibility', v as Draft['eligibility'])}>
            <SelectTrigger><SelectValue /></SelectTrigger>
            <SelectContent>
              <SelectItem value="everyone">Hamı</SelectItem>
              <SelectItem value="new_users">Yalnız yeni hesablar</SelectItem>
            </SelectContent>
          </Select>
        </div>
        <div className="grid gap-1.5">
          <Label>Yeni hesab: son neçə gün</Label>
          <Input type="number" min={1} max={90} value={d.new_user_days} disabled={d.eligibility !== 'new_users'} onChange={(e) => set('new_user_days', e.target.value)} />
        </div>
      </div>
      <div className="grid grid-cols-3 gap-3">
        <div className="grid gap-1.5">
          <Label>Maks. istifadə</Label>
          <Input type="number" min={1} value={d.max_uses} placeholder="Limitsiz" onChange={(e) => set('max_uses', e.target.value)} />
        </div>
        <div className="grid gap-1.5">
          <Label>Başlanğıc</Label>
          <Input type="datetime-local" value={d.starts_at} onChange={(e) => set('starts_at', e.target.value)} />
        </div>
        <div className="grid gap-1.5">
          <Label>Bitmə</Label>
          <Input type="datetime-local" value={d.ends_at} onChange={(e) => set('ends_at', e.target.value)} />
        </div>
      </div>
      <div className="grid gap-1.5">
        <Label>Qeyd (yalnız admin)</Label>
        <Textarea rows={2} value={d.notes} placeholder="Müqavilə, komissiya, paylaşım tarixi…" onChange={(e) => set('notes', e.target.value)} />
      </div>
      <label className="flex items-center gap-2 text-sm"><Switch checked={d.is_active} onCheckedChange={(v) => set('is_active', v)} /> Aktivdir</label>
      <p className="text-xs text-muted-foreground">
        Qiyməti App Store / Google Play müəyyən edir: offering-dəki endirimli məhsullar əvvəlcə mağazalarda və RevenueCat-də yaradılmalıdır,
        sonra REVENUECAT_PRODUCT_PLANS_JSON siyahısına əlavə olunmalıdır. Offering tapılmasa, paywall adi qiyməti göstərir.
        Kodu daxil edən 30 gün ərzində endirimli qiyməti görür. Kod yaradıldıqdan sonra dəyişmir.
      </p>
      <Button onClick={save} disabled={busy}>{busy ? 'Saxlanılır…' : 'Saxla'}</Button>
    </div>
  );
}

function Applications({ campaign }: { campaign: DiscountCampaign }) {
  const { data = [], isLoading } = useQuery({
    queryKey: ['admin-discount-applications', campaign.id],
    queryFn: async () => {
      const { data, error } = await promoRpc('discount_admin_applications_v1', { p_campaign: campaign.id });
      if (error) throw error;
      return (data ?? []) as Application[];
    },
  });
  if (isLoading) return <p className="text-sm text-muted-foreground">Yüklənir…</p>;
  if (!data.length) return <p className="text-sm text-muted-foreground">Hələ heç kim bu kodu daxil etməyib.</p>;
  return (
    <div className="max-h-[50vh] overflow-auto">
      <Table>
        <TableHeader><TableRow><TableHead>İstifadəçi</TableHead><TableHead>Kodu daxil edib</TableHead><TableHead>Alış</TableHead></TableRow></TableHeader>
        <TableBody>
          {data.map((r) => (
            <TableRow key={r.id}>
              <TableCell><div className="font-medium">{r.name || '—'}</div><div className="text-xs text-muted-foreground">{r.email}</div></TableCell>
              <TableCell className="text-xs">{fmt(r.applied_at)}</TableCell>
              <TableCell className="text-xs">{r.purchased_at ? `${PLAN_LABEL[r.plan ?? ''] ?? r.plan ?? ''} · ${fmt(r.purchased_at)}` : '—'}</TableCell>
            </TableRow>
          ))}
        </TableBody>
      </Table>
    </div>
  );
}

export default function AdminDiscountCodes() {
  const client = useQueryClient();
  const [editing, setEditing] = useState<DiscountCampaign | 'new' | null>(null);
  const [users, setUsers] = useState<DiscountCampaign | null>(null);
  const { data = [], isLoading, isFetching, refetch, error } = useQuery({
    queryKey: ['admin-discount-codes'],
    queryFn: async () => {
      const { data, error } = await promoRpc('discount_admin_list_v1');
      if (error) throw error;
      return (data ?? []) as DiscountCampaign[];
    },
  });
  const totals = useMemo(() => ({
    active: data.filter((c) => c.state === 'active').length,
    purchases: data.reduce((n, c) => n + Number(c.purchases), 0),
  }), [data]);
  const toggle = async (c: DiscountCampaign, on: boolean) => {
    const { error } = await promoRpc('discount_admin_save_v1', { p_id: c.id, p_data: { is_active: on } });
    if (error) toast.error(error.message); else void client.invalidateQueries({ queryKey: ['admin-discount-codes'] });
  };
  const copyLink = async (c: DiscountCampaign) => {
    try { await navigator.clipboard.writeText(promoLink(c.code)); toast.success('Link kopyalandı'); } catch { toast.error('Kopyalanmadı'); }
  };
  const done = () => { setEditing(null); void client.invalidateQueries({ queryKey: ['admin-discount-codes'] }); };

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div>
          <h1 className="text-xl font-bold flex items-center gap-2"><BadgePercent className="w-5 h-5" />Endirim kodları</h1>
          <p className="text-sm text-muted-foreground">İnfluenser kodları: endirimli Premium qiyməti və satışların koda bağlanması. {totals.active} aktiv kod, {totals.purchases} alış.</p>
        </div>
        <div className="flex gap-2">
          <Button variant="outline" size="icon" onClick={() => refetch()} aria-label="Yenilə"><RefreshCw className={`w-4 h-4 ${isFetching ? 'animate-spin' : ''}`} /></Button>
          <Button onClick={() => setEditing('new')}><Plus className="w-4 h-4 me-1" />Yeni kod</Button>
        </div>
      </div>

      {error ? <p className="text-sm text-destructive">Yüklənmədi: {(error as Error).message}</p> : null}
      {isLoading ? <p className="text-sm text-muted-foreground">Yüklənir…</p> : !data.length ? (
        <Card><CardContent className="py-10 text-center text-muted-foreground">Hələ endirim kodu yoxdur. "Yeni kod" ilə başlayın.</CardContent></Card>
      ) : (
        <div className="grid gap-3 md:grid-cols-2">
          {data.map((c) => (
            <Card key={c.id}>
              <CardHeader className="pb-2">
                <div className="flex items-start justify-between gap-2">
                  <div>
                    <CardTitle className="text-base">{c.title}</CardTitle>
                    <code className="text-sm font-bold">{c.code}</code>
                    {c.partner_name ? <span className="text-xs text-muted-foreground ms-2">{c.partner_name}</span> : null}
                  </div>
                  <span className={`rounded-md px-2 py-0.5 text-xs font-semibold ${STATE_LABEL[c.state]?.cls ?? ''}`}>{STATE_LABEL[c.state]?.label ?? c.state}</span>
                </div>
              </CardHeader>
              <CardContent className="space-y-3 text-sm">
                <div className="flex flex-wrap gap-1.5">
                  {c.percent_off ? <Badge variant="secondary">-{c.percent_off}%</Badge> : null}
                  <Badge variant="secondary" className="font-mono">{c.offering_id}</Badge>
                  <Badge variant="secondary">{c.eligibility === 'new_users' ? `Yeni hesablar (${c.new_user_days} gün)` : 'Hamı'}</Badge>
                </div>
                <div className="grid grid-cols-2 gap-x-4 gap-y-1">
                  <span>Daxil edib</span><span className="font-semibold text-end">{c.applied}{c.max_uses ? ` / ${c.max_uses}` : ''}</span>
                  <span>Alış</span><span className="font-semibold text-end">{c.purchases} ({conversion(c)}%)</span>
                  <span>Gəlir (ilk ödəniş)</span><span className="font-semibold text-end">{revenueText(c.revenue)}</span>
                  <span>Yenilənmə</span><span className="font-semibold text-end">{c.renewals}</span>
                </div>
                <div className="text-xs text-muted-foreground">{fmt(c.starts_at)} → {c.ends_at ? fmt(c.ends_at) : 'müddətsiz'}</div>
                <div className="flex flex-wrap items-center gap-2">
                  <label className="flex items-center gap-2 me-auto"><Switch checked={c.is_active} onCheckedChange={(v) => toggle(c, v)} />Aktiv</label>
                  <Button size="sm" variant="outline" onClick={() => copyLink(c)}><Copy className="w-4 h-4 me-1" />Link</Button>
                  <Button size="sm" variant="outline" onClick={() => setUsers(c)}><Users className="w-4 h-4 me-1" />{c.applied}</Button>
                  <Button size="sm" variant="outline" onClick={() => setEditing(c)}>Redaktə</Button>
                </div>
              </CardContent>
            </Card>
          ))}
        </div>
      )}

      <Dialog open={editing !== null} onOpenChange={(open) => { if (!open) setEditing(null); }}>
        <DialogContent className="max-w-lg">
          <DialogHeader><DialogTitle>{editing === 'new' ? 'Yeni endirim kodu' : 'Kodu redaktə et'}</DialogTitle></DialogHeader>
          {editing !== null && <DiscountForm key={editing === 'new' ? 'new' : editing.id} campaign={editing === 'new' ? null : editing} onDone={done} />}
        </DialogContent>
      </Dialog>
      <Dialog open={!!users} onOpenChange={(open) => { if (!open) setUsers(null); }}>
        <DialogContent className="max-w-xl">
          <DialogHeader><DialogTitle>{users?.code}: kodu daxil edənlər</DialogTitle></DialogHeader>
          {users && <Applications campaign={users} />}
        </DialogContent>
      </Dialog>
    </div>
  );
}
