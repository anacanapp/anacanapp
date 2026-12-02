// v4 goldens of the Baby tracker: artboards Gundelik (day view) and QeydElave (entry form) at 390x844.
import 'dart:io';

import 'package:anacan/design/design.dart';
import 'package:anacan/domain/js_compat.dart';
import 'package:anacan/features/tools/baby_tracker/baby_log_form.dart';
import 'package:anacan/features/tools/baby_tracker/baby_tracker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;

import '../../../design/harness.dart' show loadAnacanFonts, settleSvgs;
import 'support/baby_tools_harness.dart';

Future<void> _loadUiFont() async {
  final loader = FontLoader(AFonts.ui);
  final files = Directory('assets/fonts/plus_jakarta_sans').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    loader.addFont(Future<ByteData>.value(ByteData.view(Uint8List.fromList(f.readAsBytesSync()).buffer)));
  }
  await loader.load();
}

void main() {
  setUpAll(() async {
    await BabyToolsHarness.loadRealI18n();
    await loadAnacanFonts();
    await _loadUiFont();
  });

  // Wednesday 2 December 2026, 12:30 (the artboard's day).
  final now = DateTime(2026, 12, 2, 12, 30);
  late BabyToolsHarness h;

  setUp(() {
    h = BabyToolsHarness(nowMs: now.millisecondsSinceEpoch);
    DomainClock.setSystemTime(now);
    h.repo.children = [childRow('c1', name: 'Atlas', birth: '2025-11-01', gender: 'boy')];
  });
  tearDown(DomainClock.reset);

  Map<String, dynamic> log(String id, String type, DateTime start, {DateTime? end, String? feed, String? diaper, String? notes}) => {
        'id': id,
        'user_id': 'u1',
        'child_id': 'c1',
        'log_type': type,
        'start_time': jsToIsoString(start),
        'end_time': end == null ? null : jsToIsoString(end),
        'feed_type': feed,
        'diaper_type': diaper,
        'notes': notes,
        'created_at': jsToIsoString(start),
      };

  Future<void> pumpFrame(WidgetTester tester, Widget child, {bool scroll = true}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: h.toolOverrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAnacanTheme(Brightness.light, locale: const Locale('az'), lite: false),
        builder: (context, nav) => MediaQuery(
          data: const MediaQueryData(size: Size(390, 844), padding: EdgeInsets.only(top: 47), disableAnimations: true),
          child: AToastHost(child: nav!),
        ),
        // The shell: status-bar spacer over the viewport-fixed v4 background, the tab in one scroll view.
        home: scroll
            ? V4PageBackground(
                child: Column(children: [
                  const SizedBox(height: 47),
                  Expanded(child: Builder(builder: (ctx) => MediaQuery.removePadding(context: ctx, removeTop: true, child: SingleChildScrollView(child: child)))),
                ]),
              )
            : child,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await settleSvgs(tester);
  }

  testWidgets('Gundelik: day view', (tester) async {
    final d = DateTime(2026, 12, 2);
    DateTime at(int h, int m, [int dayOffset = 0]) => DateTime(d.year, d.month, d.day + dayOffset, h, m);
    h.repo.logs.addAll([
      log('s1', 'sleep', at(5, 0), end: at(7, 10), notes: 'Gecə yuxusu'),
      log('f1', 'feeding', at(7, 30), end: at(7, 45), feed: 'breast_left'),
      log('d1', 'diaper', at(8, 40), diaper: 'wet'),
      log('s2', 'sleep', at(9, 50), end: at(11, 0), notes: 'Gündüz yuxusu'),
      log('f2', 'feeding', at(11, 0), feed: 'solid', notes: 'Tərəvəz püresi · 120 q'),
      log('f3', 'feeding', at(11, 40), feed: 'formula', notes: '150 ml'),
      log('d2', 'diaper', at(12, 5), diaper: 'dirty'),
      // Monday and Tuesday of the same week.
      log('p1', 'sleep', at(13, 0, -2), end: at(15, 30, -2)),
      log('p2', 'feeding', at(9, 0, -2), feed: 'formula', notes: '120 ml'),
      log('p3', 'diaper', at(10, 0, -1), diaper: 'wet'),
      log('p4', 'sleep', at(12, 0, -1), end: at(13, 40, -1)),
    ]);
    await pumpFrame(tester, BabyTracker(onBack: () {}));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await settleSvgs(tester);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/v4_gundelik.png'));
    await h.finish(tester);
  });

  testWidgets('QeydElave: entry form', (tester) async {
    await pumpFrame(
      tester,
      BabyLogForm(initialCategory: 'feeding', initialFeedType: 'solid', initialTime: now, onClose: () {}),
      scroll: false,
    );
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/v4_qeyd_elave.png'));
    await h.finish(tester);
  });
}
