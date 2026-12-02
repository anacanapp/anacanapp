// Test helper (no React counterpart): the bundled test fonts plus the v4 UI family (Plus Jakarta Sans UI), which
// test/design/harness.dart does not load.
import 'dart:io';

import 'package:anacan/design/design.dart';
import 'package:flutter/services.dart';

import '../../../design/harness.dart';

bool _loaded = false;

Future<void> loadMommyV4Fonts() async {
  await loadAnacanFonts();
  if (_loaded) return;
  _loaded = true;
  final loader = FontLoader(AFonts.ui);
  final files = Directory('assets/fonts/plus_jakarta_sans').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    loader.addFont(Future<ByteData>.value(ByteData.view(Uint8List.fromList(f.readAsBytesSync()).buffer)));
  }
  await loader.load();
}
