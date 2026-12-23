import { describe, expect, it } from 'vitest';
import az from '@/data/corporate/az.json';
import en from '@/data/corporate/en.json';
import ru from '@/data/corporate/ru.json';
import tr from '@/data/corporate/tr.json';
import { corpCodeFromUrl, corpErrorText, normalizeCorpCode, readPendingCorp, savePendingCorp, clearPendingCorp } from './corporate';

describe('corporate programme', () => {
  it('normalises codes', () => {
    expect(normalizeCorpCode(' ac-7kq2m9xp ')).toBe('AC-7KQ2M9XP');
    expect(normalizeCorpCode('ab')).toBeNull();
    expect(normalizeCorpCode('-ABCD')).toBeNull();
  });
  it('reads QR links', () => {
    expect(corpCodeFromUrl('https://app.anacan.az/sirket/ac-1234abcd')).toBe('AC-1234ABCD');
    expect(corpCodeFromUrl('https://app.anacan.az/sirket?kod=AC-1234ABCD')).toBe('AC-1234ABCD');
    expect(corpCodeFromUrl('anacan://sirket/AC-1234ABCD')).toBe('AC-1234ABCD');
    expect(corpCodeFromUrl('https://app.anacan.az/h/AC-1234ABCD')).toBeNull();
    expect(corpCodeFromUrl('https://app.anacan.az/sirket')).toBeNull();
  });
  it('keeps a pending code for 30 days', () => {
    clearPendingCorp();
    expect(savePendingCorp('ac-1234abcd', 1000)).toBe('AC-1234ABCD');
    expect(readPendingCorp(2000)).toBe('AC-1234ABCD');
    expect(readPendingCorp(1000 + 31 * 24 * 3600 * 1000)).toBeNull();
  });
  it('maps every error to copy', () => {
    expect(corpErrorText(az, { ok: false, error: 'corp_other_employer' })).toBe(az.err_other);
    expect(corpErrorText(az, { ok: false, error: 'rate_limited', retry_in: 42 })).toContain('42');
    expect(corpErrorText(az, { ok: false, error: 'whatever' })).toBe(az.err_failed);
  });
  it('has the same keys in every language and no em dash in English', () => {
    for (const copy of [en, ru, tr]) expect(Object.keys(copy).sort()).toEqual(Object.keys(az).sort());
    expect(Object.values(en).join(' ')).not.toContain('—');
  });
});
