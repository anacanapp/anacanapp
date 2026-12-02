// Ported from: (v4 golden of the baby photoshoot step 1, design artboard Fotosessiya.dc.html, 390×844 light az)
import 'package:anacan/features/tools/data/data.dart';
import 'package:anacan/features/tools/photoshoot/baby_photoshoot.dart';
import 'package:flutter_test/flutter_test.dart';

import '../media_common/media_harness.dart';
import '../v4_common/v4_golden_harness.dart';

class _NoOptions implements ToolsDataSource {
  @override
  Future<List<Map<String, dynamic>>> select(TableQuery query) async => <Map<String, dynamic>>[];
}

void main() {
  testWidgets('golden: photoshoot photo step, empty gallery (Fotosessiya)', (tester) async {
    final env = MediaEnv();
    await pumpV4Tool(tester, BabyPhotoshoot(onBack: () {}), overrides: [...env.overrides, toolsDataSourceProvider.overrideWithValue(_NoOptions())]);
    await settle(tester);
    await expectV4Golden(tester, 'v4_photoshoot');
  });
}
