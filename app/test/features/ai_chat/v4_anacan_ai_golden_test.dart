// v4 "Yeni Dizayn" goldens of the Anacan.AI tab (artboard AnacanAI, 390x844): the chat framed like the shell
// (status bar 47, viewport-fixed V4PageBackground, the tab box ending 110px above the bottom, floating nav).
import 'package:anacan/design/design.dart';
import 'package:anacan/design/gallery.dart' show GalleryFrame;
import 'package:anacan/features/ai_chat/ai_chat_inputs.dart' show aiChatClockProvider;
import 'package:anacan/features/ai_chat/ai_chat_logic.dart' show AiWomanContext;
import 'package:anacan/features/baby/models/child.dart' show Child, getChildAge;
import 'package:anacan/features/ai_chat/ai_chat_screen.dart';
import 'package:anacan/features/ai_chat/ai_voice.dart';
import 'package:anacan/features/chat/data/chat.dart' show ChatMediaFile;
import 'package:anacan/features/chat/platform/chat_audio.dart' show ChatAudioRecorder;
import 'package:anacan/shell/nav/ids.dart';
import 'package:anacan/shell/shell_inputs.dart' show BottomNavStyle;
import 'package:anacan/shell/widgets/bottom_nav_capsule.dart' show BottomNavBar;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../design/harness.dart';
import 'support.dart';

class _SilentRecorder implements ChatAudioRecorder {
  @override
  Future<void> open() async {}
  @override
  Future<void> start() async {}
  @override
  Future<ChatMediaFile?> stop() async => null;
  @override
  Future<void> release() async {}
}

class _Frame extends StatelessWidget {
  const _Frame();
  @override
  Widget build(BuildContext context) => V4PageBackground(
        child: Stack(children: [
          const Positioned(left: 0, right: 0, top: 47, bottom: 110, child: AIChatScreen()),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: BottomNavBar(activeTab: ShellTab.ai, onTabChange: (_) {}, style: BottomNavStyle.v4),
          ),
        ]),
      );
}

Future<void> _golden(WidgetTester tester, String name) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await settleSvgs(tester);
  await expectLater(find.byType(GalleryFrame), matchesGoldenFile('goldens/$name.png'));
}

void main() {
  setUpAll(() async {
    await loadAnacanFonts();
    await loadV4UiFont();
  });

  testWidgets('golden: v4 AnacanAI welcome (390x844)', (tester) async {
    final env = AiChatEnv(extra: [aiChatClockProvider.overrideWithValue(() => DateTime(2026, 11, 20, 9))]);
    await env.pump(tester, const _Frame(), size: const Size(390, 844));
    await _golden(tester, 'v4_anacan_ai');
    await env.finish(tester);
  });

  testWidgets('golden: v4 AnacanAI conversation (390x844)', (tester) async {
    // A child born 13 months and a few days ago (relative to the real clock the age helper uses): the header shows
    // the artboard's "Atlas · … haqqında bilir" line.
    final now = DateTime.now();
    final born = DateTime(now.year, now.month - 13, now.day - 3);
    final birth = '${born.year}-${born.month.toString().padLeft(2, '0')}-${born.day.toString().padLeft(2, '0')}';
    final atlas = Child.fromRow({'id': 'c1', 'user_id': 'user-1', 'name': 'Atlas', 'birth_date': birth, 'gender': 'boy'});
    final env = AiChatEnv(
      womanContext: AiWomanContext(selectedChild: atlas, childAge: getChildAge(atlas)),
      extra: [aiChatClockProvider.overrideWithValue(() => DateTime(2026, 11, 20, 9))],
    );
    env.history.rows.addAll([
      {'id': 'r1', 'user_id': 'user-1', 'chat_type': 'woman', 'role': 'user', 'content': 'Körpəm gecələr 2-3 dəfə oyanır. Bu normaldır?', 'created_at': '2026-11-20T08:58:00Z'},
      {
        'id': 'r2', 'user_id': 'user-1', 'chat_type': 'woman', 'role': 'assistant', //
        'content': 'Bu yaşda gecə oyanmaları tez-tez olur: diş çıxarma, yeni bacarıqlar yuxunu müvəqqəti poza bilər.\n\n'
            'Yatmazdan əvvəl sabit ritual və qaranlıq, sakit otaq kömək edə bilər.\n\nYüksək hərarət və ya davamlı ağlama olarsa həkimə müraciət edin.',
        'created_at': '2026-11-20T08:59:00Z',
      },
    ]);
    await env.pump(tester, const _Frame(), size: const Size(390, 844));
    await _golden(tester, 'v4_anacan_ai_chat');
    await env.finish(tester);
  });

  testWidgets('golden: v4 AnacanAI voice question (mic, then recording bar)', (tester) async {
    final env = AiChatEnv(extra: [
      aiChatClockProvider.overrideWithValue(() => DateTime(2026, 11, 20, 9)),
      aiVoiceAvailableProvider.overrideWithValue(true),
      aiVoiceRecorderProvider.overrideWithValue(_SilentRecorder.new),
    ]);
    await env.pump(tester, const _Frame(), size: const Size(390, 844));
    await _golden(tester, 'v4_anacan_ai_mic');
    await tester.tap(find.byKey(const ValueKey('ai-mic')));
    await _golden(tester, 'v4_anacan_ai_recording');
    await tester.tap(find.byKey(const ValueKey('ai-voice-cancel')));
    await tester.pump(const Duration(milliseconds: 300));
    await env.finish(tester);
  });
}
