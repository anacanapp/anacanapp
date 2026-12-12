import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { PERSONAL_DATA_DELETIONS, USER_STORAGE_PREFIXES } from '../_shared/personal-data.ts'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

type Admin = ReturnType<typeof createClient>

/** Removes every object below `prefix` (recursively). Best effort, bounded. */
async function removeStoragePrefix(admin: Admin, bucket: string, prefix: string, budget = { left: 20000 }): Promise<void> {
  const folders: string[] = []
  const files: string[] = []
  for (let offset = 0; budget.left > 0; offset += 1000) {
    const { data, error } = await admin.storage.from(bucket).list(prefix, { limit: 1000, offset })
    if (error) { console.log(`[delete-user-account] storage list skipped (${bucket})`); return }
    if (!data?.length) break
    for (const entry of data) {
      const path = `${prefix}/${entry.name}`
      if ((entry as { id?: unknown }).id == null) folders.push(path)
      else files.push(path)
      budget.left--
    }
    if (data.length < 1000) break
  }
  for (let i = 0; i < files.length; i += 100) {
    const { error } = await admin.storage.from(bucket).remove(files.slice(i, i + 100))
    if (error) console.log(`[delete-user-account] storage remove failed (${bucket})`)
  }
  for (const folder of folders) await removeStoragePrefix(admin, bucket, folder, budget)
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response(null, { headers: corsHeaders })
  }

  try {
    const authHeader = req.headers.get('Authorization')
    if (!authHeader) {
      return new Response(JSON.stringify({ error: 'No authorization header' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      })
    }

    // Create client with user's token to get their ID
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!
    const supabaseAnonKey = Deno.env.get('SUPABASE_ANON_KEY')!
    const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!

    const userClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    })

    const { data: { user }, error: userError } = await userClient.auth.getUser()
    if (userError || !user) {
      return new Response(JSON.stringify({ error: 'Invalid user' }), {
        status: 401,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      })
    }

    const userId = user.id

    // Service role only after the caller is authenticated; every filter below
    // is the caller's own ID, never a request field.
    const adminClient = createClient(supabaseUrl, supabaseServiceKey)

    // Files first: rows (e.g. album/photo tables) point at these paths.
    for (const { bucket, prefix } of USER_STORAGE_PREFIXES(userId)) {
      try {
        await removeStoragePrefix(adminClient, bucket, prefix)
      } catch {
        console.log(`[delete-user-account] storage cleanup skipped (${bucket})`)
      }
    }

    // Personal rows. A table or column missing in this database is logged and
    // skipped; the auth account is still deleted. Records kept on purpose
    // (payments, moderation, Customer.io deletion queue) are listed in
    // _shared/personal-data.ts.
    let failed = 0
    for (const { table, column } of PERSONAL_DATA_DELETIONS) {
      try {
        const { error } = await adminClient.from(table).delete().eq(column, userId)
        if (error) { failed++; console.log(`[delete-user-account] ${table}.${column} skipped: ${error.code ?? 'error'}`) }
      } catch {
        failed++
        console.log(`[delete-user-account] ${table}.${column} skipped`)
      }
    }
    if (failed) console.log(`[delete-user-account] ${failed} table deletions skipped`)

    // Delete the auth user
    const { error: deleteError } = await adminClient.auth.admin.deleteUser(userId)
    if (deleteError) {
      console.error('Error deleting auth user:', deleteError)
      return new Response(JSON.stringify({ error: 'Failed to delete account' }), {
        status: 500,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      })
    }

    return new Response(JSON.stringify({ success: true }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    })
  } catch (error) {
    console.error('Delete account error:', error)
    return new Response(JSON.stringify({ error: 'Internal server error' }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    })
  }
})
