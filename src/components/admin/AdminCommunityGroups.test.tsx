import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const fixture = vi.hoisted(() => ({ rpc: vi.fn(), admin: true, toast: vi.fn() }));
vi.mock('@/integrations/supabase/client', () => ({ supabase: { rpc: fixture.rpc } }));
vi.mock('@/hooks/useAuth', () => ({ useAuth: () => ({ user: { id: 'admin-fixture' }, isAdmin: fixture.admin }) }));
vi.mock('@/hooks/use-toast', () => ({ useToast: () => ({ toast: fixture.toast }) }));
import AdminCommunityGroups, { groupErrorText, planSanctions } from './AdminCommunityGroups';
import { ConfirmProvider } from './kit';

const founder = { id: 'u-founder', name: 'Aynur', email: 'aynur@example.test', avatar_url: null, is_member: true };
const group = {
  id: 'g-1', name: 'Hamilə analar', name_en: null, icon_emoji: '🤰', chat_visibility: 'public', discovery_language: 'az', is_active: true, is_auto_join: false,
  created_at: '2026-11-01T10:00:00Z', member_count: 42, stored_member_count: 40, admin_count: 2, message_count: 310, last_message_at: '2026-12-11T10:00:00Z',
  blocked_count: 1, pending_count: 3, founder,
};
const inactive = { ...group, id: 'g-2', name: 'Köhnə qrup', chat_visibility: null, discovery_language: null, is_active: false, founder: null, member_count: 5 };
const person = (over: Record<string, unknown>) => ({
  user_id: 'u-x', name: 'Üzv', email: 'x@example.test', avatar_url: null, is_member: true, role: 'member', joined_at: '2026-11-02T10:00:00Z',
  is_founder: false, access_state: null, is_app_admin: false, is_moderator: false, restrictions: [], ...over,
});
const members = {
  group: { id: 'g-1', name: 'Hamilə analar', member_count: 42, message_count: 310, founder }, total: 3,
  items: [
    person({ user_id: 'u-founder', name: 'Aynur', email: 'aynur@example.test', role: 'admin', is_founder: true }),
    person({ user_id: 'u-target', name: 'Səbinə', email: 'sabina@example.test', role: 'admin' }),
    person({ user_id: 'u-blocked', name: 'Lalə', is_member: false, role: null, joined_at: null, access_state: 'blocked',
      restrictions: [{ id: 'r-1', scope: 'community', expires_at: null, created_at: '2026-12-01T10:00:00Z', legacy: false }] }),
  ],
};

const response = (value: { data: unknown; error: unknown }) => Promise.resolve(value);
let client: QueryClient;
const mount = () => render(<QueryClientProvider client={client}><ConfirmProvider><AdminCommunityGroups /></ConfirmProvider></QueryClientProvider>);
const confirmDialog = async () => fireEvent.click(within(await screen.findByTestId('ak-confirm')).getAllByRole('button')[1]);
const openMenu = (row: HTMLElement) => {
  const trigger = within(row).getByLabelText('Əməliyyatlar');
  fireEvent.pointerDown(trigger, { button: 0, ctrlKey: false });
  fireEvent.keyDown(trigger, { key: 'Enter' });
};

describe('AdminCommunityGroups', () => {
  beforeEach(() => {
    fixture.admin = true;
    fixture.toast.mockReset();
    client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
    fixture.rpc.mockReset().mockImplementation((fn: string) => {
      if (fn === 'admin_community_groups_v1') return response({ data: { items: [group, inactive], total: 2, languages: ['az', 'tr'], summary: { groups: 2, active: 1, inactive: 1 } }, error: null });
      if (fn === 'admin_community_group_members_v1') return response({ data: members, error: null });
      return response({ data: { state: 'ok' }, error: null });
    });
  });
  afterEach(() => cleanup());

  it('lists groups with founder, live counts and status, and filters on the server', async () => {
    mount();
    const rows = await screen.findAllByTestId('community-group-row');
    expect(fixture.rpc).toHaveBeenCalledWith('admin_community_groups_v1', { p_search: '', p_status: 'all', p_language: '', p_limit: 25, p_offset: 0 });
    expect(rows[0].textContent).toMatch(/Hamilə analar/);
    expect(rows[0].textContent).toMatch(/aynur@example\.test/);
    expect(rows[0].textContent).toMatch(/42/);
    expect(rows[0].textContent).toMatch(/310/);
    expect(rows[0].textContent).toMatch(/Aktiv/);
    expect(rows[1].textContent).toMatch(/Qurucu yoxdur/);
    expect(rows[1].textContent).toMatch(/Köhnə qrup/);
    expect(rows[1].textContent).toMatch(/Deaktiv/);
    fireEvent.click(screen.getByRole('button', { name: /^Deaktiv/ }));
    await waitFor(() => expect(fixture.rpc).toHaveBeenLastCalledWith('admin_community_groups_v1', expect.objectContaining({ p_status: 'inactive' })));
    fireEvent.change(screen.getByLabelText('Dil'), { target: { value: 'tr' } });
    await waitFor(() => expect(fixture.rpc).toHaveBeenLastCalledWith('admin_community_groups_v1', expect.objectContaining({ p_language: 'tr', p_status: 'inactive' })));
  });

  it('opens a group and shows founder, roles, group block and community restriction', async () => {
    mount();
    fireEvent.click((await screen.findAllByTestId('community-group-row'))[0]);
    const drawer = await screen.findByTestId('group-members-drawer');
    await waitFor(() => expect(within(drawer).getAllByTestId('group-person')).toHaveLength(3));
    expect(fixture.rpc).toHaveBeenCalledWith('admin_community_group_members_v1', { p_group: 'g-1', p_search: '', p_state: 'all', p_limit: 25, p_offset: 0 });
    const people = within(drawer).getAllByTestId('group-person');
    expect(people[0].textContent).toMatch(/Qurucu/);
    expect(people[1].textContent).toMatch(/Qrup idarəçisi/);
    expect(people[2].textContent).toMatch(/Qrupda bloklanıb/);
    expect(people[2].textContent).toMatch(/Cəmiyyətdə bloklanıb · müddətsiz/);
  });

  it('lifts a community restriction with the moderator RPC after confirmation', async () => {
    mount();
    fireEvent.click((await screen.findAllByTestId('community-group-row'))[0]);
    const drawer = await screen.findByTestId('group-members-drawer');
    await waitFor(() => expect(within(drawer).getAllByTestId('group-person')).toHaveLength(3));
    fireEvent.click(within(within(drawer).getAllByTestId('group-person')[2]).getByRole('button', { name: 'Cəmiyyət blokunu aç' }));
    await confirmDialog();
    await waitFor(() => expect(fixture.rpc).toHaveBeenCalledWith('moderator_user_action_v1', expect.objectContaining({
      p_user: 'u-blocked', p_action: 'unrestrict', p_options: { restriction_id: 'r-1' }, p_request: expect.any(String) })));
  });

  it('blocks a group admin from the group, the community and the app in one action', async () => {
    mount();
    fireEvent.click((await screen.findAllByTestId('community-group-row'))[0]);
    const drawer = await screen.findByTestId('group-members-drawer');
    await waitFor(() => expect(within(drawer).getAllByTestId('group-person')).toHaveLength(3));
    openMenu(within(drawer).getAllByTestId('group-person')[1]);
    fireEvent.click(await screen.findByRole('menuitem', { name: /Blokla/ }));
    const form = await screen.findByTestId('group-block-drawer');
    fireEvent.click(within(form).getByRole('button', { name: 'Hamısı' }));
    fireEvent.change(within(form).getByLabelText(/Müddət/), { target: { value: '7' } });
    fireEvent.change(within(form).getByLabelText('Səbəb'), { target: { value: 'harassment' } });
    fireEvent.click(within(form).getByRole('button', { name: 'Blokla' }));
    await confirmDialog();
    await waitFor(() => expect(fixture.toast).toHaveBeenCalledWith(expect.objectContaining({ title: 'Bloklandı' })));
    await waitFor(() => expect(screen.queryByTestId('group-block-drawer')).toBeNull());
    const calls = fixture.rpc.mock.calls.filter(([fn]) => fn !== 'admin_community_groups_v1' && fn !== 'admin_community_group_members_v1');
    expect(calls.map(([fn, args]) => [fn, args.p_action, args.p_options?.scope ?? null])).toEqual([
      ['admin_community_group_member_action_v1', 'block', null],
      ['moderator_user_action_v1', 'restrict', 'community'],
      ['moderator_user_action_v1', 'restrict', 'full'],
    ]);
    expect(calls[0][1]).toEqual(expect.objectContaining({ p_group: 'g-1', p_user: 'u-target', p_reason: 'harassment' }));
    expect(calls[1][1].p_options.seconds).toBe(7 * 86_400);
  });

  it('demotes a group admin and deactivates a group', async () => {
    mount();
    const rows = await screen.findAllByTestId('community-group-row');
    openMenu(rows[0]);
    fireEvent.click(await screen.findByRole('menuitem', { name: /Deaktiv et/ }));
    await confirmDialog();
    await waitFor(() => expect(fixture.rpc).toHaveBeenCalledWith('admin_community_group_set_active_v1', expect.objectContaining({ p_group: 'g-1', p_active: false })));
    fireEvent.click(rows[0]);
    const drawer = await screen.findByTestId('group-members-drawer');
    await waitFor(() => expect(within(drawer).getAllByTestId('group-person')).toHaveLength(3));
    openMenu(within(drawer).getAllByTestId('group-person')[1]);
    fireEvent.click(await screen.findByRole('menuitem', { name: /İdarəçilikdən çıxar/ }));
    await confirmDialog();
    await waitFor(() => expect(fixture.rpc).toHaveBeenCalledWith('admin_community_group_member_action_v1', expect.objectContaining({ p_user: 'u-target', p_action: 'demote' })));
  });

  it('plans separate scopes with the permitted duration range', () => {
    let n = 0; const id = () => `req-${++n}`;
    expect(planSanctions('g', 'u', { scopes: ['full'], days: null, reason: 'spam', detail: ' x ' }, id)).toEqual([
      { scope: 'full', fn: 'moderator_user_action_v1', args: { p_user: 'u', p_action: 'restrict', p_reason: 'spam', p_detail: 'x', p_options: { scope: 'full', seconds: null }, p_request: 'req-1' } }]);
    expect(planSanctions('g', 'u', { scopes: ['community'], days: 90, reason: 'spam', detail: '' }, id)[0].args.p_options).toEqual({ scope: 'community', seconds: 30 * 86_400 });
    expect(planSanctions('g', 'u', { scopes: ['full', 'group'], days: 1, reason: 'spam', detail: '' }, id).map(step => step.scope)).toEqual(['group', 'full']);
  });

  it('explains server errors and does not query for non-admins', async () => {
    expect(groupErrorText({ code: 'PGRST202', message: 'x' })).toMatch(/miqrasiya/);
    expect(groupErrorText({ code: '42501', message: 'ADMIN_REQUIRED' })).toMatch(/adminlər/);
    expect(groupErrorText({ message: 'MODERATOR_PROTECTED_ACCOUNT' })).toMatch(/Tətbiq adminini/);
    fixture.admin = false;
    mount();
    expect(fixture.rpc).not.toHaveBeenCalled();
  });
});
