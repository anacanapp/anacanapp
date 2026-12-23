// supermama-video — a short-lived signed URL for one lesson video in the private supermama-videos bucket.
//
//   POST { lesson_id } → { url, expires_at, mime }
// supermama_svc_lesson_media_v1 decides: a free preview (flag free_preview), a course the caller owns, or partner
// staff / Anacan admins previewing in the CRM. The storage path never leaves the server. The player asks again for a
// fresh URL before this one expires (src/lib/supermama/video-url.ts).
import { requireUser } from '../_shared/auth.ts';
import { readJson, reply, serviceClient, userCors, UUID } from '../_shared/supermama.ts';

const TTL_SECONDS = 600;
const REFUSED: Record<string, number> = { login: 401, not_found: 404, no_video: 404, feature_off: 403, not_owned: 403 };

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: userCors });
  if (req.method !== 'POST') return reply(405, { error: 'method_not_allowed' });
  const auth = await requireUser(req);
  if (auth.error) return auth.error;
  const body = await readJson(req, 1024);
  const lessonId = body && typeof body.lesson_id === 'string' && UUID.test(body.lesson_id) ? body.lesson_id : null;
  if (!lessonId) return reply(400, { error: 'invalid_lesson' });

  const admin = serviceClient();
  const { data, error } = await admin.rpc('supermama_svc_lesson_media_v1', { p_user: auth.user.id, p_lesson: lessonId });
  if (error || !data || typeof data !== 'object') return reply(503, { error: 'unavailable' });
  const media = data as { ok: boolean; reason?: string; path?: string; mime?: string };
  if (!media.ok || !media.path) return reply(REFUSED[media.reason ?? ''] ?? 403, { error: media.reason ?? 'forbidden' });

  const signed = await admin.storage.from('supermama-videos').createSignedUrl(media.path, TTL_SECONDS);
  if (signed.error || !signed.data?.signedUrl) return reply(503, { error: 'unavailable' });
  return reply(200, { url: signed.data.signedUrl, expires_at: new Date(Date.now() + TTL_SECONDS * 1000).toISOString(), mime: media.mime ?? null });
});
