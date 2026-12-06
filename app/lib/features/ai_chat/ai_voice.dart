// Voice questions for Anacan.AI: record a short question with the microphone, send it to the
// `ai-voice-transcribe` edge function (speech-to-text) and put the text into the composer, where the user can
// edit it and send it as a normal chat message. The audio is never stored: it lives in memory until the request
// finishes.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../services/native/mobile_host.dart' show isMobileHost;
import '../chat/platform/chat_audio.dart' show ChatAudioRecorder, chatAudioRecorderProvider;
import 'ai_chat_inputs.dart';

/// Longest voice question; the recording stops by itself at this point (the server accepts up to 60 s).
const Duration kAiVoiceMaxDuration = Duration(seconds: 60);

/// Shorter recordings are discarded without a request (a tap instead of a question).
const Duration kAiVoiceMinDuration = Duration(milliseconds: 900);

/// What the transcription request returned.
sealed class AiVoiceResult {
  const AiVoiceResult();
}

/// The transcript (empty: no intelligible speech).
class AiVoiceText extends AiVoiceResult {
  const AiVoiceText(this.text);
  final String text;
}

/// The free daily AI limit is used up (HTTP 429 from the shared usage gate).
class AiVoiceLimit extends AiVoiceResult {
  const AiVoiceLimit();
}

/// Network / server failure.
class AiVoiceFailed extends AiVoiceResult {
  const AiVoiceFailed();
}

/// POST {backend}/functions/v1/ai-voice-transcribe with the session JWT, like the chat stream request.
typedef AiVoiceTranscriber = Future<AiVoiceResult> Function({
  required List<int> audio,
  required String mimeType,
  required Duration duration,
  required String language,
});

final aiVoiceTranscriberProvider = Provider<AiVoiceTranscriber>((ref) {
  return ({required audio, required mimeType, required duration, required language}) async {
    final backend = ref.read(aiChatBackendProvider);
    final token = await ref.read(aiChatAccessTokenProvider)();
    if (backend == null || token == null) return const AiVoiceFailed();
    try {
      final response = await ref
          .read(aiChatHttpClientProvider)
          .post(
            Uri.parse('${backend.url}/functions/v1/ai-voice-transcribe'),
            headers: {
              'Authorization': 'Bearer $token',
              'apikey': backend.publishableKey,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'audioBase64': base64Encode(audio),
              'mimeType': mimeType,
              'durationSeconds': duration.inMilliseconds / 1000,
              'language': language,
            }),
          )
          .timeout(const Duration(seconds: 45));
      if (response.statusCode == 429) return const AiVoiceLimit();
      if (response.statusCode != 200) return const AiVoiceFailed();
      final body = jsonDecode(response.body);
      final text = body is Map && body['text'] is String ? (body['text'] as String).trim() : '';
      return AiVoiceText(text);
    } on TimeoutException {
      return const AiVoiceFailed();
    } on http.ClientException {
      return const AiVoiceFailed();
    } catch (_) {
      return const AiVoiceFailed();
    }
  };
});

/// Voice questions need the native recorder (the app on iOS / Android); elsewhere the composer has no mic.
final aiVoiceAvailableProvider = Provider<bool>((ref) => isMobileHost);

/// A new microphone recorder per question (the `record` plugin in the app, unavailable elsewhere).
final aiVoiceRecorderProvider = Provider<ChatAudioRecorder Function()>((ref) => ref.watch(chatAudioRecorderProvider));

/// Appends a transcript to what the user already typed (one space between, no double spaces).
String appendTranscript(String current, String transcript) {
  final t = transcript.trim();
  if (t.isEmpty) return current;
  final c = current.trimRight();
  return c.isEmpty ? t : '$c $t';
}

/// `m:ss` of the recording timer.
String formatVoiceElapsed(Duration d) {
  final s = d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
