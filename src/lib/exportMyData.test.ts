import { beforeEach, expect, it, vi } from 'vitest';

const fixture = vi.hoisted(() => ({ invoke: vi.fn(), from: vi.fn() }));
vi.mock('@/integrations/supabase/client', () => ({
  supabase: { functions: { invoke: fixture.invoke }, from: fixture.from },
}));
import { fetchMyDataExport } from './exportMyData';

beforeEach(() => {
  fixture.invoke.mockReset(); fixture.from.mockReset();
  fixture.from.mockImplementation((table: string) => ({
    select: () => ({ eq: async () => ({ data: table === 'profiles' ? [{ user_id: 'u1' }] : [], error: null }) }),
  }));
});

it('uses the server export and sends no user ID in the request', async () => {
  fixture.invoke.mockResolvedValue({ data: { format: 'anacan-personal-data-export-v1', exported_at: 'now', tables: {} }, error: null });
  const result = await fetchMyDataExport('u1');
  expect(fixture.invoke).toHaveBeenCalledWith('export-my-data', { body: {} });
  expect(result.format).toBe('anacan-personal-data-export-v1');
  expect(fixture.from).not.toHaveBeenCalled();
});

it('falls back to a device export marked partial when the function is unavailable', async () => {
  fixture.invoke.mockResolvedValue({ data: null, error: new Error('not found') });
  const result = await fetchMyDataExport('u1');
  expect(result.partial).toBe(true);
  expect((result.tables as Record<string, unknown>).profiles).toEqual([{ user_id: 'u1' }]);
});
