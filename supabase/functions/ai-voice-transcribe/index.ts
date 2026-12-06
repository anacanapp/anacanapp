// ai-voice-transcribe — speech-to-text for Anacan.AI voice questions.
// The app records a short question (<= 60 s), sends it here, gets the text back and puts it in the composer,
// where the user can edit it and send it as a normal chat message (dr-anacan-chat counts that message).
// The audio is only forwarded to the model for this one request; it is never stored or logged.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { callGeminiSmart } from '../_shared/vertex-ai.ts';
import { LANGUAGE_NAMES } from '../_shared/languages.ts';
import { checkModerationAccess } from '../_shared/auth.ts';
import { checkDailyLimit, limitExceededResponse } from '../_shared/usage-limit.ts';
import { cleanTranscript, parseVoiceRequest, transcriptionPrompt } from './transcribe.ts';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type, x-supabase-client-platform, x-supabase-client-platform-version, x-supabase-client-runtime, x-supabase-client-runtime-version',
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, 'Content-Type': 'application/json' } });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) return json({ error: 'Unauthorized' }, 401);
    const supabase = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError || !user) return json({ error: 'Unauthorized' }, 401);

    const moderationError = await checkModerationAccess(user.id, 'ai-voice-transcribe');
    if (moderationError) return moderationError;

    let body: unknown;
    try {
      body = await req.json();
    } catch {
      return json({ error: 'invalid_json' }, 400);
    }
    const parsed = parseVoiceRequest(body);
    if ('error' in parsed) return json({ error: parsed.error }, 400);

    // A voice question becomes a chat message: only transcribe while the user still has AI chat quota today.
    // (Checked, not consumed: dr-anacan-chat consumes it when the question is sent.)
    const timeZone = typeof (body as Record<string, unknown>)?.timeZone === 'string' ? (body as Record<string, string>).timeZone : undefined;
    const usage = await checkDailyLimit(user.id, 'ai_chat', timeZone);
    if (!usage.allowed) return limitExceededResponse(corsHeaders, usage.limit);

    const languageName = LANGUAGE_NAMES[parsed.language] ?? LANGUAGE_NAMES.az;
    const response = await callGeminiSmart('gemini-2.5-flash', {
      contents: [{
        role: 'user',
        parts: [
          { inlineData: { mimeType: parsed.mimeType, data: parsed.audioBase64 } },
          { text: transcriptionPrompt(languageName) },
        ],
      }],
      generationConfig: { temperature: 0, topK: 1, topP: 0.1, maxOutputTokens: 600, thinkingConfig: { thinkingBudget: 0 } },
    });
    if (!response.ok) {
      console.error('ai-voice-transcribe model error', response.status);
      return json({ error: 'transcription_failed' }, 502);
    }
    const data = await response.json();
    const parts = data?.candidates?.[0]?.content?.parts;
    const raw = Array.isArray(parts) ? parts.map((p: { text?: unknown }) => (typeof p?.text === 'string' ? p.text : '')).join('') : '';
    const text = cleanTranscript(raw);
    return json({ text, empty: text.length === 0 });
  } catch (e) {
    console.error('ai-voice-transcribe error', e instanceof Error ? e.message : 'unknown');
    return json({ error: 'internal_error' }, 500);
  }
});
