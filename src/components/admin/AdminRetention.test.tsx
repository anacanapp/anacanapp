import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

const fixture = vi.hoisted(() => ({ rpc: vi.fn(), admin: true }));
vi.mock('@/integrations/supabase/client', () => ({ supabase: { rpc: fixture.rpc } }));
vi.mock('@/hooks/useAuth', () => ({ useAuth: () => ({ user: { id: 'admin-fixture' }, isAdmin: fixture.admin }) }));
import AdminRetention from './AdminRetention';

const response = (value: { data: unknown; error: unknown }) => Object.assign(Promise.resolve(value), { abortSignal() { return this; } });
const p = (eligible: number, retained: number) => ({ eligible, retained });
const curve = (eligible: number) => Array.from({ length: 8 }, (_, index) => ({ week: index + 1, ...p(index < 2 ? eligible : 0, index < 2 && eligible ? 3 : 0) }));
const report = {
  schema: 'anacan-admin-retention-v1', generatedAt: '2026-12-12T10:00:00Z', timezone: 'Asia/Baku', today: '2026-12-12', lastCompleteDay: '2026-12-11',
  firstWeek: '2026-09-21', weeks: 12, trackingSince: '2026-10-01', excludedInternal: 2,
  cohorts: [
    { week: '2026-12-07', users: 20, tracked: true, d1: p(10, 4), d7: p(0, 0), d30: p(0, 0), curve: curve(0) },
    { week: '2026-11-30', users: 40, tracked: true, d1: p(40, 18), d7: p(40, 10), d30: p(0, 0), curve: curve(40) },
    { week: '2026-11-02', users: 25, tracked: true, d1: p(25, 10), d7: p(25, 5), d30: p(25, 4), curve: curve(25) },
    { week: '2026-09-21', users: 12, tracked: false, d1: p(12, 1), d7: p(12, 1), d30: p(12, 1), curve: curve(12) },
  ],
};
let client: QueryClient;
const mount = () => render(<QueryClientProvider client={client}><AdminRetention /></QueryClientProvider>);

describe('AdminRetention', () => {
  beforeEach(() => {
    fixture.admin = true;
    client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
    fixture.rpc.mockReset().mockImplementation(() => response({ data: report, error: null }));
  });
  afterEach(() => cleanup());

  it('loads the admin RPC and shows D1/D7/D30 of the latest complete cohorts', async () => {
    mount();
    const headline = await screen.findByTestId('retention-headline');
    expect(fixture.rpc).toHaveBeenCalledWith('admin_retention_cohorts_v1', { p_weeks: 12 });
    const cards = within(headline).getAllByText(/retensiya$/).map(label => label.closest('.admin-kpi')!.textContent);
    expect(cards[0]).toMatch(/45%/);   // D1 of the 30 Nov cohort (18/40); the open 7 Dec cohort is skipped
    expect(cards[1]).toMatch(/25%/);   // D7 of 30 Nov (10/40)
    expect(cards[2]).toMatch(/16%/);   // D30 of 2 Nov (4/25)
    expect(within(headline).getByText(/2 admin \/ bot/)).toBeTruthy();
  });

  it('renders the cohort table with coloured cells and marks cohorts before tracking', async () => {
    mount();
    await screen.findByTestId('retention-headline');
    const rows = screen.getAllByRole('row').slice(1);
    expect(rows).toHaveLength(4);
    const cells = within(rows[1]).getAllByTestId('retention-cell');
    expect(cells).toHaveLength(11);
    expect(cells[0].textContent).toBe('45%');
    expect(cells[0].getAttribute('title')).toBe('18 / 40');
    expect(cells[0].getAttribute('data-heat')).toBe('on');
    expect(cells[2].textContent).toBe('—');
    expect(cells[2].getAttribute('data-heat')).toBe('off');
    expect(rows[3].getAttribute('data-tracked')).toBe('false');
    expect(within(rows[3]).getByText(/natamam/)).toBeTruthy();
  });

  it('changes the cohort window', async () => {
    mount();
    await screen.findByTestId('retention-headline');
    fireEvent.change(screen.getByLabelText('Kohort həftələri'), { target: { value: '26' } });
    await waitFor(() => expect(fixture.rpc).toHaveBeenLastCalledWith('admin_retention_cohorts_v1', { p_weeks: 26 }));
  });

  it('shows the admin error text when the backend refuses or is not migrated', async () => {
    fixture.rpc.mockImplementation(() => response({ data: null, error: { code: 'PGRST202', message: 'not found' } }));
    mount();
    expect((await screen.findByRole('alert')).textContent).toMatch(/Admin backend/);
  });

  it('does not query for non-admins', () => {
    fixture.admin = false;
    mount();
    expect(fixture.rpc).not.toHaveBeenCalled();
  });
});
