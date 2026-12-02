// Ported from: (v4 golden of the preemie guide, design artboard Preemie.dc.html, 390×844 light az)
import 'package:anacan/domain/js_compat.dart';
import 'package:anacan/features/tools/preemie/preemie_hub.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../baby_tracker/support/baby_tools_harness.dart';
import '../v4_common/v4_golden_harness.dart';

void main() {
  tearDown(DomainClock.reset);

  testWidgets('golden: corrected age tab for a premature child, first item open (Preemie)', (tester) async {
    DomainClock.setSystemTime(DateTime(2026, 11, 27, 10));
    final h = BabyToolsHarness();
    h.repo.children = [childRow('c1', name: 'Aylin', birth: '2026-08-01', due: '2026-09-26')];
    await pumpV4Tool(tester, PreemieHubScreen(onBack: () {}), overrides: h.toolOverrides);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const ValueKey('preemie-item-c1')));
    await tester.pump(const Duration(milliseconds: 400));
    await expectV4Golden(tester, 'v4_preemie');
    await h.finish(tester);
  });
}
