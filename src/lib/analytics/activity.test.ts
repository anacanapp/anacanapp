import { beforeEach, describe, expect, it, vi } from 'vitest';

const mocks = vi.hoisted(() => ({ upsert: vi.fn(), from: vi.fn() }));
vi.mock('@/integrations/supabase/client', () => ({ supabase: { from: mocks.from } }));

import { __resetActivityForTests, activityDay, recordActivityDay } from './activity';

describe('activity day recording', () => {
  beforeEach(() => {
    __resetActivityForTests();
    localStorage.clear();
    mocks.upsert.mockReset().mockResolvedValue({ error: null });
    mocks.from.mockReset().mockReturnValue({ upsert: mocks.upsert });
  });

  it('uses the Asia/Baku calendar day (UTC+4)', () => {
    expect(activityDay(new Date('2026-12-12T19:59:59Z'))).toBe('2026-12-12');
    expect(activityDay(new Date('2026-12-12T20:00:00Z'))).toBe('2026-12-13');
  });

  it('inserts only the user id, ignoring an existing row for the day', async () => {
    await expect(recordActivityDay('user-1', new Date('2026-12-12T10:00:00Z'))).resolves.toBe(true);
    expect(mocks.from).toHaveBeenCalledWith('user_activity_days');
    expect(mocks.upsert).toHaveBeenCalledWith({ user_id: 'user-1' }, { onConflict: 'user_id,day', ignoreDuplicates: true });
  });

  it('writes once per user per day, and again on the next day', async () => {
    const day = new Date('2026-12-12T10:00:00Z');
    await recordActivityDay('user-1', day);
    await recordActivityDay('user-1', new Date('2026-12-12T18:00:00Z'));
    expect(mocks.upsert).toHaveBeenCalledTimes(1);
    __resetActivityForTests();
    await recordActivityDay('user-1', day); // remembered across launches through localStorage
    expect(mocks.upsert).toHaveBeenCalledTimes(1);
    await recordActivityDay('user-1', new Date('2026-12-13T10:00:00Z'));
    await recordActivityDay('user-2', day);
    expect(mocks.upsert).toHaveBeenCalledTimes(3);
  });

  it('shares one request between concurrent calls', async () => {
    const now = new Date('2026-12-12T10:00:00Z');
    await Promise.all([recordActivityDay('user-1', now), recordActivityDay('user-1', now)]);
    expect(mocks.upsert).toHaveBeenCalledTimes(1);
  });

  it('fails silently and retries later when the write fails', async () => {
    const now = new Date('2026-12-12T10:00:00Z');
    mocks.upsert.mockResolvedValueOnce({ error: { message: 'offline' } });
    await expect(recordActivityDay('user-1', now)).resolves.toBe(false);
    mocks.upsert.mockRejectedValueOnce(new Error('network'));
    await expect(recordActivityDay('user-1', now)).resolves.toBe(false);
    await expect(recordActivityDay('user-1', now)).resolves.toBe(true);
    expect(mocks.upsert).toHaveBeenCalledTimes(3);
  });

  it('does nothing without a signed-in user', async () => {
    await expect(recordActivityDay(null)).resolves.toBe(false);
    expect(mocks.from).not.toHaveBeenCalled();
  });
});
