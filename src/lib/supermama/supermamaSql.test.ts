import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { SUPERMAMA_FLAG_KEYS } from './flags';

const sql = readFileSync('supabase/migrations/20261212150000_supermama.sql', 'utf8');
const code = sql.replace(/--.*$/gm, '');
const manifest = JSON.parse(readFileSync('supabase/migrations/20261212150000_supermama.cdc.json', 'utf8')) as { relations: Array<{ relation: string; cdc: boolean; writer_guard: boolean }> };
const functionNames = [...code.matchAll(/CREATE OR REPLACE FUNCTION public\.(supermama_[a-z0-9_]+)\(/g)].map((m) => m[1]);
const body = (name: string) => {
  const start = code.indexOf(`FUNCTION public.${name}(`);
  const next = code.indexOf('CREATE OR REPLACE FUNCTION', start + 10);
  return code.slice(start, next === -1 ? undefined : next);
};

describe('supermama migration (file only, applied by the operator)', () => {
  it('declares every created table in the CDC manifest, guarded', () => {
    const tables = [...code.matchAll(/CREATE TABLE IF NOT EXISTS public\.([a-z_]+)/g)].map((m) => `public.${m[1]}`);
    expect(tables).toHaveLength(16);
    const declared = new Map(manifest.relations.map((r) => [r.relation, r]));
    for (const table of tables) expect(declared.get(table), table).toMatchObject({ cdc: true, writer_guard: true });
  });

  it('is one transaction with RLS on every table and verifies grants', () => {
    expect(sql).toMatch(/^BEGIN;/m);
    expect(sql.trimEnd()).toMatch(/COMMIT;$/);
    expect(code).toContain("ENABLE ROW LEVEL SECURITY");
    expect(code).toContain("REVOKE ALL ON public.%I FROM PUBLIC, anon, authenticated");
    expect(code).toContain("RAISE EXCEPTION 'SUPERMAMA_RLS_OFF'");
    expect(code).toContain("RAISE EXCEPTION 'SUPERMAMA_GRANTS_TOO_WIDE'");
  });

  it('seeds every flag off', () => {
    const seed = code.slice(code.indexOf("SELECT 'supermama',"), code.indexOf("WHERE NOT EXISTS (SELECT 1 FROM public.app_settings WHERE key = 'supermama')"));
    for (const key of SUPERMAMA_FLAG_KEYS) expect(seed, key).toContain(`'${key}', false`);
    expect(seed).not.toMatch(/, true/);
  });

  it('runs every function as SECURITY DEFINER with a fixed search path', () => {
    expect(functionNames.length).toBeGreaterThan(50);
    for (const name of functionNames) {
      const start = code.indexOf(`FUNCTION public.${name}(`);
      const header = code.slice(start, code.indexOf('AS $$', start));
      expect(header, name).toContain('SECURITY DEFINER');
      expect(header, name).toMatch(/SET search_path = pg_catalog/);
    }
  });

  it('checks a flag, the staff role or the admin role in every app, CRM and admin function', () => {
    for (const name of functionNames) {
      const text = body(name);
      if (name.startsWith('supermama_crm_')) expect(text, name).toMatch(/_sm_require_staff|supermama_crm_me_v1\(\)/);
      else if (name.startsWith('supermama_admin_')) expect(text, name).toContain('_sm_require_admin');
      else if (!name.startsWith('supermama_svc_') && name !== 'supermama_flags_v1') expect(text, name).toMatch(/_sm_require_flag|_sm_flag\(/);
    }
  });

  it('prices orders on the server and keeps the confirmed price', () => {
    expect(code).toMatch(/price_azn numeric\(10, 2\) NOT NULL DEFAULT 14\.99/);
    expect(body('supermama_svc_order_create_v1')).toContain('_sm_price(');
    expect(body('supermama_svc_order_paid_v1')).toMatch(/amount_mismatch/);
  });

  it('requires a medical review before a course is published', () => {
    expect(body('supermama_crm_course_publish_v1')).toContain('SM_MEDICAL_REVIEW_REQUIRED');
  });
});

describe('supermama server wiring', () => {
  it('registers the four functions', () => {
    const toml = readFileSync('supabase/config.toml', 'utf8');
    for (const name of ['supermama-pay', 'supermama-video', 'supermama-widget', 'supermama-crm']) expect(toml).toContain(`[functions.${name}]`);
  });
  it('exports and erases the user tables with the rest of the personal data', () => {
    const personal = readFileSync('supabase/functions/_shared/personal-data.ts', 'utf8');
    for (const table of ['supermama_bookings', 'supermama_leads', 'supermama_questions', 'supermama_lesson_progress', 'supermama_course_access', 'supermama_orders']) {
      expect(personal).toContain(`t('${table}'`);
    }
  });
  it('verifies Supermama payments in the shared Epoint callback', () => {
    const callback = readFileSync('supabase/functions/epoint-payment/index.ts', 'utf8');
    expect(callback).toContain('applySupermamaResult');
    const result = readFileSync('supabase/functions/_shared/supermama-result.ts', 'utf8');
    expect(result).toContain('supermama_svc_order_paid_v1');
    expect(result).toMatch(/get-status|getStatus|status/);
  });
});

describe('supermama notify migration (file only)', () => {
  const notify = readFileSync('supabase/migrations/20261213170000_supermama_notify.sql', 'utf8');
  const notifyCode = notify.replace(/--.*$/gm, '');
  const notifyManifest = JSON.parse(readFileSync('supabase/migrations/20261213170000_supermama_notify.cdc.json', 'utf8')) as { relations: Array<{ relation: string; cdc: boolean; writer_guard: boolean }> };
  it('is one transaction, guards the outbox and declares it', () => {
    expect(notify).toMatch(/^BEGIN;/m);
    expect(notify.trimEnd()).toMatch(/COMMIT;$/);
    expect(notifyCode).toContain('ENABLE ROW LEVEL SECURITY');
    expect(notifyCode).toContain("RAISE EXCEPTION 'SM_NOTIFY_GRANTS_TOO_WIDE'");
    expect(notifyManifest.relations.find((r) => r.relation === 'public.supermama_notify_outbox')).toMatchObject({ cdc: true, writer_guard: true });
  });
  it('adds the four triggers, and none of them can fail the action', () => {
    for (const t of ['supermama_question_notify', 'supermama_booking_notify', 'supermama_class_notify', 'supermama_lead_notify']) {
      expect(notifyCode).toContain(`CREATE TRIGGER ${t}`);
    }
    expect(notifyCode.match(/EXCEPTION WHEN others THEN/g)).toHaveLength(4);
  });
  it('keeps names, phones and question text out of the push text and has no long dashes', () => {
    expect(notifyCode).not.toMatch(/NEW\.(name|phone|question|answer|message)/);
    expect(notify).not.toContain('\u2014');
  });
  it('is erased with the account', () => {
    expect(readFileSync('supabase/functions/_shared/personal-data.ts', 'utf8')).toContain("t('supermama_notify_outbox')");
  });
});
