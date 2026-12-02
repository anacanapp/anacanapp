// Ported from: (test harness for the v4 tool screen goldens, no React counterpart)
//
// Pumps a tool body the way the v4 Tools tab shows it at 390×844: the viewport-fixed V4PageBackground, a 47px
// status-bar spacer and the body as a box inside a scroll view (the shell nav is not part of the tool).
import 'dart:io';

import 'package:anacan/core/i18n/date_utils.dart' show ensureDateLocales;
import 'package:anacan/design/design.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;

import '../../../design/harness.dart';
import '../../../support/i18n_fakes.dart';

bool _uiLoaded = false;

/// The bundled fonts plus the v4 UI family (Plus Jakarta Sans UI).
Future<void> loadV4Fonts() async {
  await loadAnacanFonts();
  if (_uiLoaded) return;
  _uiLoaded = true;
  final loader = FontLoader(AFonts.ui);
  final files = Directory('assets/fonts/plus_jakarta_sans').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    loader.addFont(Future<ByteData>.value(ByteData.view(Uint8List.fromList(f.readAsBytesSync()).buffer)));
  }
  await loader.load();
}

/// Pumps [child] as the open tool of the v4 Tools tab (390×844, light, az).
Future<void> pumpV4Tool(WidgetTester tester, Widget child, {List<Override> overrides = const [], Size size = const Size(390, 844)}) async {
  installTestI18n();
  await loadV4Fonts();
  await tester.runAsync(ensureDateLocales);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAnacanTheme(Brightness.light, locale: const Locale('az'), lite: false),
      builder: (context, nav) => MediaQuery(data: MediaQueryData(size: size, disableAnimations: true), child: nav!),
      home: AToastHost(
        child: V4PageBackground(
          child: Column(children: [
            const SizedBox(height: 47),
            Expanded(child: SingleChildScrollView(child: child)),
          ]),
        ),
      ),
    ),
  ));
  await tester.pump();
}

/// Lets SVGs decode, then compares the whole view with `goldens/<name>.png`.
Future<void> expectV4Golden(WidgetTester tester, String name) async {
  await settleSvgs(tester);
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
}
