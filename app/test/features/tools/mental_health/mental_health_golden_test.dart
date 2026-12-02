// Ported from: (v4 golden of the mental health tracker, design artboard MentalSaglamliq.dc.html, 390×844 light az)
import 'package:anacan/features/tools/kit/kit.dart' show ToolSection, ToolSections, ToolSectionsValue;
import 'package:anacan/features/tools/mental_health/mental_health_tracker.dart';

import '../health_support/health_harness.dart';
import '../v4_common/v4_golden_harness.dart';

void main() {
  toolTest('golden: mood check-in with the hub section tabs (MentalSaglamliq)', (tester) async {
    final h = HealthHarness(user: {'lifeStage': 'mommy'});
    await pumpV4Tool(
      tester,
      ToolSections(
        value: ToolSectionsValue(
          sections: const [ToolSection(id: 'mental-health', label: 'Mental Sağlamlıq'), ToolSection(id: 'mood', label: 'Əhval Gündəliyi')],
          active: 'mental-health',
          onSelect: (_) {},
        ),
        child: MentalHealthTracker(onBack: () {}),
      ),
      overrides: h.overrides,
    );
    await settle(tester);
    await expectV4Golden(tester, 'v4_mental_health');
  });
}
