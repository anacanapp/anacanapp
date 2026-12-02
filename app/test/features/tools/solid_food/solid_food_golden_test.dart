// Ported from: (v4 golden of the solid food guide, design artboard ElaveQida.dc.html, 390×844 light az)
import 'package:anacan/core/offline/offline.dart';
import 'package:anacan/domain/js_compat.dart';
import 'package:anacan/features/baby/hooks/use_children.dart' show childrenCacheKey;
import 'package:anacan/features/tools/solid_food/solid_food_guide.dart';
import 'package:flutter_test/flutter_test.dart';

import '../baby_tracker/support/baby_tools_harness.dart';
import '../v4_common/v4_golden_harness.dart';

void main() {
  setUpAll(BabyToolsHarness.loadRealI18n);
  tearDown(DomainClock.reset);

  testWidgets('golden: stage tab of a 7 month old (ElaveQida)', (tester) async {
    DomainClock.setSystemTime(DateTime(2026, 11, 27, 10));
    final h = BabyToolsHarness();
    h.repo.children = [childRow('c1', name: 'Aylin', birth: '2026-04-20')];
    OfflineCache(h.store).writeCache(childrenCacheKey, 'u1', h.repo.children);
    await pumpV4Tool(tester, SolidFoodGuide(onBack: () {}), overrides: h.toolOverrides);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    await expectV4Golden(tester, 'v4_solid_food');
    await h.finish(tester);
  });
}
