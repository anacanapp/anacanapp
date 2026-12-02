import { describe, expect, it, vi } from 'vitest';
import { BUSINESS_COPY } from './business-copy';
import { sendBusinessLead, BUSINESS_LEAD_FUNCTION } from './Business';

const shape = (value: unknown): unknown => Array.isArray(value) ? value.map(shape) : value && typeof value === 'object'
  ? Object.fromEntries(Object.entries(value).map(([k, v]) => [k, shape(v)])) : typeof value;

describe('business page copy', () => {
  it('has the same structure in az, ru and en', () => {
    const az = JSON.stringify(Object.keys(BUSINESS_COPY.az).sort());
    for (const code of ['ru', 'en'] as const) {
      expect(JSON.stringify(Object.keys(BUSINESS_COPY[code]).sort())).toBe(az);
      expect(BUSINESS_COPY[code].faq.length).toBe(BUSINESS_COPY.az.faq.length);
      expect(BUSINESS_COPY[code].packages.map(p => !!p.highlight)).toEqual(BUSINESS_COPY.az.packages.map(p => !!p.highlight));
      expect(BUSINESS_COPY[code].sizes.map(([v]) => v)).toEqual(BUSINESS_COPY.az.sizes.map(([v]) => v));
      expect(shape(BUSINESS_COPY[code].stages)).toEqual(shape(BUSINESS_COPY.az.stages));
    }
  });
  it('uses no em dash in English and no loan word "dekret" in Azerbaijani', () => {
    expect(JSON.stringify(BUSINESS_COPY.en)).not.toContain('—');
    expect(JSON.stringify(BUSINESS_COPY.az).toLowerCase()).not.toContain('dekret');
  });
  it('form sizes match the business-lead function', () => {
    expect(BUSINESS_COPY.az.sizes.map(([v]) => v)).toEqual(['1–49', '50–249', '250–999', '1000+']);
  });
});

describe('sendBusinessLead', () => {
  it('posts JSON and reads the outcome', async () => {
    const post = vi.fn(async () => new Response(JSON.stringify({ ok: true }), { status: 200 }));
    expect(await sendBusinessLead({ company: 'X' }, post as unknown as typeof fetch)).toBe('ok');
    expect(post).toHaveBeenCalledWith(BUSINESS_LEAD_FUNCTION, expect.objectContaining({ method: 'POST' }));
    const limited = vi.fn(async () => new Response(JSON.stringify({ ok: false, error: 'rate_limited' }), { status: 200 }));
    expect(await sendBusinessLead({}, limited as unknown as typeof fetch)).toBe('rate_limited');
    const down = vi.fn(async () => { throw new Error('offline'); });
    expect(await sendBusinessLead({}, down as unknown as typeof fetch)).toBe('failed');
  });
});
