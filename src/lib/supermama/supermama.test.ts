import { describe, expect, it, vi } from 'vitest';
import { hubVisible, parseSupermamaFlags, SUPERMAMA_FLAG_KEYS, SUPERMAMA_FLAGS_OFF } from './flags';
import { promoDiscount, promoFromUrl, promoPrice } from './pricing';
import { needsRefresh, refreshDelay, resumePosition, VideoUrlKeeper } from './video-url';
import { purchaseChannel, startWebCheckout } from './purchase';
import { babyMonths, pregnancyWeekFromDue, stageNote } from './stage';
import { createLabelBatcher } from './labels';
import { createSupermamaApi, SmError, smInvoke, smRpc, type SmClient, type SupermamaApi } from './api';

const allOn = Object.fromEntries(SUPERMAMA_FLAG_KEYS.map((k) => [k, true]));

describe('supermama flags', () => {
  it('has 14 flags, all off by default', () => {
    expect(SUPERMAMA_FLAG_KEYS).toHaveLength(14);
    expect(Object.values(SUPERMAMA_FLAGS_OFF).every((v) => v === false)).toBe(true);
  });
  it('turns nothing on without the master switch', () => {
    const flags = parseSupermamaFlags({ ...allOn, enabled: false });
    expect(Object.values(flags).some(Boolean)).toBe(false);
    expect(hubVisible(flags)).toBe(false);
  });
  it('only accepts real true values', () => {
    const flags = parseSupermamaFlags({ enabled: true, courses: 'true', booking: 1, services: true });
    expect(flags.courses).toBe(false);
    expect(flags.booking).toBe(false);
    expect(flags.services).toBe(true);
  });
  it('falls back to off for malformed answers and reads JSON strings', () => {
    for (const raw of [null, undefined, 'nope', [], 42]) expect(parseSupermamaFlags(raw)).toEqual(SUPERMAMA_FLAGS_OFF);
    expect(parseSupermamaFlags(JSON.stringify({ enabled: true, courses: true })).courses).toBe(true);
  });
  it('shows the partner page only when a section is on', () => {
    expect(hubVisible(parseSupermamaFlags({ enabled: true, home_card: true }))).toBe(false);
    expect(hubVisible(parseSupermamaFlags({ enabled: true, requests: true }))).toBe(true);
  });
});

describe('supermama promo pricing (same vectors as supabase/tests/supermama.sql)', () => {
  it.each([
    ['pct', 50, 14.99, 7.5, 7.49],
    ['pct', 10, 14.99, 1.5, 13.49],
    ['pct', 100, 14.99, 14.99, 0],
    ['fixed', 5, 14.99, 5, 9.99],
    ['fixed', 20, 14.99, 14.99, 0],
    ['price', 9.99, 14.99, 5, 9.99],
    ['price', 20, 14.99, 0, 14.99],
  ] as const)('%s %s of %s', (kind, value, list, discount, price) => {
    expect(promoDiscount(kind, value, list)).toBe(discount);
    expect(promoPrice(kind, value, list)).toBe(price);
  });
  it('never goes below zero or above the list price', () => {
    expect(promoDiscount('pct', 150, 14.99)).toBe(14.99);
    expect(promoDiscount('pct', -5, 14.99)).toBe(0);
    expect(promoDiscount('fixed', Number.NaN, 14.99)).toBe(0);
  });
  it('reads a promo code from a QR link', () => {
    expect(promoFromUrl('?promo=mama10')).toBe('MAMA10');
    expect(promoFromUrl('?promo=<script>')).toBe('');
    expect(promoFromUrl('')).toBe('');
  });
});

describe('signed video URL refresh', () => {
  it('refreshes a minute before expiry', () => {
    const video = { url: 'https://x/v', expiresAt: 1_000_000 };
    expect(needsRefresh(video, 1_000_000 - 120_000)).toBe(false);
    expect(needsRefresh(video, 1_000_000 - 60_000)).toBe(true);
    expect(needsRefresh(null)).toBe(true);
    expect(refreshDelay(video, 1_000_000 - 600_000)).toBe(540_000);
    expect(refreshDelay(video, 1_000_000)).toBe(0);
  });
  it('shares one request between concurrent callers and refetches when stale', async () => {
    let now = 0;
    let n = 0;
    const fetcher = vi.fn(async () => ({ url: `https://x/${++n}`, expiresAt: now + 600_000 }));
    const keeper = new VideoUrlKeeper(fetcher, () => now);
    const [a, b] = await Promise.all([keeper.get(), keeper.get()]);
    expect(fetcher).toHaveBeenCalledTimes(1);
    expect(a.url).toBe(b.url);
    expect((await keeper.get()).url).toBe('https://x/1');
    now = 550_000;
    expect((await keeper.get()).url).toBe('https://x/2');
    expect((await keeper.get(true)).url).toBe('https://x/3');
    keeper.invalidate();
    expect(keeper.value).toBeNull();
  });
  it('resumes at the saved second unless finished', () => {
    expect(resumePosition({ position_sec: 125 }, 600)).toBe(125);
    expect(resumePosition({ position_sec: 125, completed: true }, 600)).toBe(0);
    expect(resumePosition({ position_sec: 597 }, 600)).toBe(0);
    expect(resumePosition(null, 600)).toBe(0);
  });
});

describe('course payment', () => {
  it('pays only by Epoint card, on every platform', () => {
    expect(purchaseChannel(true)).toBe('epoint');
    expect(purchaseChannel(false)).toBe('none');
  });
  it('sends the platform with the checkout for reporting', async () => {
    const epointStart = vi.fn().mockResolvedValue({ checkout_url: 'https://epoint.az/x' });
    await startWebCheckout({ epointStart } as unknown as SupermamaApi, 'c1', null, 'az', 'ios');
    expect(epointStart).toHaveBeenCalledWith('c1', null, 'az', 'ios');
  });
  it('only follows https checkout links', async () => {
    const api = (result: unknown) => ({ epointStart: vi.fn().mockResolvedValue(result) }) as unknown as SupermamaApi;
    await expect(startWebCheckout(api({ checkout_url: 'https://epoint.az/x' }), 'c1', null, 'az')).resolves.toEqual({ kind: 'redirect', url: 'https://epoint.az/x' });
    await expect(startWebCheckout(api({ checkout_url: 'javascript:alert(1)' }), 'c1', null, 'az')).resolves.toEqual({ kind: 'error', code: 'checkout_unavailable' });
    await expect(startWebCheckout(api({ free: true }), 'c1', 'FREE', 'az')).resolves.toEqual({ kind: 'free' });
  });
});

describe('supermama api errors', () => {
  it('reads the function error code from the response body', async () => {
    const client = {
      rpc: vi.fn(),
      functions: { invoke: vi.fn().mockResolvedValue({ data: null, error: { context: new Response(JSON.stringify({ error: 'not_owned' }), { status: 403 }) } }) },
    } as unknown as SmClient;
    await expect(smInvoke(client, 'supermama-video', {})).rejects.toMatchObject({ code: 'not_owned' });
  });
  it('maps RPC refusals to their SM_ code', async () => {
    const client = {
      rpc: vi.fn().mockResolvedValue({ data: null, error: { message: 'SM_FEATURE_OFF: courses' } }),
      functions: { invoke: vi.fn() },
    } as unknown as SmClient;
    await expect(createSupermamaApi(client).course('c1', 'az')).rejects.toMatchObject({ code: 'SM_FEATURE_OFF' });
  });
});

describe('supermama notifications flush', () => {
  const make = (error: unknown = null) => ({
    rpc: vi.fn().mockResolvedValue({ data: null, error }),
    functions: { invoke: vi.fn().mockResolvedValue({ data: { ok: true }, error: null }) },
  });
  it('sends queued pushes after an answer, a booking change, a class change, a request or a cancel', async () => {
    for (const name of ['supermama_crm_question_answer_v1', 'supermama_crm_booking_save_v1', 'supermama_crm_class_save_v1',
      'supermama_crm_class_delete_v1', 'supermama_request_v1', 'supermama_booking_cancel_v1']) {
      const client = make();
      await smRpc(client as unknown as SmClient, name, {});
      expect(client.functions.invoke, name).toHaveBeenCalledWith('supermama-crm', { body: { action: 'notify_flush' } });
    }
  });
  it('does not flush after reads or failed calls, and a failed flush never breaks the action', async () => {
    const read = make();
    await smRpc(read as unknown as SmClient, 'supermama_crm_leads_v1', {});
    expect(read.functions.invoke).not.toHaveBeenCalled();
    const failed = make({ message: 'SM_STAFF_ONLY' });
    await expect(smRpc(failed as unknown as SmClient, 'supermama_crm_question_answer_v1', {})).rejects.toMatchObject({ code: 'SM_STAFF_ONLY' });
    expect(failed.functions.invoke).not.toHaveBeenCalled();
    const broken = make();
    broken.functions.invoke = vi.fn().mockRejectedValue(new Error('offline'));
    await expect(smRpc(broken as unknown as SmClient, 'supermama_request_v1', {})).resolves.toBeNull();
  });
});

describe('stage note', () => {
  const text = { stage_week: '{n}. həftə', stage_baby: 'Körpə {n} aylıq' };
  const now = new Date('2026-12-12T10:00:00Z');
  it('computes the pregnancy week and baby age', () => {
    expect(pregnancyWeekFromDue(new Date('2027-03-20T10:00:00Z'), now)).toBe(26);
    expect(babyMonths(new Date('2026-09-01T10:00:00Z'), now)).toBe(3);
    expect(babyMonths(new Date('2027-01-01T10:00:00Z'), now)).toBeNull();
  });
  it('writes a note only for bump and mommy stages', () => {
    expect(stageNote({ lifeStage: 'bump', dueDate: new Date('2027-03-20T10:00:00Z'), babyBirthDate: null, now }, text)).toBe('26. həftə');
    expect(stageNote({ lifeStage: 'mommy', dueDate: null, babyBirthDate: new Date('2026-09-01T10:00:00Z'), now }, text)).toBe('Körpə 3 aylıq');
    expect(stageNote({ lifeStage: 'flow', dueDate: null, babyBirthDate: null, now }, text)).toBeNull();
  });
});

describe('community label batcher', () => {
  it('batches lookups into one call and caches answers', async () => {
    const fetchIds = vi.fn(async (ids: string[]) => ids.filter((id) => id === 'staff'));
    const batcher = createLabelBatcher(fetchIds, 1);
    const [a, b] = await Promise.all([batcher.isStaff('staff'), batcher.isStaff('mum')]);
    expect([a, b]).toEqual([true, false]);
    expect(fetchIds).toHaveBeenCalledTimes(1);
    await batcher.isStaff('staff');
    expect(fetchIds).toHaveBeenCalledTimes(1);
  });
  it('treats a failed lookup as "not staff"', async () => {
    const batcher = createLabelBatcher(async () => { throw new Error('offline'); }, 1);
    await expect(batcher.isStaff('x')).resolves.toBe(false);
  });
});
