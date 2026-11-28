// Ported from: (Sakit design test, no React counterpart) — renders the top of the Sakit mommy home to a PNG for a
// side-by-side check against design/sakit/sakit_anacan_5_analiq.jpg. Runs only with SAKIT_PREVIEW_OUT=<png path>
// (the file is written there; nothing is compared).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:anacan/core/i18n/date_utils.dart' show ensureDateLocales;
import 'package:anacan/domain/js_compat.dart';
import 'package:anacan/features/baby/hooks/use_children.dart';
import 'package:anacan/features/home_mommy/mommy_dashboard.dart';
import 'package:flutter/widgets.dart' hide FocusManager;
import 'package:flutter_test/flutter_test.dart';

import '../../design/harness.dart';
import 'support/mommy_fixture.dart';
import 'support/mommy_harness.dart';
import 'support/sakit_art.dart';

void main() {
  final out = Platform.environment['SAKIT_PREVIEW_OUT'];
  setUpAll(() async {
    await ensureDateLocales();
    await loadAnacanFonts();
  });
  tearDown(DomainClock.reset);

  testWidgets('sakit mommy home preview', (tester) async {
    resetChildrenSeedGuard();
    final h = MommyHarness(babyBirthDate: '2026-05-20');
    seedMommyFixture(h);
    tester.view.physicalSize = const Size(780, 4400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(mommyApp(overrides: h.overrides, child: const MommyDashboard()));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await precacheSakitArt(tester);
    await settleSvgs(tester);
    final element = find.byType(WidgetsApp).evaluate().first;
    await tester.runAsync(() async {
      final image = await captureImage(element);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(out!).writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    await h.finish(tester);
  }, skip: out == null || out.isEmpty);
}
