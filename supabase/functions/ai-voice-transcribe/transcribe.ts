/**
 * Pure helpers of ai-voice-transcribe (no I/O), kept apart so they can be unit tested.
 */

/** Recording formats the native app sends (record package: m4a/AAC on iOS and Android, Ogg/Opus, WAV, web WebM). */
const AUDIO_MIME_TYPES: Record<string, string> = {
  'audio/webm': 'audio/webm',
  'audio/ogg': 'audio/ogg',
  'audio/opus': 'audio/ogg',
  'audio/mp4': 'audio/mp4',
  'audio/m4a': 'audio/mp4',
  'audio/x-m4a': 'audio/mp4',
  'audio/aac': 'audio/aac',
  'audio/wav': 'audio/wav',
  'audio/x-wav': 'audio/wav',
};

/** A supported type (parameters such as `;codecs=opus` ignored) → its model type; anything else → null. */
export function normalizeVoiceMimeType(value: unknown): string | null {
  if (typeof value !== 'string' || value.trim() === '') return null;
  const base = value.split(';')[0].trim().toLowerCase();
  return AUDIO_MIME_TYPES[base] ?? null;
}

/** Longest question accepted (seconds) and the largest base64 payload (~60 s of 64 kbps AAC is ~640 KB). */
export const MAX_SECONDS = 60;
export const MIN_SECONDS = 1;
export const MAX_BASE64_CHARS = 2_000_000;

export type VoiceRequestError = 'audio_required' | 'unsupported_format' | 'too_short' | 'too_long' | 'too_large';

export interface VoiceRequest {
  audioBase64: string;
  mimeType: string;
  durationSeconds: number;
  language: string;
}

/** Validates the JSON body; returns the parsed request or the error code. */
export function parseVoiceRequest(body: unknown): VoiceRequest | { error: VoiceRequestError } {
  const b = (body && typeof body === 'object' ? body : {}) as Record<string, unknown>;
  const audio = typeof b.audioBase64 === 'string' ? b.audioBase64.trim() : '';
  if (!audio) return { error: 'audio_required' };
  if (audio.length > MAX_BASE64_CHARS) return { error: 'too_large' };
  const mimeType = normalizeVoiceMimeType(b.mimeType);
  if (!mimeType) return { error: 'unsupported_format' };
  const duration = typeof b.durationSeconds === 'number' && Number.isFinite(b.durationSeconds) ? b.durationSeconds : 0;
  if (duration < MIN_SECONDS) return { error: 'too_short' };
  if (duration > MAX_SECONDS + 2) return { error: 'too_long' };
  const language = typeof b.language === 'string' && /^[a-z]{2}$/.test(b.language) ? b.language : 'az';
  return { audioBase64: audio, mimeType, durationSeconds: duration, language };
}

/** The transcription instruction: verbatim, in the speaker's language, no answer, no commentary. */
export function transcriptionPrompt(languageName: string): string {
  return [
    'Transcribe this voice message verbatim. It is a question a parent asks a baby-care assistant.',
    `The speaker most likely speaks ${languageName}; if they clearly speak another language, transcribe in that language.`,
    'Write it in that language\'s normal script with correct punctuation. Do not translate, summarise, answer or add anything.',
    'If there is no intelligible speech, return exactly: <<EMPTY>>',
    'Return only the transcript text.',
  ].join('\n');
}

/** Cleans the model output: trims, drops wrapping quotes, maps the empty marker to ''. Caps the length. */
export function cleanTranscript(raw: unknown): string {
  if (typeof raw !== 'string') return '';
  let t = raw.trim();
  if (t.includes('<<EMPTY>>')) return '';
  t = t.replace(/^["“«']+|["”»']+$/g, '').trim();
  return t.length > 1000 ? t.slice(0, 1000) : t;
}
