// New Year touches (lib/features/seasonal/new_year.dart).
import 'package:anacan/features/seasonal/new_year.dart';
import 'package:anacan/features/startup/startup_screen.dart';
import 'package:anacan/state/local_store.dart';
import 'package:anacan/state/persisted_store.dart' show localStoreProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('season window (Baku, UTC+4)', () {
    test('22 December to 7 January', () {
      expect(isNewYearSeason(DateTime.utc(2026, 12, 21, 19, 59)), isFalse); // 21 Dec 23:59 Baku
      expect(isNewYearSeason(DateTime.utc(2026, 12, 21, 20)), isTrue); // 22 Dec 00:00 Baku
      expect(isNewYearSeason(DateTime.utc(2026, 12, 31, 12)), isTrue);
      expect(isNewYearSeason(DateTime.utc(2027, 1, 7, 19, 59)), isTrue); // 7 Jan 23:59 Baku
      expect(isNewYearSeason(DateTime.utc(2027, 1, 7, 20)), isFalse); // 8 Jan 00:00 Baku
      expect(isNewYearSeason(DateTime.utc(2027, 6, 1)), isFalse);
    });
    test('Baku day key', () => expect(bakuDay(DateTime.utc(2026, 12, 31, 21)), '2027-01-01'));
  });

  Future<LocalStore> pump(WidgetTester tester, {required bool season, bool reduced = false, LocalStore? store}) async {
    final s = store ?? LocalStore.memory();
    await tester.pumpWidget(ProviderScope(
      overrides: [newYearSeasonProvider.overrideWithValue(season), localStoreProvider.overrideWithValue(s)],
      child: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Overlay(initialEntries: [OverlayEntry(builder: (_) => const Center(child: NewYearGreeting()))]),
        ),
      ),
    ));
    await tester.pump();
    return s;
  }

  testWidgets('out of season nothing shows', (tester) async {
    await pump(tester, season: false);
    expect(find.byKey(const ValueKey('new-year-greeting')), findsNothing);
    expect(find.byKey(const ValueKey('new-year-snowfall')), findsNothing);
  });

  testWidgets('in season: the greeting, and the snowfall once a day for 3 seconds', (tester) async {
    final store = await pump(tester, season: true);
    expect(find.text('Yeni iliniz mübarək'), findsOneWidget);
    expect(find.byKey(const ValueKey('new-year-snowfall')), findsOneWidget);
    expect(store.getItem(NewYearGreeting.snowKey), bakuDay(DateTime.now()));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.byKey(const ValueKey('new-year-snowfall')), findsNothing);
    // Same day again: no snow.
    await tester.pumpWidget(const SizedBox());
    await pump(tester, season: true, store: store);
    expect(find.byKey(const ValueKey('new-year-snowfall')), findsNothing);
    expect(find.text('Yeni iliniz mübarək'), findsOneWidget);
  });

  testWidgets('reduced motion: greeting without snow', (tester) async {
    final store = await pump(tester, season: true, reduced: true);
    expect(find.text('Yeni iliniz mübarək'), findsOneWidget);
    expect(find.byKey(const ValueKey('new-year-snowfall')), findsNothing);
    expect(store.getItem(NewYearGreeting.snowKey), isNull);
  });

  testWidgets('the snowfall never takes taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(children: [
        GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++, child: const SizedBox.expand()),
        const NewYearSnowfall(),
      ]),
    ));
    await tester.tapAt(const Offset(200, 200));
    expect(taps, 1);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('splash shows the star only in season', (tester) async {
    await tester.pumpWidget(const Directionality(textDirection: TextDirection.ltr, child: StartupScreen(dark: false)));
    expect(find.byKey(const ValueKey('startup-new-year-star')), findsNothing);
    await tester.pumpWidget(const Directionality(textDirection: TextDirection.ltr, child: StartupScreen(dark: false, newYear: true)));
    expect(find.byKey(const ValueKey('startup-new-year-star')), findsOneWidget);
  });
}
