// ============================================================
// admin-partner-venue-save: creates or updates a partner venue for the
// admin panel (AdminPartnerVenues.tsx) and hashes the venue PIN on the server.
//
// The browser sends the plain PIN over HTTPS; only this function turns it into
// a bcrypt hash. The hash format is the one partner-verify-redemption already
// checks with bcryptjs, so existing venue hashes keep working unchanged.
//
// Auth: real admin user (requireAdmin -> user_roles), never a client flag.
// Body: { venueId?: uuid, venue: { ...editable fields }, pin?: string }
//       pin is required when venueId is absent (new venue).
// Reply: { id: uuid }
// ============================================================
import { createClient } from 'npm:@supabase/supabase-js@2';
import bcrypt from 'npm:bcryptjs@3.0.3';
import { requireAdmin } from '../_shared/auth.ts';
import { buildVenuePayload, validatePin, isUuid } from './venue.ts';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Cache-Control': 'no-store',
};
const json = (value: unknown, status = 200) =>
  new Response(JSON.stringify(value), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: cors });
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);

  const admin = await requireAdmin(req);
  if (admin.error) return admin.error;

  try {
    const raw = await req.text();
    if (raw.length > 32_768) return json({ error: 'invalid_request' }, 400);
    let body: Record<string, unknown>;
    try { body = JSON.parse(raw); } catch { return json({ error: 'invalid_request' }, 400); }

    const venueId = body?.venueId ?? null;
    if (venueId !== null && !isUuid(venueId)) return json({ error: 'invalid_venue_id' }, 400);

    const built = buildVenuePayload(body?.venue);
    if (!built.ok) return json({ error: 'invalid_venue', field: built.field }, 400);

    const pinGiven = body?.pin !== undefined && body?.pin !== null && body?.pin !== '';
    if (!venueId && !pinGiven) return json({ error: 'pin_required' }, 400);
    const payload: Record<string, unknown> = { ...built.value };
    if (pinGiven) {
      const pin = validatePin(body.pin);
      if (!pin) return json({ error: 'invalid_pin' }, 400);
      payload.pin_hash = await bcrypt.hash(pin, 10);
    }

    const service = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const query = venueId
      ? service.from('partner_venues').update(payload).eq('id', venueId).select('id').maybeSingle()
      : service.from('partner_venues').insert(payload).select('id').single();
    const { data, error } = await query;
    if (error) {
      console.error('[admin-partner-venue-save] write failed:', error.code);
      return json({ error: 'save_failed' }, 500);
    }
    if (!data?.id) return json({ error: 'venue_not_found' }, 404);
    return json({ id: data.id });
  } catch (e) {
    console.error('[admin-partner-venue-save] error:', (e as Error)?.name);
    return json({ error: 'save_failed' }, 500);
  }
});
