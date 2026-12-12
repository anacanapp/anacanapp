import { useEffect, useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { ExternalLink, RefreshCw } from 'lucide-react';
import { toast } from 'sonner';
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Button } from '@/components/ui/button';
import { Switch } from '@/components/ui/switch';
import { Badge } from '@/components/ui/badge';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { supabase } from '@/integrations/supabase/client';
import { smRpc, type SmClient } from '@/lib/supermama/api';
import { SUPERMAMA_FLAG_KEYS, type SupermamaFlagKey, type SupermamaFlags } from '@/lib/supermama/flags';

// Supermama partner integration (docs/SUPERMAMA.md): feature switches (all off by default), CRM staff accounts, medical
// review of courses, expert credential checks and approval of push / banner requests. Partner staff work in the CRM at
// super.anacan.az; this screen is for the Anacan team only (every RPC checks the admin role on the server).

const client = supabase as unknown as SmClient;

export const FLAG_LABELS: Record<SupermamaFlagKey, { label: string; hint: string }> = {
  enabled: { label: 'Bütün inteqrasiya', hint: 'Bağlı olanda heç bir Supermama bölməsi işləmir (tətbiq, CRM-dən göndərilənlər, vidjet).' },
  home_card: { label: 'Ana səhifə kartı', hint: 'Hamilə və ana mərhələsində ana səhifədə tərəfdaş kartı.' },
  services: { label: 'Xidmətlər', hint: 'Tərəfdaş səhifəsində xidmətlər və komanda.' },
  booking: { label: 'Dərs cədvəli və yazılış', hint: 'Cədvəl, yazılış, növbə və ləğv.' },
  requests: { label: 'Müraciət forması', hint: 'Tətbiqdən bir düymə ilə müraciət (razılıq mətni ilə).' },
  courses: { label: 'Video kurslar', hint: 'Kurs səhifəsi, dərslər, kurslarım.' },
  purchase: { label: 'Alış', hint: 'Veb: Epoint kart. Tətbiq: mağaza məhsulları qurulandan sonra.' },
  free_preview: { label: 'Pulsuz baxış', hint: 'Pulsuz işarələnmiş dərslər hamıya açıqdır.' },
  ask_expert: { label: 'Mütəxəssisə sual', hint: 'Sual forması; cavablar CRM-də yazılır.' },
  promo_codes: { label: 'Promo kodlar', hint: 'Veb alışda promo kod (qiymət serverdə hesablanır).' },
  push_campaigns: { label: 'Push sorğuları', hint: 'Tərəfdaş push təklif edir, burada təsdiqlənir.' },
  community_label: { label: 'İcmada "Supermama" nişanı', hint: 'Supermama əməkdaşlarının paylaşımlarında nişan.' },
  banner: { label: 'Banner', hint: 'Təsdiqlənmiş tərəfdaş banneri tərəfdaş səhifəsində.' },
  website_widget: { label: 'Sayt vidjeti', hint: 'Supermama saytındakı müraciət forması (super.anacan.az/widget).' },
};

interface Overview {
  settings: SupermamaFlags;
  staff: Array<{ id: string; user_id: string; email: string | null; role: 'owner' | 'manager' | 'trainer'; display_name: string | null }>;
  courses: Array<{ id: string; title: string; status: string; price: number; medical_reviewer: string | null; medical_reviewed_at: string | null; medical_review_note: string | null; lessons: number; videos: number }>;
  experts: Array<{ id: string; name: string; role: string | null; credentials_checked: boolean; is_active: boolean }>;
  pushes: Array<{ id: string; title: string; body: string; target: string; status: string; send_after: string | null; created_at: string; review_note: string | null }>;
  banners: Array<{ id: string; title: Record<string, string>; subtitle: Record<string, string>; status: string; is_active: boolean; image_url: string | null }>;
  counts: { leads_new: number; orders_paid: number; questions_open: number };
}

const ROLE_LABEL = { owner: 'Sahib', manager: 'Menecer', trainer: 'Təlimçi' } as const;
const fail = (e: unknown) => toast.error(e instanceof Error && e.message !== 'SM_UNAVAILABLE' ? `Alınmadı: ${e.message}` : 'Alınmadı. Yenidən yoxlayın.');

export default function AdminSupermama() {
  const queryClient = useQueryClient();
  const overview = useQuery({ queryKey: ['admin', 'supermama'], queryFn: () => smRpc<Overview>(client, 'supermama_admin_overview_v1'), meta: { persist: false } });
  const reload = () => { void queryClient.invalidateQueries({ queryKey: ['admin', 'supermama'] }); void queryClient.invalidateQueries({ queryKey: ['supermama'] }); };
  const data = overview.data;

  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between gap-2">
        <div>
          <h2 className="text-xl font-bold">Supermama</h2>
          <p className="text-sm text-muted-foreground">Tərəfdaş studiya. Hər funksiya ayrıca açılır; hamısı bağlı başlayır.</p>
        </div>
        <div className="flex gap-2">
          <Button variant="outline" size="sm" asChild><a href="https://super.anacan.az" target="_blank" rel="noreferrer"><ExternalLink className="w-4 h-4 mr-1" />CRM</a></Button>
          <Button variant="outline" size="sm" onClick={() => void overview.refetch()}><RefreshCw className="w-4 h-4" /></Button>
        </div>
      </div>
      {overview.isError && <p className="text-sm text-destructive">Yüklənmədi.</p>}
      {data && (
        <>
          <div className="flex gap-2 flex-wrap text-sm">
            <Badge variant="secondary">Yeni müraciət: {data.counts.leads_new}</Badge>
            <Badge variant="secondary">Ödənilmiş sifariş: {data.counts.orders_paid}</Badge>
            <Badge variant="secondary">Cavabsız sual: {data.counts.questions_open}</Badge>
          </div>
          <Flags settings={data.settings} onSaved={reload} />
          <Staff staff={data.staff} onSaved={reload} />
          <Courses courses={data.courses} onSaved={reload} />
          <Experts experts={data.experts} onSaved={reload} />
          <Requests pushes={data.pushes} banners={data.banners} onSaved={reload} />
        </>
      )}
    </div>
  );
}

function Flags({ settings, onSaved }: { settings: SupermamaFlags; onSaved: () => void }) {
  const [draft, setDraft] = useState<SupermamaFlags>(settings);
  const [busy, setBusy] = useState(false);
  useEffect(() => setDraft(settings), [settings]);
  const dirty = SUPERMAMA_FLAG_KEYS.some((k) => draft[k] !== settings[k]);
  const save = async () => {
    setBusy(true);
    try { await smRpc(client, 'supermama_admin_set_flags_v1', { p: draft }); toast.success('Yadda saxlanıldı'); onSaved(); } catch (e) { fail(e); }
    setBusy(false);
  };
  return (
    <Card>
      <CardHeader><CardTitle className="text-base">Funksiyalar</CardTitle></CardHeader>
      <CardContent className="space-y-3">
        {SUPERMAMA_FLAG_KEYS.map((key) => (
          <div key={key} className={`flex items-start justify-between gap-3 ${key !== 'enabled' && !draft.enabled ? 'opacity-60' : ''}`}>
            <div>
              <p className="text-sm font-medium">{FLAG_LABELS[key].label}</p>
              <p className="text-xs text-muted-foreground">{FLAG_LABELS[key].hint}</p>
            </div>
            <Switch checked={draft[key]} aria-label={FLAG_LABELS[key].label} onCheckedChange={(v) => setDraft((d) => ({ ...d, [key]: v }))} />
          </div>
        ))}
        <Button disabled={!dirty || busy} onClick={() => void save()}>Yadda saxla</Button>
      </CardContent>
    </Card>
  );
}

function Staff({ staff, onSaved }: { staff: Overview['staff']; onSaved: () => void }) {
  const [email, setEmail] = useState('');
  const [name, setName] = useState('');
  const [role, setRole] = useState<'owner' | 'manager' | 'trainer'>('manager');
  const [busy, setBusy] = useState(false);
  const change = async (address: string, add: boolean, r = role, display = name) => {
    setBusy(true);
    try {
      const result = await smRpc<{ ok: boolean; error?: string }>(client, 'supermama_admin_set_staff_v1', { p_email: address, p_role: r, p_add: add, p_display_name: display || null });
      if (!result.ok) toast.error(result.error === 'no_account' ? 'Bu e-poçtla Anacan hesabı yoxdur. Əvvəlcə tətbiqdə qeydiyyatdan keçsin.' : 'Alınmadı.');
      else { toast.success(add ? 'Əlavə olundu' : 'Silindi'); setEmail(''); setName(''); onSaved(); }
    } catch (e) { fail(e); }
    setBusy(false);
  };
  return (
    <Card>
      <CardHeader><CardTitle className="text-base">CRM əməkdaşları</CardTitle></CardHeader>
      <CardContent className="space-y-3">
        <p className="text-xs text-muted-foreground">Əməkdaş öz Anacan hesabı ilə super.anacan.az-a daxil olur. Təlimçi yalnız cədvəli görür; müştəri və satışlar sahib və menecerə açıqdır.</p>
        <div className="grid gap-2 sm:grid-cols-[1fr_1fr_140px_auto]">
          <Input placeholder="E-poçt" value={email} onChange={(e) => setEmail(e.target.value)} />
          <Input placeholder="Ad (istəyə görə)" value={name} onChange={(e) => setName(e.target.value)} />
          <Select value={role} onValueChange={(v) => setRole(v as typeof role)}>
            <SelectTrigger><SelectValue /></SelectTrigger>
            <SelectContent>{(Object.keys(ROLE_LABEL) as Array<keyof typeof ROLE_LABEL>).map((r) => <SelectItem key={r} value={r}>{ROLE_LABEL[r]}</SelectItem>)}</SelectContent>
          </Select>
          <Button disabled={busy || !email.includes('@')} onClick={() => void change(email.trim(), true)}>Əlavə et</Button>
        </div>
        {staff.length === 0 && <p className="text-sm text-muted-foreground">Hələ əməkdaş yoxdur.</p>}
        {staff.map((s) => (
          <div key={s.id} className="flex items-center justify-between gap-2 text-sm border-t pt-2">
            <span>{s.display_name ? `${s.display_name} · ` : ''}{s.email ?? s.user_id} <Badge variant="outline">{ROLE_LABEL[s.role]}</Badge></span>
            {s.email && <Button variant="ghost" size="sm" disabled={busy} onClick={() => void change(s.email!, false)}>Sil</Button>}
          </div>
        ))}
      </CardContent>
    </Card>
  );
}

function Courses({ courses, onSaved }: { courses: Overview['courses']; onSaved: () => void }) {
  const [reviewer, setReviewer] = useState<Record<string, string>>({});
  const review = async (id: string, approved: boolean) => {
    try {
      await smRpc(client, 'supermama_admin_course_review_v1', { p_course: id, p_reviewer: reviewer[id] ?? '', p_note: null, p_approved: approved });
      toast.success(approved ? 'Tibbi rəy qeyd olundu' : 'Rəy götürüldü, kurs dərcdən çıxarıldı'); onSaved();
    } catch (e) { fail(e); }
  };
  return (
    <Card>
      <CardHeader><CardTitle className="text-base">Video kurslar: tibbi rəy</CardTitle></CardHeader>
      <CardContent className="space-y-3">
        <p className="text-xs text-muted-foreground">Kurs tibbi rəyçi qeyd olunmadan dərc edilə bilməz. Rəyçi: {'{{NEEDED: medical reviewer}}'}.</p>
        {courses.map((c) => (
          <div key={c.id} className="border-t pt-2 space-y-2 text-sm">
            <div className="flex flex-wrap items-center gap-2">
              <b>{c.title}</b><Badge variant="outline">{c.status}</Badge>
              <span className="text-muted-foreground">{c.lessons} dərs · {c.videos} video · {Number(c.price).toFixed(2)} ₼</span>
            </div>
            {c.medical_reviewer
              ? <div className="flex items-center gap-2"><span>Rəyçi: {c.medical_reviewer}</span><Button variant="ghost" size="sm" onClick={() => void review(c.id, false)}>Rəyi götür</Button></div>
              : <div className="flex gap-2"><Input placeholder="Rəyçinin adı və ixtisası" value={reviewer[c.id] ?? ''} onChange={(e) => setReviewer((r) => ({ ...r, [c.id]: e.target.value }))} />
                  <Button disabled={(reviewer[c.id] ?? '').trim().length < 2} onClick={() => void review(c.id, true)}>Təsdiqlə</Button></div>}
          </div>
        ))}
      </CardContent>
    </Card>
  );
}

function Experts({ experts, onSaved }: { experts: Overview['experts']; onSaved: () => void }) {
  if (!experts.length) return null;
  const toggle = async (id: string, checked: boolean) => {
    try { await smRpc(client, 'supermama_admin_expert_check_v1', { p_expert: id, p_checked: checked }); onSaved(); } catch (e) { fail(e); }
  };
  return (
    <Card>
      <CardHeader><CardTitle className="text-base">Mütəxəssislərin sənədləri</CardTitle></CardHeader>
      <CardContent className="space-y-2">
        {experts.map((e) => (
          <div key={e.id} className="flex items-center justify-between text-sm">
            <span>{e.name}{e.role ? ` · ${e.role}` : ''}{!e.is_active && ' (gizli)'}</span>
            <label className="flex items-center gap-2 text-xs">Sənədlər yoxlanılıb<Switch checked={e.credentials_checked} onCheckedChange={(v) => void toggle(e.id, v)} /></label>
          </div>
        ))}
      </CardContent>
    </Card>
  );
}

function Requests({ pushes, banners, onSaved }: { pushes: Overview['pushes']; banners: Overview['banners']; onSaved: () => void }) {
  const pushReview = async (id: string, status: 'approved' | 'rejected' | 'sent') => {
    try { await smRpc(client, 'supermama_admin_push_review_v1', { p_id: id, p_status: status, p_note: null }); onSaved(); } catch (e) { fail(e); }
  };
  const bannerReview = async (id: string, approved: boolean) => {
    try { await smRpc(client, 'supermama_admin_banner_review_v1', { p_id: id, p_approved: approved }); onSaved(); } catch (e) { fail(e); }
  };
  return (
    <Card>
      <CardHeader><CardTitle className="text-base">Push və banner sorğuları</CardTitle></CardHeader>
      <CardContent className="space-y-3 text-sm">
        <p className="text-xs text-muted-foreground">Təsdiqlənmiş push Admin › Push bildirişləri bölməsindən göndərilir, sonra burada "Göndərildi" qeyd olunur.</p>
        {!pushes.length && !banners.length && <p className="text-muted-foreground">Sorğu yoxdur.</p>}
        {pushes.map((p) => (
          <div key={p.id} className="border-t pt-2 space-y-1">
            <div className="flex items-center gap-2"><b>{p.title}</b><Badge variant="outline">{p.status}</Badge></div>
            <p>{p.body}</p>
            {(p.status === 'pending' || p.status === 'approved') && (
              <div className="flex gap-2">
                {p.status === 'pending' && <Button size="sm" onClick={() => void pushReview(p.id, 'approved')}>Təsdiqlə</Button>}
                {p.status === 'approved' && <Button size="sm" onClick={() => void pushReview(p.id, 'sent')}>Göndərildi</Button>}
                <Button size="sm" variant="ghost" onClick={() => void pushReview(p.id, 'rejected')}>Rədd et</Button>
              </div>
            )}
          </div>
        ))}
        {banners.map((b) => (
          <div key={b.id} className="border-t pt-2 space-y-1">
            <div className="flex items-center gap-2"><b>{b.title?.az}</b><Badge variant="outline">{b.status}</Badge>{b.is_active && <Badge>aktiv</Badge>}</div>
            {b.subtitle?.az && <p>{b.subtitle.az}</p>}
            {b.status === 'pending' && (
              <div className="flex gap-2">
                <Button size="sm" onClick={() => void bannerReview(b.id, true)}>Təsdiqlə</Button>
                <Button size="sm" variant="ghost" onClick={() => void bannerReview(b.id, false)}>Rədd et</Button>
              </div>
            )}
          </div>
        ))}
      </CardContent>
    </Card>
  );
}
