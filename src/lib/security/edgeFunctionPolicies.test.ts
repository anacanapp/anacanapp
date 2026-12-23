import { readFileSync, readdirSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { buildVenuePayload, validatePin } from '../../../supabase/functions/admin-partner-venue-save/venue.ts';
import {
  PERSONAL_DATA_DELETIONS, PERSONAL_DATA_TABLES, RETAINED_ON_ERASURE, USER_STORAGE_PREFIXES,
} from '../../../supabase/functions/_shared/personal-data.ts';

const venue = { name: 'Spa', category_key: 'spa', discount_label: '20%', redemption_cooldown_hours: 24, qr_ttl_seconds: 300,
  is_active: true, is_featured: false, sort_order: 0, countries: ['AZ'] };

describe('admin-partner-venue-save validation', () => {
  it('accepts the admin form shape and never passes pin_hash through', () => {
    const result = buildVenuePayload({ ...venue, pin_hash: '$2b$10$fake', id: 'x', website: 'https://example.az' });
    expect(result.ok).toBe(true);
    if (result.ok) {
      expect(result.value).not.toHaveProperty('pin_hash');
      expect(result.value).not.toHaveProperty('id');
      expect(result.value.website).toBe('https://example.az');
    }
  });

  it('rejects script URLs, bad types and missing required fields', () => {
    expect(buildVenuePayload({ ...venue, website: 'javascript:alert(1)' })).toEqual({ ok: false, field: 'website' });
    expect(buildVenuePayload({ ...venue, qr_ttl_seconds: '300' })).toEqual({ ok: false, field: 'qr_ttl_seconds' });
    expect(buildVenuePayload({ ...venue, countries: ['AZE'] })).toEqual({ ok: false, field: 'countries' });
    const { name: _name, ...missing } = venue;
    expect(buildVenuePayload(missing)).toEqual({ ok: false, field: 'name' });
    expect(buildVenuePayload(null)).toEqual({ ok: false, field: 'venue' });
  });

  it('accepts trimmed 4-12 character PINs only', () => {
    expect(validatePin(' 1234 ')).toBe('1234');
    expect(validatePin('123')).toBeNull();
    expect(validatePin('1234567890123')).toBeNull();
    expect(validatePin('12 34')).toBeNull();
    expect(validatePin(1234)).toBeNull();
  });
});

describe('admin edge functions authorize on the server', () => {
  const root = 'supabase/functions';
  const adminFunctions = readdirSync(root).filter((name) => name.startsWith('admin-'));

  it.each(adminFunctions)('%s checks the admin role from the database', (name) => {
    const source = readFileSync(`${root}/${name}/index.ts`, 'utf8');
    expect(source).toMatch(/requireAdmin\(req\)|rpc\('has_role'/);
  });

  it('the PIN hash is computed only in the server function and verified with the same library', () => {
    const save = readFileSync(`${root}/admin-partner-venue-save/index.ts`, 'utf8');
    const verify = readFileSync(`${root}/partner-verify-redemption/index.ts`, 'utf8');
    expect(save).toMatch(/bcrypt\.hash\(pin, 10\)/);
    expect(verify).toMatch(/bcrypt\.compare\(pin, venue\.pin_hash\)/);
    expect(save.match(/npm:bcryptjs@[\d.]+/)?.[0]).toBe(verify.match(/npm:bcryptjs@[\d.]+/)?.[0]);
    expect(verify).toMatch(/MAX_PIN_FAILURES/);
  });

  it('the pin_hash migration only narrows existing client privileges', () => {
    const sql = readFileSync('supabase/migrations/20261212100000_partner_venue_pin_server_only.sql', 'utf8');
    expect(sql).toMatch(/column_name <> 'pin_hash'/);
    expect(sql).toMatch(/has_table_privilege\(r, 'public\.partner_venues', 'SELECT'\)/);
    expect(sql).not.toMatch(/GRANT\s+SELECT\s+ON\s+public\.partner_venues\s+TO/i);
  });
});

describe('personal data inventory (delete-user-account / export-my-data)', () => {
  it('erases health, messaging and profile data and keeps the Customer.io deletion queue', () => {
    const erased = new Set(PERSONAL_DATA_DELETIONS.map((entry) => entry.table));
    for (const table of ['cycle_history', 'flow_daily_logs', 'period_day_logs', 'daily_logs', 'kick_sessions', 'contractions',
      'baby_logs', 'baby_growth', 'epds_assessments', 'blood_pressure_logs', 'ai_chat_messages', 'direct_messages',
      'partner_messages', 'pregnancy_album_photos', 'baby_photos', 'profiles']) {
      expect(erased.has(table), table).toBe(true);
    }
    for (const table of RETAINED_ON_ERASURE) expect(erased.has(table), table).toBe(false);
    expect(PERSONAL_DATA_DELETIONS.at(-1)).toEqual({ table: 'profiles', column: 'user_id' });
  });

  it('exports every erased table except device tokens and roles', () => {
    const exported = new Set(PERSONAL_DATA_TABLES.filter((entry) => entry.exported).map((entry) => entry.table));
    const notExported = PERSONAL_DATA_TABLES.filter((entry) => !entry.exported).map((entry) => entry.table).sort();
    expect(notExported).toEqual(['device_tokens', 'user_roles']);
    expect(exported.has('payment_transactions')).toBe(true);
  });

  it('removes files only under the caller folder', () => {
    const id = '33333333-3333-4333-8333-333333333333';
    for (const { prefix } of USER_STORAGE_PREFIXES(id)) expect(prefix.endsWith(id)).toBe(true);
  });

  it('delete-user-account and export-my-data derive the user only from the verified token', () => {
    const del = readFileSync('supabase/functions/delete-user-account/index.ts', 'utf8');
    const exp = readFileSync('supabase/functions/export-my-data/index.ts', 'utf8');
    expect(del).toMatch(/const userId = user\.id/);
    expect(exp).toMatch(/const userId = user\.id/);
    expect(exp).not.toMatch(/body\??\.\w*user/i);
    expect(del).not.toMatch(/req\.json\(\)/);
  });
});
