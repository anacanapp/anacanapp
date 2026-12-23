// supermama-crm — storage work of the super.anacan.az CRM that needs the service role.
//
//   POST { action: 'video_upload_url', lesson_id, ext }       → { path, signed_url } signed upload into supermama-videos
//   POST { action: 'video_attach', lesson_id, path, mime, size, duration? } → saves the file on the lesson, removes the old one
//   POST { action: 'lesson_delete', lesson_id }                → deletes the lesson and its video file
//   POST { action: 'media_upload_url', kind, ext }             → { path, signed_url, public_url } image into supermama-media
//   POST { action: 'notify_flush' }                            → sends the Supermama pushes the database queued (any signed-in
//        caller: the CRM after an answer / booking / class change, the app after a request or a cancel; nothing else is sent)
// Who may do what is decided in the database: staff/manager checks run in supermama_svc_lesson_upload_path_v1 and in the
// CRM RPCs, which are called here with the caller's own token. The service role only signs uploads and removes files.
import { requireUser } from '../_shared/auth.ts';
import { drainSupermamaNotifications } from '../_shared/supermama-notify.ts';
import { callerClient, readJson, reply, serviceClient, smErrorCode, userCors, UUID } from '../_shared/supermama.ts';

const VIDEO_EXT: Record<string, string> = { mp4: 'video/mp4', m4v: 'video/x-m4v', webm: 'video/webm', mov: 'video/quicktime' };
const IMAGE_EXT = new Set(['jpg', 'jpeg', 'png', 'webp']);
const MEDIA_KINDS = new Set(['expert', 'service', 'course', 'banner', 'partner']);

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: userCors });
  if (req.method !== 'POST') return reply(405, { error: 'method_not_allowed' });
  const auth = await requireUser(req);
  if (auth.error) return auth.error;
  const body = await readJson(req, 4096);
  if (!body) return reply(400, { error: 'invalid_payload' });
  const admin = serviceClient();
  const caller = callerClient(req.headers.get('Authorization') || '');
  const lessonId = typeof body.lesson_id === 'string' && UUID.test(body.lesson_id) ? body.lesson_id : null;

  switch (body.action) {
    case 'video_upload_url': {
      const ext = typeof body.ext === 'string' ? body.ext.toLowerCase() : '';
      if (!lessonId || !VIDEO_EXT[ext]) return reply(400, { error: 'invalid_request' });
      const { data, error } = await admin.rpc('supermama_svc_lesson_upload_path_v1', { p_user: auth.user.id, p_lesson: lessonId, p_ext: ext });
      const target = (data ?? {}) as { ok?: boolean; reason?: string; path?: string };
      if (error) return reply(503, { error: 'unavailable' });
      if (!target.ok || !target.path) return reply(target.reason === 'forbidden' ? 403 : 400, { error: target.reason ?? 'forbidden' });
      const signed = await admin.storage.from('supermama-videos').createSignedUploadUrl(target.path);
      if (signed.error || !signed.data) return reply(503, { error: 'unavailable' });
      return reply(200, { path: target.path, signed_url: signed.data.signedUrl, token: signed.data.token, mime: VIDEO_EXT[ext] });
    }
    case 'video_attach': {
      const path = typeof body.path === 'string' ? body.path : '';
      const mime = typeof body.mime === 'string' ? body.mime : '';
      const size = typeof body.size === 'number' && Number.isFinite(body.size) ? Math.round(body.size) : null;
      const duration = typeof body.duration === 'number' && Number.isFinite(body.duration) ? Math.round(body.duration) : null;
      if (!lessonId || !path || !size) return reply(400, { error: 'invalid_request' });
      const { data, error } = await caller.rpc('supermama_crm_lesson_video_set_v1',
        { p_lesson: lessonId, p_path: path, p_mime: mime, p_size: size, p_duration: duration });
      if (error) return reply(400, { error: smErrorCode(error.message) });
      const previous = (data as { previous?: string | null } | null)?.previous;
      if (previous && previous !== path) await admin.storage.from('supermama-videos').remove([previous]);
      return reply(200, { ok: true });
    }
    case 'lesson_delete': {
      if (!lessonId) return reply(400, { error: 'invalid_request' });
      const { data, error } = await caller.rpc('supermama_crm_lesson_delete_v1', { p_lesson: lessonId });
      if (error) return reply(400, { error: smErrorCode(error.message) });
      if (typeof data === 'string' && data) await admin.storage.from('supermama-videos').remove([data]);
      return reply(200, { ok: true });
    }
    case 'media_upload_url': {
      const kind = typeof body.kind === 'string' ? body.kind : '';
      const ext = typeof body.ext === 'string' ? body.ext.toLowerCase() : '';
      if (!MEDIA_KINDS.has(kind) || !IMAGE_EXT.has(ext)) return reply(400, { error: 'invalid_request' });
      const { data: role } = await admin.rpc('supermama_svc_staff_role_v1', { p_user: auth.user.id });
      if (typeof role !== 'string' || role === 'trainer') return reply(403, { error: 'SM_MANAGER_ONLY' });
      const path = `${kind}/${crypto.randomUUID()}.${ext === 'jpeg' ? 'jpg' : ext}`;
      const signed = await admin.storage.from('supermama-media').createSignedUploadUrl(path);
      if (signed.error || !signed.data) return reply(503, { error: 'unavailable' });
      const publicUrl = admin.storage.from('supermama-media').getPublicUrl(path).data.publicUrl;
      return reply(200, { path, signed_url: signed.data.signedUrl, token: signed.data.token, public_url: publicUrl });
    }
    case 'notify_flush': {
      const result = await drainSupermamaNotifications(admin, 20);
      return reply(200, { ok: true, due: result.due, push: result.push });
    }
    default:
      return reply(400, { error: 'unsupported_action' });
  }
});
