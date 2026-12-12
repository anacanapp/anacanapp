// ============================================================
// export-my-data: returns the caller's own personal data as JSON
// (GDPR art. 15 access and art. 20 portability).
//
// Auth: the caller's own JWT. The account is resolved on the server and every
// query filters by that ID; no user ID is accepted from the request. Account
// restrictions do not block this function: data subject rights apply to every
// account.
// Reply: { format, exported_at, account, tables: { <table>: rows[] }, files, notes }
// ============================================================
import { createClient } from 'npm:@supabase/supabase-js@2';
import { PERSONAL_DATA_TABLES, USER_STORAGE_PREFIXES } from '../_shared/personal-data.ts';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Cache-Control': 'no-store',
};
const json = (value: unknown, status = 200) =>
  new Response(JSON.stringify(value), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

const PAGE = 1000;
const MAX_ROWS_PER_TABLE = 20000;
const MAX_FILES = 2000;
const SIGNED_URL_SECONDS = 3600;

type Admin = ReturnType<typeof createClient>;

async function rowsFor(admin: Admin, table: string, column: string, userId: string) {
  const rows: unknown[] = [];
  for (let from = 0; from < MAX_ROWS_PER_TABLE; from += PAGE) {
    const { data, error } = await admin.from(table).select('*').eq(column, userId).range(from, from + PAGE - 1);
    if (error) return { rows, error: error.code ?? 'unavailable' };
    rows.push(...(data ?? []));
    if (!data || data.length < PAGE) return { rows, error: null };
  }
  return { rows, error: 'truncated' };
}

async function listFiles(admin: Admin, bucket: string, prefix: string, out: string[]): Promise<void> {
  const folders: string[] = [];
  for (let offset = 0; out.length < MAX_FILES; offset += 1000) {
    const { data, error } = await admin.storage.from(bucket).list(prefix, { limit: 1000, offset });
    if (error || !data?.length) break;
    for (const entry of data) {
      const path = `${prefix}/${entry.name}`;
      if ((entry as { id?: unknown }).id == null) folders.push(path);
      else if (out.length < MAX_FILES) out.push(path);
    }
    if (data.length < 1000) break;
  }
  for (const folder of folders) {
    if (out.length >= MAX_FILES) return;
    await listFiles(admin, bucket, folder, out);
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: cors });
  if (req.method !== 'POST' && req.method !== 'GET') return json({ error: 'method_not_allowed' }, 405);

  const authHeader = req.headers.get('Authorization') ?? '';
  if (!authHeader.startsWith('Bearer ')) return json({ error: 'Unauthorized' }, 401);

  const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: auth, error: authError } = await admin.auth.getUser(authHeader.slice('Bearer '.length).trim());
  const user = auth?.user;
  if (authError || !user?.id) return json({ error: 'Unauthorized' }, 401);
  const userId = user.id;

  try {
    const tables: Record<string, unknown[]> = {};
    const incomplete: Record<string, string> = {};
    for (const entry of PERSONAL_DATA_TABLES) {
      if (!entry.exported) continue;
      for (const column of entry.columns) {
        const { rows, error } = await rowsFor(admin, entry.table, column, userId);
        const key = entry.columns.length > 1 ? `${entry.table}.${column}` : entry.table;
        if (rows.length) tables[key] = rows;
        // A table missing from this database is not an error for the user.
        if (error && error !== '42P01' && error !== 'PGRST205' && error !== '42703') incomplete[key] = error;
      }
    }

    const files: Record<string, { path: string; url: string | null }[]> = {};
    for (const { bucket, prefix } of USER_STORAGE_PREFIXES(userId)) {
      try {
        const paths: string[] = [];
        await listFiles(admin, bucket, prefix, paths);
        if (!paths.length) continue;
        const signed: { path: string; url: string | null }[] = [];
        for (let i = 0; i < paths.length; i += 100) {
          const chunk = paths.slice(i, i + 100);
          const { data } = await admin.storage.from(bucket).createSignedUrls(chunk, SIGNED_URL_SECONDS);
          chunk.forEach((path, index) => signed.push({ path, url: data?.[index]?.signedUrl ?? null }));
        }
        files[bucket] = signed;
      } catch {
        incomplete[`storage:${bucket}`] = 'unavailable';
      }
    }

    return json({
      format: 'anacan-personal-data-export-v1',
      exported_at: new Date().toISOString(),
      account: {
        id: userId,
        email: user.email ?? null,
        phone: user.phone ?? null,
        created_at: user.created_at ?? null,
        last_sign_in_at: user.last_sign_in_at ?? null,
        providers: (user.app_metadata as { providers?: unknown } | undefined)?.providers ?? null,
      },
      tables,
      files,
      notes: {
        file_links_expire_seconds: SIGNED_URL_SECONDS,
        incomplete,
      },
    });
  } catch (e) {
    console.error('[export-my-data] failed:', (e as Error)?.name);
    return json({ error: 'export_failed' }, 500);
  }
});
