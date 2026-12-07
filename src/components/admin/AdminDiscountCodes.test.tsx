import { describe, expect, it } from 'vitest';
import { conversion, revenueText, validateDraft, type Draft } from './AdminDiscountCodes';

const base: Draft = { code: 'LEYLA20', title: 'Leyla ilə xüsusi qiymət', partner_name: 'Leyla', offering_id: 'influencer_20', percent_off: '20',
  eligibility: 'everyone', new_user_days: '7', max_uses: '', starts_at: '2026-12-07T10:00', ends_at: '', is_active: true, notes: '' };

describe('AdminDiscountCodes', () => {
  it('validates the code form', () => {
    expect(validateDraft(base, true)).toBeNull();
    expect(validateDraft({ ...base, code: 'ab' }, true)).toMatch(/Kod/);
    expect(validateDraft({ ...base, code: '' }, false)).toBeNull();
    expect(validateDraft({ ...base, title: ' ' }, true)).toMatch(/adı/);
    expect(validateDraft({ ...base, offering_id: '' }, true)).toMatch(/offering/);
    expect(validateDraft({ ...base, offering_id: 'has space' }, true)).toMatch(/offering/);
    expect(validateDraft({ ...base, percent_off: '' }, true)).toBeNull();
    expect(validateDraft({ ...base, percent_off: '96' }, true)).toMatch(/1–95/);
    expect(validateDraft({ ...base, eligibility: 'new_users', new_user_days: '0' }, true)).toMatch(/1–90/);
    expect(validateDraft({ ...base, max_uses: '-3' }, true)).toMatch(/Limit/);
    expect(validateDraft({ ...base, ends_at: '2026-12-06T10:00' }, true)).toMatch(/Bitmə/);
  });

  it('keeps revenue per currency and computes conversion', () => {
    expect(revenueText({ USD: 14.99, AZN: 30, EUR: 0 })).toBe('30 AZN · 14.99 USD');
    expect(revenueText(null)).toBe('—');
    expect(conversion({ applied: 8, buyers: 2 })).toBe(25);
    expect(conversion({ applied: 0, buyers: 0 })).toBe(0);
  });
});
