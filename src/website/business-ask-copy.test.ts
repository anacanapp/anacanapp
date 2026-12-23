import { describe, expect, it } from 'vitest';
import { BUSINESS_ASK_COPY, BUSINESS_ASK_META } from './business-ask-copy';
import { BUSINESS_COPY } from './business-copy';
import { askLeadMessage, buildLetter } from './BusinessAsk';
import { seoTextWidth, SEO_TITLE_MAX, SEO_DESCRIPTION_MAX, SEO_DESCRIPTION_MIN } from './seo';

const LINK = 'https://anacan.az/az/biznes/';

describe('employee page copy', () => {
  it('has the same structure in az, ru and en', () => {
    const keys = (code: 'az' | 'ru' | 'en') => JSON.stringify(Object.keys(BUSINESS_ASK_COPY[code]).sort());
    for (const code of ['ru', 'en'] as const) {
      expect(keys(code)).toBe(keys('az'));
      const c = BUSINESS_ASK_COPY[code], az = BUSINESS_ASK_COPY.az;
      expect(c.faq.length).toBe(az.faq.length);
      expect(c.ways.map(w => w[2])).toEqual(az.ways.map(w => w[2]));
      expect(c.tones.map(([k]) => k)).toEqual(az.tones.map(([k]) => k));
      expect(c.sizes.map(([v]) => v)).toEqual(BUSINESS_COPY.az.sizes.map(([v]) => v));
      expect(c.trust.length).toBe(3);
    }
  });
  it('uses no em dash in English and no loan word "dekret" in Azerbaijani', () => {
    const en = BUSINESS_ASK_COPY.en;
    expect(JSON.stringify(en)).not.toContain('—');
    expect(buildLetter(en, 'formal', { name: 'A', company: 'B', hr: 'C' }, LINK).body).not.toContain('—');
    expect(JSON.stringify(BUSINESS_ASK_COPY.az).toLowerCase()).not.toContain('dekret');
  });
  it('quotes the same start price as the business page', () => {
    expect(BUSINESS_ASK_COPY.az.companyPrice).toContain('1,5 ₼');
    expect(BUSINESS_COPY.az.packages[0].price).toContain('1,5 ₼');
  });
  it('fits search snippet limits', () => {
    for (const [title, description] of Object.values(BUSINESS_ASK_META)) {
      expect(seoTextWidth(title)).toBeLessThanOrEqual(SEO_TITLE_MAX);
      expect(seoTextWidth(description)).toBeGreaterThanOrEqual(SEO_DESCRIPTION_MIN);
      expect(seoTextWidth(description)).toBeLessThanOrEqual(SEO_DESCRIPTION_MAX);
    }
  });
});

describe('ready letter', () => {
  it('fills the fields and links the business page', () => {
    for (const code of ['az', 'ru', 'en'] as const) for (const tone of ['formal', 'short'] as const) {
      const { subject, body } = buildLetter(BUSINESS_ASK_COPY[code], tone, { name: 'Leyla Məmmədova', company: 'Nümunə MMC', hr: 'Aynur xanım' }, LINK);
      expect(subject.length).toBeGreaterThan(5);
      for (const part of ['Leyla Məmmədova', 'Nümunə MMC', 'Aynur xanım', LINK]) expect(body, `${code} ${tone}`).toContain(part);
    }
  });
  it('reads naturally with empty fields', () => {
    const { body } = buildLetter(BUSINESS_ASK_COPY.az, 'formal', { name: '', company: '', hr: '' }, LINK);
    expect(body.startsWith('Hörmətli insan resursları komandası,')).toBe(true);
    expect(body).toContain('Şirkətimiz üçün');
    expect(body.trimEnd().endsWith('Hörmətlə,')).toBe(true);
    expect(buildLetter(BUSINESS_ASK_COPY.az, 'short', { name: '', company: '', hr: '' }, LINK).body.startsWith('Salam!')).toBe(true);
  });
  it('trims and collapses what people type', () => {
    expect(buildLetter(BUSINESS_ASK_COPY.en, 'short', { name: '  Ann  ', company: 'Acme\n Ltd', hr: '' }, LINK).body).toContain('for Acme Ltd?');
  });
});

describe('employee lead message', () => {
  it('records the HR contact and whether the employee may be named', () => {
    const c = BUSINESS_ASK_COPY.az;
    expect(askLeadMessage(c, 'hr@numune.az', false, '')).toBe('İnsan resursları əlaqəsi: hr@numune.az\nAdını şirkətə demək olar: Xeyr');
    expect(askLeadMessage(c, '', true, 'Təşəkkürlər')).toBe('İnsan resursları əlaqəsi: —\nAdını şirkətə demək olar: Bəli\nQeyd: Təşəkkürlər');
  });
});
