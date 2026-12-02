// Ported from: (v4 golden of the danger signs tool, design artboard TehlukeElametleri.dc.html, 390×844 light az)
import 'package:anacan/domain/health/red_flags.dart';
import 'package:anacan/features/tools/danger_signs/danger_signs_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../pregnancy_common/pregnancy_harness.dart';
import '../v4_common/v4_golden_harness.dart';

void main() {
  testWidgets('golden: postpartum danger signs, first sign open (TehlukeElametleri)', (tester) async {
    final env = PregnancyEnv(store: userStore(user: {'lifeStage': 'mommy'}));
    await pumpV4Tool(tester, DangerSignsScreen(onBack: () {}), overrides: env.overrides);
    final first = getDangerSignsForStage('mommy').first;
    await tester.tap(find.text(first.title));
    await tester.pump();
    await expectV4Golden(tester, 'v4_danger_signs');
    await unmount(tester);
  });
}
