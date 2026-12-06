import { assertEquals } from 'jsr:@std/assert@1';
import { cleanTranscript, normalizeVoiceMimeType, parseVoiceRequest } from './transcribe.ts';

Deno.test('mime types', () => {
  assertEquals(normalizeVoiceMimeType('audio/m4a'), 'audio/mp4');
  assertEquals(normalizeVoiceMimeType('audio/ogg;codecs=opus'), 'audio/ogg');
  assertEquals(normalizeVoiceMimeType('video/mp4'), null);
  assertEquals(normalizeVoiceMimeType(undefined), null);
});

Deno.test('request validation', () => {
  assertEquals(parseVoiceRequest({}), { error: 'audio_required' });
  assertEquals(parseVoiceRequest({ audioBase64: 'AAAA', mimeType: 'audio/flac', durationSeconds: 3 }), { error: 'unsupported_format' });
  assertEquals(parseVoiceRequest({ audioBase64: 'AAAA', mimeType: 'audio/m4a', durationSeconds: 0.4 }), { error: 'too_short' });
  assertEquals(parseVoiceRequest({ audioBase64: 'AAAA', mimeType: 'audio/m4a', durationSeconds: 90 }), { error: 'too_long' });
  assertEquals(parseVoiceRequest({ audioBase64: 'A'.repeat(2_000_001), mimeType: 'audio/m4a', durationSeconds: 5 }), { error: 'too_large' });
  assertEquals(parseVoiceRequest({ audioBase64: 'AAAA', mimeType: 'audio/m4a', durationSeconds: 5, language: 'ru' }), {
    audioBase64: 'AAAA', mimeType: 'audio/mp4', durationSeconds: 5, language: 'ru',
  });
  assertEquals((parseVoiceRequest({ audioBase64: 'AAAA', mimeType: 'audio/m4a', durationSeconds: 5, language: 'xx-1' }) as { language: string }).language, 'az');
});

Deno.test('transcript cleaning', () => {
  assertEquals(cleanTranscript('  "Körpəm niyə gecə oyanır?"  '), 'Körpəm niyə gecə oyanır?');
  assertEquals(cleanTranscript('<<EMPTY>>'), '');
  assertEquals(cleanTranscript(null), '');
});
