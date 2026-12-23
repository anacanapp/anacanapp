import { useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { QRCodeCanvas } from 'qrcode.react';
import { Building2, Plus, RefreshCw } from 'lucide-react';
import { toast } from 'sonner';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Button } from '@/components/ui/button';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import { Badge } from '@/components/ui/badge';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table';
import { promoRpc } from '@/lib/promo';

// Korporativ: employer accounts, HR users, join codes and business-page requests (20261202120000_corporate_program.sql).
// HR sees its own panel at anacan.az/website/biznes/panel/index.html; this screen is for the Anacan team.
type Pkg = 'basic' | 'family_friendly' | 'custom';
type Status = 'active' | 'paused' | 'ended';
export interface CorpAccount {
  id: string; name: string; email_domains: string[]; seats: number; package: Pkg; starts_at: string; ends_at: string;
  status: Status; notes: string | null; live: boolean; active: number; admins: { user_id: string; email: string | null }[]; codes: number;
}
interface CorpCode { id: string; code: string; label: string | null; is_active: boolean; max_uses: number | null; uses: number }
interface Lead {
  id: string; company: string; name: string; role: string | null; email: string; phone: string | null; company_size: string | null;
  wants_meeting: boolean; preferred_time: string | null; message: string | null; language: string; status: LeadStatus; notified: boolean; created_at: string;
}
type LeadStatus = 'new' | 'contacted' | 'meeting' | 'won' | 'lost';

export const PACKAGE_LABEL: Record<Pkg, string> = { basic: 'Əsas', family_friendly: 'Ailəyə dost iş yeri', custom: 'Xüsusi əməkdaşlıq' };
const STATUS_LABEL: Record<Status, string> = { active: 'Aktiv', paused: 'Dayandırılıb', ended: 'Bitib' };
const LEAD_LABEL: Record<LeadStatus, string> = { new: 'Yeni', contacted: 'Əlaqə saxlanıldı', meeting: 'Görüş', won: 'Müqavilə', lost: 'Alınmadı' };
export const corpLink = (code: string) => `https://app.anacan.az/sirket/${encodeURIComponent(code)}`;
const day = (v: string | null) => v ? new Date(v).toLocaleDateString('az-AZ', { dateStyle: 'medium' }) : '—';
const dateInput = (v: string | null) => v ? v.slice(0, 10) : '';
const errText = (message: string) => message.includes('CORP_DOMAIN_INVALID') ? 'Domen düzgün deyil və ya pulsuz poçt domenidir (gmail.com və s.).'
  : message.includes('duplicate') ? 'Bu kod artıq var.' : 'Alınmadı. Yenidən yoxlayın.';

type Draft = { id?: string; name: string; domains: string; seats: string; package: Pkg; starts_at: string; ends_at: string; status: Status; notes: string };
const emptyDraft = (): Draft => {
  const now = new Date();
  const end = new Date(now); end.setFullYear(end.getFullYear() + 1);
  return { name: '', domains: '', seats: '50', package: 'family_friendly', starts_at: now.toISOString().slice(0, 10), ends_at: end.toISOString().slice(0, 10), status: 'active', notes: '' };
};
const draftOf = (a: CorpAccount): Draft => ({ id: a.id, name: a.name, domains: a.email_domains.join(', '), seats: String(a.seats), package: a.package,
  starts_at: dateInput(a.starts_at), ends_at: dateInput(a.ends_at), status: a.status, notes: a.notes ?? '' });

/** Validation shared by the form and its tests. Returns an Azerbaijani message or null. */
export function validateCorpDraft(d: Draft): string | null {
  if (!d.name.trim()) return 'Şirkətin adını yazın.';
  const seats = Number(d.seats);
  if (!Number.isInteger(seats) || seats < 1 || seats > 100000) return 'Yer sayı 1–100000 arası tam ədəd olmalıdır.';
  if (!d.starts_at || !d.ends_at || d.ends_at <= d.starts_at) return 'Bitmə tarixi başlanğıcdan sonra olmalıdır.';
  const bad = d.domains.split(/[\s,;]+/).filter(Boolean).find((x) => !/^[a-z0-9-]+(\.[a-z0-9-]+)+$/i.test(x));
  return bad ? `Domen düzgün deyil: ${bad}` : null;
}

export default function AdminCorporate() {
  const [tab, setTab] = useState<'accounts' | 'leads'>('accounts');
  return (
    <div className="space-y-4">
      <div className="flex items-center gap-2">
        <Building2 className="h-5 w-5" />
        <h2 className="text-xl font-bold">Korporativ proqram</h2>
      </div>
      <div className="flex gap-2">
        <Button variant={tab === 'accounts' ? 'default' : 'outline'} onClick={() => setTab('accounts')}>Şirkətlər</Button>
        <Button variant={tab === 'leads' ? 'default' : 'outline'} onClick={() => setTab('leads')}>Müraciətlər</Button>
      </div>
      {tab === 'accounts' ? <Accounts /> : <Leads />}
    </div>
  );
}

function Accounts() {
  const client = useQueryClient();
  const list = useQuery({
    queryKey: ['admin-corporate'], queryFn: async () => {
      const { data, error } = await promoRpc('corporate_admin_list_v1');
      if (error) throw new Error(error.message);
      return (data ?? []) as CorpAccount[];
    },
  });
  const [draft, setDraft] = useState<Draft | null>(null);
  const [open, setOpen] = useState<CorpAccount | null>(null);
  const [busy, setBusy] = useState(false);
  const refresh = () => client.invalidateQueries({ queryKey: ['admin-corporate'] });

  const save = async () => {
    if (!draft) return;
    const problem = validateCorpDraft(draft);
    if (problem) { toast.error(problem); return; }
    setBusy(true);
    const { error } = await promoRpc('corporate_admin_save_v1', { p: {
      id: draft.id ?? '', name: draft.name.trim(), email_domains: draft.domains.split(/[\s,;]+/).filter(Boolean).map((x) => x.toLowerCase()),
      seats: Number(draft.seats), package: draft.package, starts_at: new Date(draft.starts_at).toISOString(),
      ends_at: new Date(`${draft.ends_at}T23:59:59`).toISOString(), status: draft.status, notes: draft.notes,
    } });
    setBusy(false);
    if (error) { toast.error(errText(error.message)); return; }
    toast.success('Yadda saxlanıldı'); setDraft(null); void refresh();
  };
  const reconcile = async () => {
    const { data, error } = await promoRpc('corporate_reconcile_v1');
    if (error) toast.error(errText(error.message)); else toast.success(`${Number(data ?? 0)} üzv yeniləndi`);
    void refresh();
  };

  return (
    <Card>
      <CardHeader className="flex flex-row items-center justify-between gap-2">
        <CardTitle>Şirkətlər</CardTitle>
        <div className="flex gap-2">
          <Button variant="outline" size="sm" onClick={reconcile}><RefreshCw className="mr-1 h-4 w-4" />Premium-u yenilə</Button>
          <Button size="sm" onClick={() => setDraft(emptyDraft())}><Plus className="mr-1 h-4 w-4" />Yeni şirkət</Button>
        </div>
      </CardHeader>
      <CardContent>
        {list.isLoading ? <p className="text-sm text-muted-foreground">Yüklənir…</p> : list.error ? <p className="text-sm text-destructive">{String(list.error.message)}</p> : (
          <Table>
            <TableHeader><TableRow>
              <TableHead>Şirkət</TableHead><TableHead>Paket</TableHead><TableHead>Qoşulub / yer</TableHead><TableHead>Müddət</TableHead><TableHead>Vəziyyət</TableHead><TableHead />
            </TableRow></TableHeader>
            <TableBody>
              {(list.data ?? []).map((a) => (
                <TableRow key={a.id}>
                  <TableCell><div className="font-semibold">{a.name}</div><div className="text-xs text-muted-foreground">{a.email_domains.join(', ') || 'domen yoxdur'}</div></TableCell>
                  <TableCell>{PACKAGE_LABEL[a.package]}</TableCell>
                  <TableCell>{a.active} / {a.seats}</TableCell>
                  <TableCell className="text-xs">{day(a.starts_at)} – {day(a.ends_at)}</TableCell>
                  <TableCell><Badge variant={a.live ? 'default' : 'secondary'}>{a.live ? 'İşləyir' : STATUS_LABEL[a.status]}</Badge></TableCell>
                  <TableCell className="space-x-1 whitespace-nowrap text-right">
                    <Button size="sm" variant="outline" onClick={() => setOpen(a)}>Kodlar və İR</Button>
                    <Button size="sm" variant="ghost" onClick={() => setDraft(draftOf(a))}>Redaktə</Button>
                  </TableCell>
                </TableRow>
              ))}
              {list.data?.length === 0 && <TableRow><TableCell colSpan={6} className="text-sm text-muted-foreground">Hələ şirkət yoxdur.</TableCell></TableRow>}
            </TableBody>
          </Table>
        )}
      </CardContent>

      <Dialog open={!!draft} onOpenChange={(v) => { if (!v) setDraft(null); }}>
        <DialogContent className="max-w-lg">
          <DialogHeader><DialogTitle>{draft?.id ? 'Şirkəti redaktə et' : 'Yeni şirkət'}</DialogTitle></DialogHeader>
          {draft && (
            <div className="grid gap-3">
              <div><Label>Ad</Label><Input value={draft.name} onChange={(e) => setDraft({ ...draft, name: e.target.value })} /></div>
              <div><Label>İş e-poçtu domenləri (vergüllə)</Label><Input value={draft.domains} placeholder="sirket.az, sirket.com" onChange={(e) => setDraft({ ...draft, domains: e.target.value })} /></div>
              <div className="grid grid-cols-2 gap-3">
                <div><Label>Yer sayı</Label><Input inputMode="numeric" value={draft.seats} onChange={(e) => setDraft({ ...draft, seats: e.target.value.replace(/\D/g, '') })} /></div>
                <div><Label>Paket</Label>
                  <Select value={draft.package} onValueChange={(v) => setDraft({ ...draft, package: v as Pkg })}>
                    <SelectTrigger><SelectValue /></SelectTrigger>
                    <SelectContent>{(Object.keys(PACKAGE_LABEL) as Pkg[]).map((k) => <SelectItem key={k} value={k}>{PACKAGE_LABEL[k]}</SelectItem>)}</SelectContent>
                  </Select>
                </div>
                <div><Label>Başlanğıc</Label><Input type="date" value={draft.starts_at} onChange={(e) => setDraft({ ...draft, starts_at: e.target.value })} /></div>
                <div><Label>Bitmə</Label><Input type="date" value={draft.ends_at} onChange={(e) => setDraft({ ...draft, ends_at: e.target.value })} /></div>
              </div>
              <div><Label>Vəziyyət</Label>
                <Select value={draft.status} onValueChange={(v) => setDraft({ ...draft, status: v as Status })}>
                  <SelectTrigger><SelectValue /></SelectTrigger>
                  <SelectContent>{(Object.keys(STATUS_LABEL) as Status[]).map((k) => <SelectItem key={k} value={k}>{STATUS_LABEL[k]}</SelectItem>)}</SelectContent>
                </Select>
              </div>
              <div><Label>Qeyd (yalnız komanda üçün)</Label><Textarea value={draft.notes} onChange={(e) => setDraft({ ...draft, notes: e.target.value })} /></div>
              <p className="text-xs text-muted-foreground">Dayandırmaq və ya bitirmək bütün işçilərin şirkət Premium-unu dərhal bağlayır. Tarixi uzatmaq hamısına tətbiq olunur.</p>
              <Button onClick={save} disabled={busy}>{busy ? 'Saxlanılır…' : 'Yadda saxla'}</Button>
            </div>
          )}
        </DialogContent>
      </Dialog>
      {open && <AccountDetail account={open} onClose={() => { setOpen(null); void refresh(); }} />}
    </Card>
  );
}

function AccountDetail({ account, onClose }: { account: CorpAccount; onClose: () => void }) {
  const client = useQueryClient();
  const key = ['admin-corporate-overview', account.id];
  const overview = useQuery({
    queryKey: key, queryFn: async () => {
      const { data, error } = await promoRpc('corporate_hr_overview_v1', { p_account: account.id });
      if (error) throw new Error(error.message);
      return data as { codes: CorpCode[] };
    },
  });
  const [code, setCode] = useState('');
  const [label, setLabel] = useState('');
  const [limit, setLimit] = useState('');
  const [hr, setHr] = useState('');
  const [qr, setQr] = useState<string | null>(null);
  const refresh = () => client.invalidateQueries({ queryKey: key });

  const addCode = async () => {
    const { error } = await promoRpc('corporate_admin_code_create_v1', { p_account: account.id, p_code: code.trim().toUpperCase(), p_label: label, p_max_uses: limit ? Number(limit) : null });
    if (error) { toast.error(errText(error.message)); return; }
    setCode(''); setLabel(''); setLimit(''); void refresh();
  };
  const toggle = async (c: CorpCode) => {
    const { error } = await promoRpc('corporate_hr_code_toggle_v1', { p_code: c.id, p_active: !c.is_active });
    if (error) toast.error(errText(error.message)); else void refresh();
  };
  const setHrUser = async (add: boolean, email = hr) => {
    const { data, error } = await promoRpc('corporate_admin_set_hr_v1', { p_account: account.id, p_email: email, p_add: add });
    if (error) { toast.error(errText(error.message)); return; }
    if ((data as { ok?: boolean })?.ok === false) { toast.error('Bu e-poçtla Anacan hesabı yoxdur. Əvvəlcə İR işçisi qeydiyyatdan keçməlidir.'); return; }
    toast.success(add ? 'İR istifadəçisi əlavə olundu' : 'Silindi'); setHr(''); onClose();
  };

  return (
    <Dialog open onOpenChange={(v) => { if (!v) onClose(); }}>
      <DialogContent className="max-h-[90vh] max-w-2xl overflow-y-auto">
        <DialogHeader><DialogTitle>{account.name}</DialogTitle></DialogHeader>
        <section className="space-y-2">
          <h3 className="font-semibold">İnsan resursları istifadəçiləri</h3>
          <p className="text-xs text-muted-foreground">Panel: anacan.az/website/biznes/panel/index.html. Yalnız ümumi sayları və anonim hesabatı görür.</p>
          {account.admins.map((h) => (
            <div key={h.user_id} className="flex items-center justify-between text-sm">
              <span>{h.email ?? h.user_id}</span>
              {h.email && <Button size="sm" variant="ghost" onClick={() => setHrUser(false, h.email!)}>Sil</Button>}
            </div>
          ))}
          <div className="flex gap-2">
            <Input value={hr} placeholder="hr@sirket.az (Anacan hesabının e-poçtu)" onChange={(e) => setHr(e.target.value)} />
            <Button onClick={() => setHrUser(true)} disabled={!hr.includes('@')}>Əlavə et</Button>
          </div>
        </section>
        <section className="space-y-2">
          <h3 className="font-semibold">Qoşulma kodları</h3>
          <div className="grid grid-cols-[1fr_1fr_90px_auto] gap-2">
            <Input value={code} placeholder="Kod (boş: avtomatik)" onChange={(e) => setCode(e.target.value.toUpperCase().replace(/[^A-Z0-9-]/g, '').slice(0, 32))} />
            <Input value={label} placeholder="Qeyd (məs. Bakı ofisi)" onChange={(e) => setLabel(e.target.value)} />
            <Input value={limit} inputMode="numeric" placeholder="Limit" onChange={(e) => setLimit(e.target.value.replace(/\D/g, ''))} />
            <Button onClick={addCode}><Plus className="h-4 w-4" /></Button>
          </div>
          <Table>
            <TableHeader><TableRow><TableHead>Kod</TableHead><TableHead>Qeyd</TableHead><TableHead>İstifadə</TableHead><TableHead /></TableRow></TableHeader>
            <TableBody>
              {(overview.data?.codes ?? []).map((c) => (
                <TableRow key={c.id}>
                  <TableCell className="font-mono">{c.code}</TableCell>
                  <TableCell>{c.label ?? '—'}</TableCell>
                  <TableCell>{c.uses}{c.max_uses ? ` / ${c.max_uses}` : ''}</TableCell>
                  <TableCell className="space-x-1 whitespace-nowrap text-right">
                    <Button size="sm" variant="outline" onClick={() => setQr(c.code)}>QR</Button>
                    <Button size="sm" variant="ghost" onClick={() => toggle(c)}>{c.is_active ? 'Söndür' : 'Aktiv et'}</Button>
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </section>
        {qr && (
          <div className="flex flex-col items-center gap-2 rounded-xl border p-4">
            <QRCodeCanvas value={corpLink(qr)} size={1024} level="M" marginSize={2} style={{ width: 200, height: 200 }} />
            <code className="text-xs">{corpLink(qr)}</code>
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}

function Leads() {
  const client = useQueryClient();
  const leads = useQuery({
    queryKey: ['admin-business-leads'], queryFn: async () => {
      const { data, error } = await promoRpc('corporate_admin_leads_v1', { p_limit: 300 });
      if (error) throw new Error(error.message);
      return (data ?? []) as Lead[];
    },
  });
  const setStatus = async (id: string, status: LeadStatus) => {
    const { error } = await promoRpc('corporate_admin_lead_status_v1', { p_id: id, p_status: status });
    if (error) toast.error(errText(error.message)); else void client.invalidateQueries({ queryKey: ['admin-business-leads'] });
  };
  return (
    <Card>
      <CardHeader><CardTitle>Saytdan gələn müraciətlər</CardTitle></CardHeader>
      <CardContent className="space-y-3">
        {leads.isLoading && <p className="text-sm text-muted-foreground">Yüklənir…</p>}
        {leads.data?.length === 0 && <p className="text-sm text-muted-foreground">Hələ müraciət yoxdur.</p>}
        {(leads.data ?? []).map((l) => (
          <div key={l.id} className="rounded-xl border p-3 text-sm">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div><span className="font-semibold">{l.company}</span> · {l.name}{l.role ? `, ${l.role}` : ''}</div>
              <Select value={l.status} onValueChange={(v) => setStatus(l.id, v as LeadStatus)}>
                <SelectTrigger className="h-8 w-44"><SelectValue /></SelectTrigger>
                <SelectContent>{(Object.keys(LEAD_LABEL) as LeadStatus[]).map((k) => <SelectItem key={k} value={k}>{LEAD_LABEL[k]}</SelectItem>)}</SelectContent>
              </Select>
            </div>
            <div className="mt-1 text-muted-foreground">
              <a className="underline" href={`mailto:${l.email}`}>{l.email}</a>{l.phone ? ` · ${l.phone}` : ''}{l.company_size ? ` · ${l.company_size} işçi` : ''} · {l.language.toUpperCase()} · {day(l.created_at)}
              {!l.notified && ' · məktub getmədi'}
            </div>
            {l.wants_meeting && <div className="mt-1 font-medium">Görüş istəyir{l.preferred_time ? `: ${l.preferred_time}` : ''}</div>}
            {l.message && <p className="mt-1 whitespace-pre-wrap">{l.message}</p>}
          </div>
        ))}
      </CardContent>
    </Card>
  );
}
