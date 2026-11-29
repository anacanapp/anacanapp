// Ported from: (Sakit design test, no React counterpart) — renders the Sakit mommy home to a PNG for a side-by-side
// check against design/sakit/sakit_anacan_5_analiq.jpg. Runs only with SAKIT_PREVIEW_OUT=<png path> (the file is
// written there; nothing is compared). The water and appointments slots are wired with fake home data so their
// Sakit variants show too.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:anacan/core/i18n/date_utils.dart' show ensureDateLocales;
import 'package:anacan/domain/js_compat.dart';
import 'package:anacan/features/baby/hooks/use_children.dart';
import 'package:anacan/features/home/appointments/upcoming_appointments.dart';
import 'package:anacan/features/home/dashboard/water_widget.dart';
import 'package:anacan/domain/dates/local_date.dart' show todayKey;
import 'package:anacan/features/home/data/home_repository.dart';
import 'package:anacan/features/home_mommy/mommy_dashboard.dart';
import 'package:anacan/features/home_mommy/mommy_home_slots.dart';
import 'package:flutter/widgets.dart' hide FocusManager;
import 'package:flutter_test/flutter_test.dart';

import '../../design/harness.dart';
import 'support/mommy_fixture.dart';
import 'support/mommy_harness.dart';
import 'support/sakit_art.dart';

class _PreviewHomeRepository implements HomeRepository {
  @override
  Future<List<Map<String, dynamic>>> dailyLogs(String userId) async => [
        {'id': 'd1', 'user_id': userId, 'log_date': todayKey(), 'water_intake': 5},
      ];

  @override
  Future<List<Map<String, dynamic>>> appointments(String userId) async => [
        {
          'id': 'a1', 'user_id': userId, 'title': '6 ay peyvəndi', 'description': null, 'event_date': '2026-11-28',
          'event_time': '11:00:00', 'event_type': 'appointment', 'reminder_enabled': true, 'created_at': '2026-11-01T00:00:00Z',
        },
        {
          'id': 'a2', 'user_id': userId, 'title': 'Pediatr müayinəsi', 'description': null, 'event_date': '2026-12-06',
          'event_time': '10:30:00', 'event_type': 'test', 'reminder_enabled': false, 'created_at': '2026-11-01T00:00:00Z',
        },
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<List<Map<String, dynamic>>>.value(const []);
}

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
    // Optional SAKIT_PREVIEW_BIRTH=YYYY-MM-DD: the selected child's birth date (hero baby of another age group).
    final birth = Platform.environment['SAKIT_PREVIEW_BIRTH'];
    if (birth != null && birth.isNotEmpty) h.repo.children[0] = childRow('c1', name: 'Aylin', birth: birth, due: birth, gender: 'girl');
    tester.view.physicalSize = const Size(780, 5600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(mommyApp(
      overrides: [
        ...h.overrides,
        homeRepositoryProvider.overrideWithValue(_PreviewHomeRepository()),
        mommyHomeSlotsProvider.overrideWithValue(MommyHomeSlots(slots: {
          MommySlot.upcomingAppointments: (context, _) => UpcomingAppointments(now: () => DateTime(2026, 11, 27)),
          MommySlot.waterWidget: (context, _) => const WaterWidget(variant: WaterWidgetVariant.anacan),
        })),
      ],
      child: const MommyDashboard(),
    ));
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
