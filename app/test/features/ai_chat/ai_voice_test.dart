// Voice questions: mic button on an empty composer, recording bar, transcript into the composer, errors.
import 'dart:typed_data';

import 'package:anacan/features/ai_chat/ai_chat_screen.dart';
import 'package:anacan/features/ai_chat/ai_voice.dart';
import 'package:anacan/features/chat/data/chat.dart' show ChatMediaFile;
import 'package:anacan/features/chat/platform/chat_audio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

class _FakeRecorder implements ChatAudioRecorder {
  _FakeRecorder({this.openError});
  final Object? openError;
  bool opened = false, started = false, released = false;

  @override
  Future<void> open() async {
    if (openError != null) throw openError!;
    opened = true;
  }

  @override
  Future<void> start() async => started = true;

  @override
  Future<ChatMediaFile?> stop() async => ChatMediaFile(Uint8List.fromList(List.filled(64, 7)), 'audio/mp4');

  @override
  Future<void> release() async => released = true;
}

Future<void> _settle(WidgetTester tester, [int ms = 500]) async {
  for (var i = 0; i < ms ~/ 50; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

EditableText _input(WidgetTester tester) => tester.widget<EditableText>(find.byKey(const ValueKey('ai-input')));

void main() {
  test('appendTranscript / formatVoiceElapsed', () {
    expect(appendTranscript('', ' Salam '), 'Salam');
    expect(appendTranscript('Körpəm  ', 'niyə ağlayır?'), 'Körpəm niyə ağlayır?');
    expect(appendTranscript('abc', '  '), 'abc');
    expect(formatVoiceElapsed(const Duration(seconds: 7)), '0:07');
    expect(formatVoiceElapsed(const Duration(seconds: 65)), '1:05');
  });

  List<Override> voice(_FakeRecorder Function() recorder, AiVoiceTranscriber transcriber, {bool available = true}) => [
        aiVoiceAvailableProvider.overrideWithValue(available),
        aiVoiceRecorderProvider.overrideWithValue(recorder),
        aiVoiceTranscriberProvider.overrideWithValue(transcriber),
      ];

  testWidgets('no mic where voice is unavailable (web, tests): the send button stays', (tester) async {
    final env = AiChatEnv(extra: voice(_FakeRecorder.new, ({required audio, required mimeType, required duration, required language}) async => const AiVoiceText(''), available: false));
    await env.pump(tester, const AIChatScreen());
    await _settle(tester);
    expect(find.byKey(const ValueKey('ai-mic')), findsNothing);
    expect(find.byKey(const ValueKey('ai-send')), findsOneWidget);
    await env.finish(tester);
  });

  testWidgets('record → stop → the transcript lands in the composer (not sent)', (tester) async {
    final rec = _FakeRecorder();
    final calls = <(String, Duration, String)>[];
    final env = AiChatEnv(
      extra: voice(() => rec, ({required audio, required mimeType, required duration, required language}) async {
        calls.add((mimeType, duration, language));
        return const AiVoiceText('Körpəm gecələr niyə oyanır?');
      }),
    );
    await env.pump(tester, const AIChatScreen());
    await _settle(tester);
    expect(find.byKey(const ValueKey('ai-send')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('ai-mic')));
    await _settle(tester, 300);
    expect(rec.opened && rec.started, isTrue);
    expect(find.byKey(const ValueKey('ai-voice-bar')), findsOneWidget);
    expect(find.textContaining('Dinləyirəm…'), findsOneWidget);

    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1100)));
    await tester.tap(find.byKey(const ValueKey('ai-voice-stop')));
    await _settle(tester, 300);
    expect(calls.single.$1, 'audio/mp4');
    expect(calls.single.$2, greaterThanOrEqualTo(kAiVoiceMinDuration));
    expect(calls.single.$3, 'az');
    expect(find.byKey(const ValueKey('ai-voice-bar')), findsNothing);
    expect(_input(tester).controller.text, 'Körpəm gecələr niyə oyanır?');
    expect(find.byKey(const ValueKey('ai-send')), findsOneWidget);
    expect(env.consumed, 0); // the question is only sent when the user taps send
    expect(rec.released, isTrue);
    await env.finish(tester);
  });

  testWidgets('cancel discards the recording without a request', (tester) async {
    final rec = _FakeRecorder();
    var requests = 0;
    final env = AiChatEnv(extra: voice(() => rec, ({required audio, required mimeType, required duration, required language}) async {
      requests++;
      return const AiVoiceText('x');
    }));
    await env.pump(tester, const AIChatScreen());
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('ai-mic')));
    await _settle(tester, 300);
    await tester.tap(find.byKey(const ValueKey('ai-voice-cancel')));
    await _settle(tester, 300);
    expect(requests, 0);
    expect(rec.released, isTrue);
    expect(find.byKey(const ValueKey('ai-mic')), findsOneWidget);
    await env.finish(tester);
  });

  testWidgets('microphone permission denied shows the permission toast', (tester) async {
    final env = AiChatEnv(
      extra: voice(() => _FakeRecorder(openError: const ChatAudioException('NotAllowedError')),
          ({required audio, required mimeType, required duration, required language}) async => const AiVoiceText('x')),
    );
    await env.pump(tester, const AIChatScreen());
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('ai-mic')));
    await _settle(tester, 300);
    expect(find.text('Mikrofon icazəsi lazımdır'), findsOneWidget);
    expect(find.byKey(const ValueKey('ai-voice-bar')), findsNothing);
    await env.finish(tester);
  });

  testWidgets('daily limit opens the paywall; empty transcript shows a hint', (tester) async {
    var n = 0;
    final env = AiChatEnv(extra: voice(_FakeRecorder.new, ({required audio, required mimeType, required duration, required language}) async {
      n++;
      return n == 1 ? const AiVoiceLimit() : const AiVoiceText('');
    }));
    await env.pump(tester, const AIChatScreen());
    await _settle(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('ai-mic')));
      await _settle(tester, 200);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1100)));
      await tester.tap(find.byKey(const ValueKey('ai-voice-stop')));
      await _settle(tester, 300);
      if (i == 0) {
        expect(env.paywalls, hasLength(1));
        await tester.tap(find.text('Standard Premium paywall'));
        await _settle(tester, 300);
      }
    }
    expect(find.text('Səs aydın eşidilmədi. Yenidən cəhd edin.'), findsOneWidget);
    await env.finish(tester);
  });
}
