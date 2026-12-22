// Flutter-only (no React counterpart): the v4 global search sheet (prototype `gsearch` / `gask`, sheet `search`).
import 'package:anacan/design/design.dart';
import 'package:anacan/features/search/global_search_sheet.dart';
import 'package:anacan/features/search/search_inputs.dart';
import 'package:anacan/features/tools/hub/hub_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp, Scaffold, TextField;

import '../../support/i18n_fakes.dart';

class _Harness {
  _Harness({this.loading = false, List<Map<String, dynamic>>? posts}) : posts = posts ?? _posts;

  final bool loading;
  final List<Map<String, dynamic>> posts;
  final List<String> opened = [];
  final List<(String, Map<String, Object?>)> events = [];

  static final List<Map<String, dynamic>> _posts = [
    {'slug': 'qehve-hamilelikde', 'title': 'Hamiləlikdə qəhvə: nə qədər olar?', 'reading_time': 5, 'life_stage': 'bump'},
    {'slug': 'yuxu-rejimi', 'title': 'Körpənin yuxu rejimi', 'reading_time': 7, 'life_stage': 'mommy'},
  ];

  static const List<HubTool> tools = [
    HubTool(id: 'kick-counter', name: 'Təpik sayğacı', description: 'Körpənin hərəkətlərini sayın', icon: AIcons.footprints, stages: ['bump']),
    HubTool(id: 'contraction-timer', name: 'Sancı taymeri', description: 'Sancıların aralığını ölçün', icon: AIcons.timer, stages: ['bump']),
    HubTool(id: 'mood-diary', name: 'Əhval gündəliyi', description: 'Yuxu və əhval qeydləri', icon: AIcons.heart, stages: ['bump', 'mommy']),
  ];

  List<Override> get overrides => [
        globalSearchToolsProvider.overrideWithValue((tools: tools, lifeStage: 'bump')),
        globalSearchArticlesProvider.overrideWithValue((posts: posts, loading: loading)),
        globalSearchActionsProvider.overrideWithValue(GlobalSearchActions(
          openTool: (id) => opened.add('tool:$id'),
          openArticle: (slug) => opened.add('article:$slug'),
          askAi: (q) => opened.add('ai:$q'),
          log: (name, params) => events.add((name, params)),
        )),
      ];

  Future<void> pump(WidgetTester tester, {Widget? home}) async {
    installTestI18n();
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        home: home ?? Scaffold(body: Center(child: Builder(builder: (context) => const GlobalSearchButton(source: 'bump')))),
      ),
    ));
    await tester.pump();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('global-search-button')));
    await tester.pumpAndSettle();
  }
}

Future<void> type(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const ValueKey('global-search-input')), text);
  await tester.pump();
}

void main() {
  testWidgets('the header button opens the sheet with a focused field and the popular pills', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    expect(find.bySemanticsLabel('Axtarış'), findsOneWidget);
    await h.open(tester);
    expect(find.byKey(const ValueKey('global-search-sheet')), findsOneWidget);
    expect(h.events.single.$1, 'global_search_opened');
    expect(h.events.single.$2, {'source': 'bump'});
    final field = tester.widget<TextField>(find.byKey(const ValueKey('global-search-input')));
    expect(field.autofocus, isTrue);
    expect(field.focusNode!.hasFocus, isTrue);
    expect(find.text('TEZ-TEZ AXTARILIR'), findsOneWidget);
    for (final term in ['təpik', 'qəhvə', 'sancı', 'yuxu', 'peyvənd', 'ad', 'təzyiq']) {
      expect(find.byKey(ValueKey('global-search-pill-$term')), findsOneWidget);
    }
    // Nothing else while the field is empty.
    expect(find.text('ALƏTLƏR'), findsNothing);
    expect(find.text('ANACAN.AI'), findsNothing);
  });

  testWidgets('a pill fills the field and shows grouped results (diacritic-insensitive)', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await h.open(tester);
    await tester.tap(find.byKey(const ValueKey('global-search-pill-sancı')));
    await tester.pump();
    expect(find.text('sancı'), findsOneWidget); // the field
    expect(find.text('TEZ-TEZ AXTARILIR'), findsNothing);
    expect(find.text('ALƏTLƏR'), findsOneWidget);
    expect(find.text('Sancı taymeri'), findsOneWidget);
    expect(find.text('Təpik sayğacı'), findsNothing);
    expect(find.text('ANACAN.AI'), findsOneWidget);
    expect(find.text('«sancı» haqqında soruş'), findsOneWidget);

    await type(tester, 'qehve');
    expect(find.text('ALƏTLƏR'), findsNothing);
    expect(find.text('MƏQALƏLƏR'), findsOneWidget);
    expect(find.text('Hamiləlikdə qəhvə: nə qədər olar?'), findsOneWidget);
    expect(find.text('5 dəq'), findsOneWidget);

    // A description match and an article in one search.
    await type(tester, 'yuxu');
    expect(find.text('Əhval gündəliyi'), findsOneWidget);
    expect(find.text('Körpənin yuxu rejimi'), findsOneWidget);
    expect(find.byKey(const ValueKey('global-search-empty')), findsNothing);
  });

  testWidgets('tapping a tool closes the sheet and opens the tool; analytics skip the query text', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await h.open(tester);
    await type(tester, 'tepik');
    await tester.tap(find.byKey(const ValueKey('global-search-tool-kick-counter')));
    await tester.pumpAndSettle();
    expect(h.opened, ['tool:kick-counter']);
    expect(find.byKey(const ValueKey('global-search-sheet')), findsNothing);
    expect(h.events.last.$1, 'global_search_select');
    expect(h.events.last.$2, {'kind': 'tool', 'id': 'kick-counter', 'position': 0, 'query_length': 5});
  });

  testWidgets('tapping an article opens it', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await h.open(tester);
    await type(tester, 'qəhvə');
    await tester.tap(find.byKey(const ValueKey('global-search-article-qehve-hamilelikde')));
    await tester.pumpAndSettle();
    expect(h.opened, ['article:qehve-hamilelikde']);
  });

  testWidgets('"haqqında soruş" hands the trimmed query to Anacan.AI', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await h.open(tester);
    await type(tester, '  qəhvə içmək olar?  ');
    await tester.tap(find.byKey(const ValueKey('global-search-ask')));
    await tester.pumpAndSettle();
    expect(h.opened, ['ai:qəhvə içmək olar?']);
    expect(h.events.last.$2['kind'], 'ai');
  });

  testWidgets('no tool or article: the empty message (not while articles load); clear goes back to the pills', (tester) async {
    final h = _Harness();
    await h.pump(tester);
    await h.open(tester);
    await type(tester, 'zzzz');
    expect(find.byKey(const ValueKey('global-search-empty')), findsOneWidget);
    expect(find.text('Heç nə tapılmadı. Sualınızı Anacan.AI-a verin.'), findsOneWidget);
    expect(find.text('«zzzz» haqqında soruş'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('global-search-clear')));
    await tester.pump();
    expect(find.text('TEZ-TEZ AXTARILIR'), findsOneWidget);
    expect(find.byKey(const ValueKey('global-search-empty')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    final loading = _Harness(loading: true, posts: const []);
    await loading.pump(tester);
    await loading.open(tester);
    await type(tester, 'zzzz');
    expect(find.byKey(const ValueKey('global-search-empty')), findsNothing);
  });
}
