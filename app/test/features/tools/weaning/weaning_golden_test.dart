// Ported from: (v4 golden of the weaning tool intro, design artboard SuddenAyirma.dc.html, 390×844 light az)
import 'dart:convert';

import 'package:anacan/domain/js_compat.dart';
import 'package:anacan/features/tools/parenting/programme_ports.dart';
import 'package:anacan/features/tools/weaning/weaning_sync.dart';
import 'package:anacan/features/tools/weaning/weaning_tool.dart';
import 'package:flutter_test/flutter_test.dart';

import '../parenting/support/programme_harness.dart';
import '../v4_common/v4_golden_harness.dart';

final DateTime now = DateTime(2026, 11, 9, 10);

void main() {
  tearDown(DomainClock.reset);

  testWidgets('golden: weaning intro, continuing breastfeeding (SuddenAyirma)', (tester) async {
    DomainClock.setSystemTime(now);
    final h = ProgrammeHarness();
    final child = ProgrammeChild(id: 'c1', name: 'Atlas', birthDate: '2025-10-09', gender: 'boy');
    h.inputs = ProgrammeInputs(userId: 'u1', lifeStage: 'mommy', children: [child], selectedChild: child, isPremium: false, weaningSetting: 'on');
    h.store.setItem('anacan.weaning.v1.u1', jsonEncode(emptyLocal(now).copyWith(continueBF: true).toJson()));
    await pumpV4Tool(tester, WeaningTool(onBack: () {}, now: now), overrides: h.providerOverrides);
    await h.flush(tester);
    await expectV4Golden(tester, 'v4_weaning_intro');
    await h.finish(tester);
  });
}
