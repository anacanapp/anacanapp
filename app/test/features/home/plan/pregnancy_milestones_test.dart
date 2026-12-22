// Ported from: (Flutter-only) prototype `upcoming()`: the bump home's "Qarşıda" list: appointments merged with
// pregnancy milestones (behind the `pregnancy_milestones_enabled` remote flag, default off), soonest first.
import 'package:anacan/core/i18n/i18n.dart' show ensureDateLocales;
import 'package:anacan/features/home/appointments/upcoming_appointments.dart' show appointmentSheetOpenerProvider;
import 'package:anacan/features/home/bump/bump_upcoming.dart';
import 'package:anacan/features/home/bump/pregnancy_milestones.dart';
import 'package:anacan/features/home/data/appointments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../home_test_support.dart';

Appointment _appt(String id, String date, {String? time = '10:30:00'}) => Appointment.fromRow({
  'id': id,
  'user_id': 'u1',
  'title': 'Həkim $id',
  'event_date': date,
  'event_time': time,
  'event_type': 'appointment',
  'reminder_enabled': false,
  'created_at': '2026-01-01T00:00:00Z',
});

void main() {
  setUpAll(ensureDateLocales);
  setUp(() async => installRealI18n());

  test('the milestone list is the prototype list, medical items marked', () {
    expect([for (final m in kPregnancyMilestones) (m.id, m.week, m.medical)], [
      ('glucose', 24, true),
      ('rh', 28, true),
      ('tdap', 30, true),
      ('us3', 32, true),
      ('bag', 36, false),
      ('due', 40, false),
    ]);
    // Soft wording: every medical item sends the user to her doctor.
    for (final m in kPregnancyMilestones.where((m) => m.medical)) {
      expect(m.subAz.toLowerCase(), contains('həkiminizlə'), reason: m.id);
    }
    expect(kPregnancyMilestones.firstWhere((m) => m.id == 'bag').toolId, 'hospital');
  });

  test('milestone dates count whole weeks from the last period; the due date prefers the stored one', () {
    final lmp = DateTime(2026, 6, 3);
    final glucose = kPregnancyMilestones.first;
    final due = kPregnancyMilestones.last;
    expect(milestoneDate(glucose, lmp), DateTime(2026, 11, 18));
    expect(milestoneDate(due, lmp), DateTime(2027, 3, 10));
    expect(milestoneDate(due, lmp, dueDate: DateTime(2027, 3, 12, 15)), DateTime(2027, 3, 12));
  });

  group('upcomingPregnancyEvents', () {
    final lmp = DateTime(2026, 6, 3); // week 24 day 2 on 20 Nov 2026
    final today = DateTime(2026, 11, 20, 10);

    test('flag off: only the appointments ahead', () {
      final events = upcomingPregnancyEvents(
        today: today,
        appointments: [_appt('past', '2026-11-19'), _appt('a', '2026-11-20'), _appt('b', '2026-12-01')],
        milestones: false,
        lastPeriod: lmp,
      );
      expect([for (final e in events) e.title], ['Həkim a', 'Həkim b']);
      expect(events.first.sub, '10:30');
    });

    test('flag on: merged, past milestones dropped, soonest first, at most 4', () {
      final events = upcomingPregnancyEvents(
        today: today,
        appointments: [_appt('a', '2026-12-16'), _appt('b', '2027-01-30', time: null)],
        milestones: true,
        lastPeriod: lmp,
      );
      // Week 24 (18 Nov) is past; week 28 = 16 Dec (same day as appointment a, which comes first), 30 = 30 Dec.
      expect([for (final e in events) (e.date, e.appointment?.id ?? e.milestone!.id)], [
        (DateTime(2026, 12, 16), 'a'),
        (DateTime(2026, 12, 16), 'rh'),
        (DateTime(2026, 12, 30), 'tdap'),
        (DateTime(2027, 1, 13), 'us3'),
      ]);
      expect(events[1].title, 'Rh faktoru və anemiya analizi');
    });

    test('no last period: no milestones', () {
      expect(upcomingPregnancyEvents(today: today, appointments: const [], milestones: true), isEmpty);
    });
  });

  group('BumpUpcoming', () {
    Future<HomeTestEnv> pump(WidgetTester tester, {required bool enabled, List<String> opened = const []}) async {
      final env = HomeTestEnv(
        now: DateTime(2027, 1, 20, 10),
        lastPeriod: DateTime(2026, 6, 3), // week 33
        extra: [
          homePregnancyMilestonesEnabledProvider.overrideWithValue(enabled),
          appointmentSheetOpenerProvider.overrideWithValue((context, {appointment, defaultDate}) async {
            opened.add(appointment?.id ?? 'new');
          }),
        ],
      );
      addTearDown(env.dispose);
      env.repo.appointmentRows = [
        {
          'id': 'a1',
          'user_id': 'u1',
          'title': 'Həkim müayinəsi',
          'event_date': '2027-01-22',
          'event_time': '09:00:00',
          'event_type': 'appointment',
          'reminder_enabled': true,
          'created_at': '2026-11-01T00:00:00Z',
        },
      ];
      phoneSurface(tester);
      await tester.pumpWidget(env.wrap(BumpUpcoming(now: () => DateTime(2027, 1, 20, 10)), padded: true));
      await settle(tester);
      return env;
    }

    testWidgets('renders nothing while the flag is off (default)', (tester) async {
      await pump(tester, enabled: false);
      expect(find.byKey(const ValueKey('bump-upcoming')), findsNothing);
      expect(find.text('Qarşıda'), findsNothing);
    });

    testWidgets('flag on: appointments + milestones, chips, disclaimer, taps', (tester) async {
      final opened = <String>[];
      final env = await pump(tester, enabled: true, opened: opened);
      expect(find.text('Qarşıda'), findsOneWidget);
      // 22 Jan appointment, then week 36 bag (10 Feb) and week 40 due date (10 Mar); week 33 scan is past.
      expect(find.text('Həkim müayinəsi'), findsOneWidget);
      expect(find.text('Çanta hazır olsun'), findsOneWidget);
      expect(find.text('Təxmini doğuş tarixi'), findsOneWidget);
      expect(find.text('III trimestr USM'), findsNothing);
      expect(find.text('2 gün'), findsOneWidget);
      // The general disclaimer the app already uses.
      expect(find.text('Tibbi məsləhət əvəzi deyil.'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('bump-upcoming-a1')));
      await tester.tap(find.byKey(const ValueKey('bump-upcoming-ms-bag')));
      await tester.tap(find.byKey(const ValueKey('bump-upcoming-ms-due')));
      await tester.ensureVisible(find.byKey(const ValueKey('bump-upcoming-add')));
      await tester.tap(find.byKey(const ValueKey('bump-upcoming-add')));
      expect(opened, ['a1', 'new']);
      expect(env.nav.map((n) => '$n'), ['tool:hospital']);
    });
  });
}
