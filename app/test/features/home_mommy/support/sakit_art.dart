// Ported from: (test support) — Sakit design test: decode the 3D art assets before a golden is captured.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Image decoding is real async work: decode every on-screen [Image] and the "Anaya Mesaj" illustration outside
/// the fake clock, then pump so the frames are painted.
Future<void> precacheSakitArt(WidgetTester tester) async {
  final elements = find.byType(Image).evaluate().toList();
  final root = find.byType(WidgetsApp).evaluate().first;
  await tester.runAsync(() async {
    for (final e in elements) {
      await precacheImage((e.widget as Image).image, e);
    }
    await precacheImage(const AssetImage('assets/design_sakit/c_mommy.jpg'), root);
  });
  await tester.pump();
  await tester.pump();
}
