import { useState } from 'react';
import { keepPreviousData, useQuery, useQueryClient } from '@tanstack/react-query';
import { Ban, Crown, Eye, Power, ShieldCheck, ShieldOff, UserMinus, Users } from 'lucide-react';
import { supabase } from '@/integrations/supabase/client';
import { useAuth } from '@/hooks/useAuth';
import { useToast } from '@/hooks/use-toast';
import { MODERATOR_REASONS, moderatorError, moderatorReason } from '@/lib/moderator';
import {
  Avatar, Btn, DataTable, Field, FilterChips, Notice, Page, PageHeader, SearchInput, Section, SelectFilter, SideDrawer, StatusPill, Toolbar,
  fmtDate, fmtDateTime, fmtNumber, useAdminConfirm, type Column, type RowAction,
} from './kit';

// Community groups (migration 20261212200000_admin_community_groups): every group with its founder and live
// counts, each group's people, and separate or combined blocks: from the group (admin RPC, same rules as the
// founder's own block), from the community and from the whole app (existing moderator_user_action_v1).

export interface GroupFounder { id: string; name: string | null; email: string | null; avatar_url: string | null; is_member?: boolean }
export interface AdminGroup {
  id: string; name: string; name_en: string | null; icon_emoji: string | null; chat_visibility: 'public' | 'private' | null; discovery_language: string | null;
  is_active: boolean; is_auto_join: boolean; created_at: string; member_count: number; stored_member_count: number | null; admin_count: number;
  message_count: number; last_message_at: string | null; blocked_count: number; pending_count: number; founder: GroupFounder | null;
}
export interface Restriction { id: string; scope: 'community' | 'full'; expires_at: string | null; created_at: string; legacy: boolean }
export interface GroupPerson {
  user_id: string; name: string | null; email: string | null; avatar_url: string | null; is_member: boolean; role: 'member' | 'admin' | null;
  joined_at: string | null; is_founder: boolean; access_state: 'blocked' | 'requested' | 'invited' | 'removed' | 'closed' | null;
  is_app_admin: boolean; is_moderator: boolean; restrictions: Restriction[];
}
interface GroupPage { items: AdminGroup[]; total: number; languages: string[]; summary: { groups: number; active: number; inactive: number } }
interface MembersPage { items: GroupPerson[]; total: number; group: { id: string; name: string; member_count: number; message_count: number; founder: GroupFounder | null } }
interface RpcError { code?: string; message?: string }
type RpcCall = (fn: string, args?: Record<string, unknown>) => PromiseLike<{ data: unknown; error: RpcError | null }>;

const PAGE = 25;
const MAX_DAYS = 30; // moderator_user_action_v1 accepts 60 s .. 30 days, or no end date for admins.
export type Scope = 'group' | 'community' | 'full';
export const SCOPE_LABEL: Record<Scope, string> = { group: 'Qrup', community: 'Cəmiyyət', full: 'Tətbiq' };
const VISIBILITY: Record<string, string> = { public: 'Açıq', private: 'Qapalı' };
const ACCESS: Record<string, { label: string; tone: 'danger' | 'warning' | 'info' | 'neutral' }> = {
  blocked: { label: 'Qrupda bloklanıb', tone: 'danger' }, requested: { label: 'Qoşulmaq istəyir', tone: 'warning' },
  invited: { label: 'Dəvət olunub', tone: 'info' }, removed: { label: 'Çıxarılıb', tone: 'neutral' }, closed: { label: 'Qrup bağlanıb', tone: 'neutral' },
};

const rpc = async <T,>(fn: string, args: Record<string, unknown>): Promise<T> => {
  const { data, error } = await (supabase.rpc as unknown as RpcCall)(fn, args);
  if (error) throw error;
  return data as T;
};

/** Azerbaijani text for the server's error codes. */
export function groupErrorText(error: unknown): string {
  const value = error as RpcError | null; const text = `${value?.code ?? ''} ${value?.message ?? ''}`;
  if (/PGRST202|42883|could not find the function/i.test(text)) return 'Server hissəsi hələ yenilənməyib (miqrasiya tətbiq olunmayıb).';
  if (/ADMIN_REQUIRED/.test(text)) return 'Bu əməliyyat yalnız adminlər üçündür.';
  if (/ADMIN_SELF_ACTION/.test(text)) return 'Özünüzü bloklaya bilməzsiniz.';
  if (/ADMIN_GROUP_FOUNDER_ROLE/.test(text)) return 'Qurucunun rolu dəyişdirilə bilməz. Onu qrupdan çıxarın və ya bloklayın.';
  if (/ADMIN_GROUP_MEMBERSHIP_REQUIRED/.test(text)) return 'İstifadəçi bu qrupun üzvü deyil.';
  if (/ADMIN_GROUP_UNAVAILABLE/.test(text)) return 'Qrup tapılmadı.';
  if (/ADMIN_USER_UNAVAILABLE|MODERATOR_USER_UNAVAILABLE/.test(text)) return 'İstifadəçi tapılmadı.';
  if (/MODERATOR_PROTECTED_ACCOUNT/.test(text)) return 'Tətbiq adminini cəmiyyətdən və ya tətbiqdən bloklamaq olmaz.';
  return moderatorError(error, 'az');
}

export interface SanctionPlan { scopes: Scope[]; days: number | null; reason: string; detail: string }
export interface SanctionStep { scope: Scope; fn: string; args: Record<string, unknown> }

/** The RPC calls for one combined block, group first. `days` null means without an end date. */
export function planSanctions(groupId: string, userId: string, plan: SanctionPlan, requestId: () => string = () => crypto.randomUUID()): SanctionStep[] {
  const seconds = plan.days === null ? null : Math.min(Math.max(Math.round(plan.days), 1), MAX_DAYS) * 86_400;
  return (['group', 'community', 'full'] as Scope[]).filter(scope => plan.scopes.includes(scope)).map(scope => scope === 'group'
    ? { scope, fn: 'admin_community_group_member_action_v1', args: { p_group: groupId, p_user: userId, p_action: 'block', p_reason: plan.reason, p_request: requestId() } }
    : { scope, fn: 'moderator_user_action_v1', args: { p_user: userId, p_action: 'restrict', p_reason: plan.reason, p_detail: plan.detail.trim(),
      p_options: { scope, seconds }, p_request: requestId() } });
}

const personName = (person: { name: string | null; email: string | null }) => person.name?.trim() || person.email || 'Adsız istifadəçi';
const restrictionText = (restriction: Restriction) => `${restriction.scope === 'full' ? 'Tətbiqdə' : 'Cəmiyyətdə'} bloklanıb${restriction.expires_at ? ` · ${fmtDateTime(restriction.expires_at)}-dək` : ' · müddətsiz'}`;

/** Separate or combined block: group / community / app, with duration and reason. */
function BlockDrawer({ groupId, person, onClose, onDone, selfId }: { groupId: string; person: GroupPerson; onClose: () => void; onDone: () => void; selfId?: string }) {
  const { toast } = useToast();
  const confirm = useAdminConfirm();
  const protectedAccount = person.is_app_admin || person.user_id === selfId;
  const [scopes, setScopes] = useState<Scope[]>(['group']);
  const [duration, setDuration] = useState('none');
  const [reason, setReason] = useState<string>('other');
  const [detail, setDetail] = useState('');
  const [saving, setSaving] = useState(false);
  const allowed = (scope: Scope) => scope === 'group' ? person.user_id !== selfId : !protectedAccount;
  const toggle = (scope: Scope) => setScopes(previous => previous.includes(scope) ? previous.filter(item => item !== scope) : [...previous, scope]);
  const every = (['group', 'community', 'full'] as Scope[]).filter(allowed);
  const appScopes = scopes.some(scope => scope !== 'group');

  const submit = async () => {
    const chosen = scopes.filter(allowed);
    if (!chosen.length) return;
    const names = chosen.map(scope => SCOPE_LABEL[scope].toLowerCase()).join(', ');
    const ok = await confirm({
      title: `${personName(person)} bloklansın?`, danger: true, confirmLabel: 'Blokla',
      description: `Blok: ${names}.${appScopes ? ` Müddət: ${duration === 'none' ? 'müddətsiz' : `${duration} gün`}.` : ''}${person.is_founder && chosen.includes('group') ? ' Qurucu qrupdan çıxarılanda qrup ən köhnə idarəçiyə və ya üzvə keçir; heç kim qalmasa qrup bağlanır.' : ''}`,
    });
    if (!ok) return;
    setSaving(true);
    const steps = planSanctions(groupId, person.user_id, { scopes: chosen, days: duration === 'none' ? null : Number(duration), reason, detail });
    const failed: string[] = [];
    for (const step of steps) {
      try { await rpc(step.fn, step.args); } catch (error) { failed.push(`${SCOPE_LABEL[step.scope]}: ${groupErrorText(error)}`); }
    }
    setSaving(false);
    if (failed.length) toast({ title: failed.length === steps.length ? 'Bloklanmadı' : 'Qismən bloklandı', description: failed.join(' '), variant: 'destructive' });
    else toast({ title: 'Bloklandı', description: names });
    onDone();
    if (!failed.length) onClose();
  };

  return (
    <SideDrawer open onOpenChange={open => { if (!open) onClose(); }} title="Bloklamaq" description={`${personName(person)}${person.email ? ` · ${person.email}` : ''}`}
      onSave={() => void submit()} saveLabel="Blokla" saving={saving} saveDisabled={!scopes.some(allowed)} testId="group-block-drawer">
      <div className="grid gap-4">
        <fieldset className="grid gap-2">
          <legend className="ak-label mb-1">Harada bloklansın</legend>
          <div className="flex flex-wrap gap-2" role="group" aria-label="Blok sahəsi">
            {(['group', 'community', 'full'] as Scope[]).map(scope => (
              <button key={scope} type="button" className="ak-chip" aria-pressed={scopes.includes(scope) && allowed(scope)} disabled={!allowed(scope)}
                onClick={() => toggle(scope)}>{SCOPE_LABEL[scope]}</button>
            ))}
            <button type="button" className="ak-chip" aria-pressed={every.length > 0 && every.every(scope => scopes.includes(scope))} onClick={() => setScopes(every)}>Hamısı</button>
          </div>
          <p className="ak-hint">Qrup: üzvlükdən çıxarılır, yenidən qoşula, müraciət edə və dəvət ala bilməz. Cəmiyyət: post, şərh, story və mesaj yaza bilməz.
            Tətbiq: tətbiqə girəndə blok ekranını görür.</p>
          {protectedAccount && <Notice tone="warning">{person.user_id === selfId ? 'Bu sizin hesabınızdır.' : 'Tətbiq adminini yalnız qrupdan bloklamaq olar.'}</Notice>}
        </fieldset>
        {appScopes && (
          <Field label="Müddət (cəmiyyət və tətbiq bloku)">
            {id => <select id={id} className="ak-select w-full" value={duration} onChange={event => setDuration(event.target.value)}>
              <option value="none">Müddətsiz</option>
              {[1, 3, 7, 14, 30].map(days => <option key={days} value={String(days)}>{days} gün</option>)}
            </select>}
          </Field>
        )}
        <Field label="Səbəb">
          {id => <select id={id} className="ak-select w-full" value={reason} onChange={event => setReason(event.target.value)}>
            {MODERATOR_REASONS.map(value => <option key={value} value={value}>{moderatorReason(value, 'az')}</option>)}
          </select>}
        </Field>
        {appScopes && (
          <Field label="İstifadəçiyə göstəriləcək izah" hint="İstəyə bağlı. Blok ekranında görünür, təhqiramiz söz yazmayın.">
            {id => <textarea id={id} className="ak-textarea" maxLength={1000} value={detail} onChange={event => setDetail(event.target.value)} />}
          </Field>
        )}
      </div>
    </SideDrawer>
  );
}

type PersonFilter = 'all' | 'members' | 'admins' | 'blocked' | 'pending' | 'restricted';

/** People of one group with per-person actions. */
function MembersDrawer({ group, onClose, onChanged }: { group: AdminGroup; onClose: () => void; onChanged: () => void }) {
  const { user } = useAuth();
  const { toast } = useToast();
  const confirm = useAdminConfirm();
  const client = useQueryClient();
  const [search, setSearch] = useState(''), [filter, setFilter] = useState<PersonFilter>('all'), [page, setPage] = useState(0);
  const [blocking, setBlocking] = useState<GroupPerson | null>(null);
  const query = useQuery({
    queryKey: ['admin-community-group-members', group.id, search, filter, page],
    queryFn: () => rpc<MembersPage>('admin_community_group_members_v1', { p_group: group.id, p_search: search, p_state: filter, p_limit: PAGE, p_offset: page * PAGE }),
    placeholderData: keepPreviousData, retry: false, staleTime: 15_000,
  });
  const refresh = () => { void client.invalidateQueries({ queryKey: ['admin-community-group-members', group.id] }); onChanged(); };

  const groupAction = async (person: GroupPerson, action: 'unblock' | 'remove' | 'demote', title: string, success: string) => {
    if (!(await confirm({ title, description: personName(person), danger: action !== 'unblock', confirmLabel: 'Təsdiqlə' }))) return;
    try {
      await rpc('admin_community_group_member_action_v1', { p_group: group.id, p_user: person.user_id, p_action: action, p_reason: 'other', p_request: crypto.randomUUID() });
      toast({ title: success });
    } catch (error) { toast({ title: 'Alınmadı', description: groupErrorText(error), variant: 'destructive' }); }
    refresh();
  };
  const lift = async (person: GroupPerson, restriction: Restriction) => {
    if (!(await confirm({ title: `${restriction.scope === 'full' ? 'Tətbiq' : 'Cəmiyyət'} bloku açılsın?`, description: personName(person), confirmLabel: 'Bloku aç' }))) return;
    try {
      await rpc('moderator_user_action_v1', { p_user: person.user_id, p_action: 'unrestrict', p_reason: 'other', p_detail: '',
        p_options: { restriction_id: restriction.id }, p_request: crypto.randomUUID() });
      toast({ title: 'Blok açıldı' });
    } catch (error) { toast({ title: 'Alınmadı', description: groupErrorText(error), variant: 'destructive' }); }
    refresh();
  };

  const columns: Column<GroupPerson>[] = [
    { key: 'user', header: 'İstifadəçi', mobile: 'title', cell: person => (
      <div className="ak-cell-user"><Avatar name={personName(person)} src={person.avatar_url} />
        <div className="min-w-0"><strong className="text-sm">{personName(person)}</strong><span className="ak-cell-sub">{person.email ?? person.user_id}</span></div></div>) },
    { key: 'role', header: 'Rol', cell: person => (
      <div className="flex flex-wrap gap-1">
        {person.is_founder && <StatusPill tone="violet">Qurucu</StatusPill>}
        {person.role === 'admin' && !person.is_founder && <StatusPill tone="accent">Qrup idarəçisi</StatusPill>}
        {person.role === 'member' && <StatusPill tone="neutral" dot={false}>Üzv</StatusPill>}
        {!person.is_member && <StatusPill tone="neutral" dot={false}>Üzv deyil</StatusPill>}
        {person.is_app_admin && <StatusPill tone="info">Tətbiq admini</StatusPill>}
        {person.is_moderator && <StatusPill tone="info">Moderator</StatusPill>}
      </div>) },
    { key: 'joined', header: 'Qoşulub', cell: person => person.joined_at ? <span title={fmtDateTime(person.joined_at)}>{fmtDate(person.joined_at)}</span> : '—' },
    { key: 'state', header: 'Vəziyyət', cell: person => (
      <div className="flex flex-wrap gap-1" data-testid="person-state">
        {person.access_state && ACCESS[person.access_state] && <StatusPill tone={ACCESS[person.access_state].tone}>{ACCESS[person.access_state].label}</StatusPill>}
        {person.restrictions.map(restriction => <StatusPill key={restriction.id} tone="danger" title={restriction.legacy ? 'Köhnə blok qeydi' : undefined}>{restrictionText(restriction)}</StatusPill>)}
        {!person.access_state && !person.restrictions.length && <StatusPill tone="success">Aktiv</StatusPill>}
      </div>) },
  ];
  const actions: RowAction<GroupPerson>[] = [
    { label: 'Blokla…', icon: <Ban size={14} />, danger: true, onSelect: person => setBlocking(person), hidden: person => person.user_id === user?.id },
    { label: 'Qrup blokunu aç', icon: <ShieldCheck size={14} />, hidden: person => person.access_state !== 'blocked',
      onSelect: person => void groupAction(person, 'unblock', 'Qrup bloku açılsın?', 'Qrup bloku açıldı') },
    { label: 'İdarəçilikdən çıxar', icon: <ShieldOff size={14} />, hidden: person => person.role !== 'admin' || person.is_founder,
      onSelect: person => void groupAction(person, 'demote', 'İdarəçilik hüququ alınsın?', 'İndi adi üzvdür') },
    { label: 'Qrupdan çıxar', icon: <UserMinus size={14} />, hidden: person => !person.is_member, separatorBefore: true,
      onSelect: person => void groupAction(person, 'remove', 'Qrupdan çıxarılsın?', 'Qrupdan çıxarıldı') },
  ];
  const liftActions = (person: GroupPerson) => person.restrictions.map(restriction => (
    <Btn key={restriction.id} size="sm" onClick={() => void lift(person, restriction)}>{restriction.scope === 'full' ? 'Tətbiq blokunu aç' : 'Cəmiyyət blokunu aç'}</Btn>));
  const header = query.data?.group;

  return (
    <SideDrawer open onOpenChange={open => { if (!open) onClose(); }} size="xl" footer={null} testId="group-members-drawer"
      title={`${group.icon_emoji ?? ''} ${group.name}`.trim()}
      description={header ? `Qurucu: ${header.founder ? personName(header.founder) : 'yoxdur'} · ${fmtNumber(header.member_count)} üzv · ${fmtNumber(header.message_count)} mesaj` : 'Yüklənir…'}>
      <div className="grid gap-3">
        <Toolbar><SearchInput value={search} onChange={value => { setSearch(value); setPage(0); }} placeholder="Ad və ya e-poçt…" label="Üzv axtar" /></Toolbar>
        <FilterChips label="Üzv filtri" value={filter} onChange={value => { setFilter(value); setPage(0); }} options={[
          { value: 'all', label: 'Hamısı' }, { value: 'members', label: 'Üzvlər' }, { value: 'admins', label: 'Qurucu və idarəçilər' },
          { value: 'blocked', label: 'Qrupda bloklananlar' }, { value: 'pending', label: 'Müraciət və dəvətlər' }, { value: 'restricted', label: 'Cəmiyyət və ya tətbiq bloku' }]} />
        <DataTable columns={[...columns, { key: 'lift', header: '', cell: person => <div className="flex flex-wrap gap-1 justify-end">{liftActions(person)}</div>, align: 'end' }]}
          rows={query.data?.items} rowKey={person => person.user_id} loading={query.isLoading} fetching={query.isFetching}
          error={query.isError ? query.error : undefined} onRetry={() => void query.refetch()} actions={actions}
          total={query.data?.total ?? 0} page={page} pageSize={PAGE} onPageChange={setPage} rowTestId="group-person" testId="group-members-table" />
        {query.isError && <p role="alert" className="ak-field-error">{groupErrorText(query.error)}</p>}
      </div>
      {blocking && <BlockDrawer groupId={group.id} person={blocking} selfId={user?.id} onClose={() => setBlocking(null)} onDone={refresh} />}
    </SideDrawer>
  );
}

export default function AdminCommunityGroups() {
  const { user, isAdmin } = useAuth();
  const { toast } = useToast();
  const confirm = useAdminConfirm();
  const client = useQueryClient();
  const [search, setSearch] = useState(''), [status, setStatus] = useState<'all' | 'active' | 'inactive'>('all'), [language, setLanguage] = useState('');
  const [page, setPage] = useState(0), [open, setOpen] = useState<AdminGroup | null>(null);
  const query = useQuery({
    queryKey: ['admin-community-groups', user?.id, search, status, language, page],
    queryFn: () => rpc<GroupPage>('admin_community_groups_v1', { p_search: search, p_status: status, p_language: language, p_limit: PAGE, p_offset: page * PAGE }),
    enabled: !!user && isAdmin, placeholderData: keepPreviousData, retry: false, staleTime: 30_000,
  });
  const refresh = () => void client.invalidateQueries({ queryKey: ['admin-community-groups'] });

  const setActive = async (group: AdminGroup) => {
    const next = !group.is_active;
    if (!(await confirm({ title: next ? 'Qrup aktivləşdirilsin?' : 'Qrup deaktiv edilsin?', description: next ? group.name
      : `${group.name}: qrup siyahılarda görünməyəcək, söhbət bağlanacaq. Üzvlük qalır.`, danger: !next, confirmLabel: next ? 'Aktivləşdir' : 'Deaktiv et' }))) return;
    try {
      await rpc('admin_community_group_set_active_v1', { p_group: group.id, p_active: next, p_reason: 'other', p_request: crypto.randomUUID() });
      toast({ title: next ? 'Qrup aktivdir' : 'Qrup deaktiv edildi' });
    } catch (error) { toast({ title: 'Alınmadı', description: groupErrorText(error), variant: 'destructive' }); }
    refresh();
  };

  const columns: Column<AdminGroup>[] = [
    { key: 'name', header: 'Qrup', mobile: 'title', cell: group => (
      <div className="ak-cell-user"><span aria-hidden className="text-xl">{group.icon_emoji || '👥'}</span>
        <div className="min-w-0"><strong className="text-sm">{group.name}</strong>{group.name_en && <span className="ak-cell-sub">{group.name_en}</span>}</div></div>) },
    { key: 'founder', header: 'Qurucu', mobile: 'subtitle', cell: group => group.founder
      ? <div className="min-w-0"><span className="text-sm">{personName(group.founder)}</span><span className="ak-cell-sub">{group.founder.email ?? ''}{group.founder.is_member === false ? ' · üzv deyil' : ''}</span></div>
      : <span className="ak-cell-sub">Qurucu yoxdur</span> },
    { key: 'kind', header: 'Növ', cell: group => (
      <div className="flex flex-wrap gap-1">
        <StatusPill tone="neutral" dot={false}>{group.chat_visibility ? VISIBILITY[group.chat_visibility] : 'Köhnə qrup'}</StatusPill>
        {group.discovery_language && <StatusPill tone="info" dot={false}>{group.discovery_language.toUpperCase()}</StatusPill>}
      </div>) },
    { key: 'members', header: 'Üzv', align: 'end', cell: group => <span title={group.admin_count ? `${group.admin_count} idarəçi` : undefined}>{fmtNumber(group.member_count)}</span> },
    { key: 'messages', header: 'Mesaj', align: 'end', cell: group => <span title={group.last_message_at ? `Son mesaj: ${fmtDateTime(group.last_message_at)}` : undefined}>{fmtNumber(group.message_count)}</span> },
    { key: 'flags', header: 'Bloklanan / müraciət', align: 'end', cell: group => `${fmtNumber(group.blocked_count)} / ${fmtNumber(group.pending_count)}` },
    { key: 'created', header: 'Yaradılıb', cell: group => <span title={fmtDateTime(group.created_at)}>{fmtDate(group.created_at)}</span> },
    { key: 'status', header: 'Status', cell: group => <StatusPill tone={group.is_active ? 'success' : 'neutral'}>{group.is_active ? 'Aktiv' : 'Deaktiv'}</StatusPill> },
  ];
  const actions: RowAction<AdminGroup>[] = [
    { label: 'Üzvlərə bax', icon: <Eye size={14} />, onSelect: group => setOpen(group) },
    { label: 'Deaktiv et', icon: <Power size={14} />, danger: true, hidden: group => !group.is_active, separatorBefore: true, onSelect: group => void setActive(group) },
    { label: 'Aktivləşdir', icon: <Power size={14} />, hidden: group => group.is_active, separatorBefore: true, onSelect: group => void setActive(group) },
  ];
  const summary = query.data?.summary;
  const languages = query.data?.languages ?? [];

  return (
    <Page testId="admin-community-groups">
      <PageHeader title="Cəmiyyət qrupları" icon={<Users size={20} />}
        subtitle="Bütün qruplar, qurucuları və üzvləri. Üzvü qrupdan, cəmiyyətdən və ya bütün tətbiqdən ayrıca və ya birlikdə bloklayın."
        meta={summary && <span className="flex gap-1.5"><StatusPill tone="success">{fmtNumber(summary.active)} aktiv</StatusPill><StatusPill tone="neutral">{fmtNumber(summary.inactive)} deaktiv</StatusPill></span>} />
      <Section flush>
        <div className="px-4 pt-3 grid gap-2.5">
          <Toolbar end={<SelectFilter label="Dil" value={language} onChange={value => { setLanguage(value); setPage(0); }}
            options={[{ value: '', label: 'Bütün dillər' }, { value: 'none', label: 'Dil seçilməyib' }, ...languages.map(code => ({ value: code, label: code.toUpperCase() }))]} />}>
            <SearchInput value={search} onChange={value => { setSearch(value); setPage(0); }} placeholder="Qrup, qurucu adı və ya e-poçtu…" label="Qrup axtar" />
          </Toolbar>
          <FilterChips label="Qrup statusu" value={status} onChange={value => { setStatus(value); setPage(0); }}
            options={[{ value: 'all', label: 'Hamısı', count: summary?.groups }, { value: 'active', label: 'Aktiv', count: summary?.active }, { value: 'inactive', label: 'Deaktiv', count: summary?.inactive }]} />
          {query.isError && <p role="alert" className="ak-field-error">{groupErrorText(query.error)}</p>}
        </div>
        <div className="p-4">
          <DataTable columns={columns} rows={query.data?.items} rowKey={group => group.id} loading={query.isLoading} fetching={query.isFetching}
            error={query.isError ? query.error : undefined} onRetry={() => void query.refetch()} onRowClick={group => setOpen(group)} actions={actions}
            total={query.data?.total ?? 0} page={page} pageSize={PAGE} onPageChange={setPage} rowTestId="community-group-row" testId="community-groups-table" />
        </div>
      </Section>
      {open && <MembersDrawer group={open} onClose={() => setOpen(null)} onChanged={refresh} />}
      <p className="ak-hint px-1 flex items-center gap-1"><Crown size={12} aria-hidden />Qurucu qrupdan bloklananda və ya çıxarılanda qrup ən köhnə idarəçiyə, o da yoxdursa ən köhnə üzvə keçir; heç kim qalmasa qrup bağlanır.</p>
    </Page>
  );
}
