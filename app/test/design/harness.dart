// Ported from: (test harness — no React counterpart)
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

bool _fontsLoaded = false;

/// Registers the bundled TTFs so goldens render real glyphs instead of boxes, including the app's default UI
/// family (`AFonts.ui`, Plus Jakarta Sans UI).
Future<void> loadAnacanFonts() async {
  if (_fontsLoaded) return;
  _fontsLoaded = true;
  const families = <String, String>{
    'Nunito': 'assets/fonts/nunito',
    'Inter': 'assets/fonts/inter',
    'Noto Sans Arabic': 'assets/fonts/noto_sans_arabic',
    'Plus Jakarta Sans UI': 'assets/fonts/plus_jakarta_sans',
  };
  for (final e in families.entries) {
    // STORE_SKIP_FONTS=Nunito,Inter leaves those slots to the fonts the store-shot test loads.
    if ((Platform.environment['STORE_SKIP_FONTS'] ?? '').split(',').contains(e.key)) continue;
    final loader = FontLoader(e.key);
    final files = Directory(e.value).listSync().whereType<File>().where((f) => f.path.endsWith('.ttf')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      final bytes = f.readAsBytesSync();
      loader.addFont(Future<ByteData>.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    }
    await loader.load();
  }
}

/// Pumps, then lets SVG decoding (flutter_svg compiles off the fake-async zone) and raster image decoding finish.
Future<void> settleSvgs(WidgetTester tester) async {
  for (final e in find.byType(Image).evaluate().toList()) {
    if (!e.mounted) continue;
    await tester.runAsync(() => precacheImage((e.widget as Image).image, e));
  }
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pump();
  }
  await tester.pump(const Duration(seconds: 2));
}
