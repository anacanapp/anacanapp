import { readFileSync } from 'node:fs';
import { act, cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { VENUE_COLUMNS } from '../../../supabase/functions/admin-partner-venue-save/venue.ts';

const fixture = vi.hoisted(() => ({ invoke: vi.fn(), select: vi.fn(), toast: vi.fn(), venues: [] as Record<string, unknown>[] }));
vi.mock('@/integrations/supabase/client', () => ({
  supabase: {
    functions: { invoke: fixture.invoke },
    from: (table: string) => ({
      select: (columns: string) => {
        fixture.select(table, columns);
        return { order: async () => ({ data: table === 'partner_venues' ? fixture.venues : [{ key: 'spa', label_az: 'Spa' }], error: null }) };
      },
      delete: () => ({ eq: async () => ({ error: null }) }),
    }),
  },
}));
vi.mock('@/hooks/use-toast', () => ({ useToast: () => ({ toast: fixture.toast }) }));
vi.mock('@/contexts/AdminLanguageContext', () => ({ useAdminLocalize: () => (value: unknown) => value }));
import AdminPartnerVenues from './AdminPartnerVenues';

beforeEach(() => {
  fixture.invoke.mockReset(); fixture.select.mockReset(); fixture.toast.mockReset();
  fixture.invoke.mockResolvedValue({ data: { id: '11111111-1111-4111-8111-111111111111' }, error: null });
  fixture.venues = [];
});
afterEach(() => cleanup());

it('never reads pin_hash and lists exactly the columns the server function accepts', async () => {
  render(<AdminPartnerVenues />);
  await waitFor(() => expect(fixture.select).toHaveBeenCalledWith('partner_venues', expect.any(String)));
  const columns = fixture.select.mock.calls.find(([table]) => table === 'partner_venues')![1] as string;
  expect(columns).not.toContain('pin_hash');
  expect(columns).not.toBe('*');
  expect(columns.split(',').map((c) => c.trim()).sort()).toEqual(VENUE_COLUMNS.split(',').map((c) => c.trim()).sort());
});

it('sends the plain PIN to the admin edge function instead of hashing or writing the table in the browser', async () => {
  render(<AdminPartnerVenues />);
  fireEvent.click(await screen.findByRole('button', { name: /Yeni məkan/ }));
  fireEvent.change(screen.getByPlaceholderText('Ad'), { target: { value: 'Spa One' } });
  fireEvent.change(screen.getByPlaceholderText('PIN qoy'), { target: { value: '4321' } });
  await act(async () => { fireEvent.click(screen.getByRole('button', { name: 'Yadda saxla' })); });
  expect(fixture.invoke).toHaveBeenCalledTimes(1);
  const [name, options] = fixture.invoke.mock.calls[0];
  expect(name).toBe('admin-partner-venue-save');
  expect(options.body.venueId).toBeNull();
  expect(options.body.pin).toBe('4321');
  expect(options.body.venue.name).toBe('Spa One');
  expect(options.body.venue).not.toHaveProperty('pin_hash');
  expect(options.body.venue).not.toHaveProperty('id');
});

it('omits the PIN when an existing venue is saved without a new one', async () => {
  fixture.venues = [{ id: '22222222-2222-4222-8222-222222222222', name: 'Cafe', category_key: 'spa', discount_label: '10%',
    redemption_cooldown_hours: 24, qr_ttl_seconds: 300, is_active: true, is_featured: false, sort_order: 0, countries: [] }];
  render(<AdminPartnerVenues />);
  await screen.findByText('Cafe');
  const edit = screen.getAllByRole('button').find((button) => button.querySelector('.lucide-pen, .lucide-edit, .lucide-square-pen'))!;
  fireEvent.click(edit);
  await act(async () => { fireEvent.click(screen.getByRole('button', { name: 'Yadda saxla' })); });
  const [, options] = fixture.invoke.mock.calls[0];
  expect(options.body.venueId).toBe('22222222-2222-4222-8222-222222222222');
  expect(options.body).not.toHaveProperty('pin');
});

it('keeps bcrypt out of the client bundle', () => {
  const source = readFileSync('src/components/admin/AdminPartnerVenues.tsx', 'utf8');
  expect(source).not.toMatch(/bcrypt/);
  const pkg = JSON.parse(readFileSync('package.json', 'utf8'));
  expect(pkg.dependencies?.bcryptjs).toBeUndefined();
});
