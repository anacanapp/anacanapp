// Ported from: (Flutter-only) prototype `upcoming()` (anacanapp/prototype/anacan-prototype.html): the bump home's
//              "Qarşıda" list = the user's appointments merged with pregnancy milestones, soonest first.
//
// HEALTH SAFETY: the milestones are medical schedule items. They are on by default (owner decision, 23 Dec 2026);
// the remote config flag `pregnancy_milestones_enabled` = "false" turns them off at once. Every medical text tells
// the user to confirm with her doctor. [VERIFY] medical board review of weeks and wording is still recommended.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/dates/local_date.dart' show storedCalendarDate;
import '../../../services/remote_config/remote_config.dart' show remoteFlagsServiceProvider;
import '../data/appointments.dart';
import '../plan/home_plan_copy.dart';

/// `pregnancy_milestones_enabled` of this launch (Remote Config, default true). Tests override it.
final homePregnancyMilestonesEnabledProvider =
    Provider<bool>((ref) => ref.watch(remoteFlagsServiceProvider).flags.pregnancyMilestonesEnabled);

/// One pregnancy milestone: [week] after the first day of the last period (week 40 = the estimated due date).
@immutable
class PregnancyMilestone {
  const PregnancyMilestone({
    required this.id,
    required this.week,
    required this.titleAz,
    required this.subAz,
    required this.medical,
    this.toolId,
  });

  /// Copy keys `ms_<id>_title` / `ms_<id>_sub` (@copy.home.plan.*).
  final String id;
  final int week;
  final String titleAz, subAz;

  /// A medical schedule item (test, vaccine, scan): needs the medical board's review.
  final bool medical;

  /// Tool opened on tap (hospital bag).
  final String? toolId;

  String get title => homePlanText('ms_${id}_title', titleAz);
  String get sub => homePlanText('ms_${id}_sub', subAz);
}

// [VERIFY] medical board review required before enabling
// Source: the design prototype's `upcoming()` list, NOT a clinical guideline. Weeks, tests and the vaccine window must
// be checked against the Azerbaijan Ministry of Health antenatal schedule by Anacan's medical board before the
// `pregnancy_milestones_enabled` flag is switched on. The az texts are mirrored (with en / ru) in
// app/tool/home/gen_home_plan_copy.mjs; test/features/home/plan/home_plan_copy_test.dart keeps them equal.
// English back-translation of each az text is in the en table of that generator.
const List<PregnancyMilestone> kPregnancyMilestones = [
  PregnancyMilestone(
    id: 'glucose',
    week: 24,
    titleAz: 'Qlükoza testi',
    subAz: 'Gestasion diabet skrininqi, adətən 24–28-ci həftə. Həkiminizlə dəqiqləşdirin.',
    medical: true,
  ),
  PregnancyMilestone(
    id: 'rh',
    week: 28,
    titleAz: 'Rh faktoru və anemiya analizi',
    subAz: 'Üçüncü trimestrin başlanğıcı. Lazım olub-olmadığını həkiminizlə dəqiqləşdirin.',
    medical: true,
  ),
  PregnancyMilestone(
    id: 'tdap',
    week: 30,
    titleAz: 'Tdap peyvəndi',
    subAz: 'Göy öskürəyə qarşı, adətən 27–36-cı həftə. Həkiminizlə dəqiqləşdirin.',
    medical: true,
  ),
  PregnancyMilestone(
    id: 'us3',
    week: 32,
    titleAz: 'III trimestr USM',
    subAz: 'Körpənin vəziyyəti və çəkisi. Vaxtını həkiminizlə dəqiqləşdirin.',
    medical: true,
  ),
  // Non-medical (behind the same flag for simplicity).
  PregnancyMilestone(id: 'bag', week: 36, titleAz: 'Çanta hazır olsun', subAz: 'Xəstəxana çantasını yoxlayın', medical: false, toolId: 'hospital'),
  PregnancyMilestone(
    id: 'due',
    week: 40,
    titleAz: 'Təxmini doğuş tarixi',
    subAz: 'Bu, təxmini tarixdir. Planınızı həkiminizlə dəqiqləşdirin.',
    medical: false,
  ),
];

/// One row of the "Qarşıda" list.
@immutable
class UpcomingEvent {
  const UpcomingEvent({required this.date, required this.title, required this.sub, this.appointment, this.milestone});
  final DateTime date;
  final String title;
  final String sub;
  final Appointment? appointment;
  final PregnancyMilestone? milestone;
}

/// Calendar date of [m] for a pregnancy whose last period started on [lastPeriod]; the due-date milestone uses
/// [dueDate] when the user has one.
DateTime milestoneDate(PregnancyMilestone m, DateTime lastPeriod, {DateTime? dueDate}) {
  if (m.id == 'due' && dueDate != null) return DateTime(dueDate.year, dueDate.month, dueDate.day);
  return DateTime(lastPeriod.year, lastPeriod.month, lastPeriod.day + m.week * 7);
}

/// `upcoming()`: appointments from [today] on, merged with the milestones (when [milestones] is on) that are still
/// ahead, soonest first (appointments before milestones on the same day), at most [limit].
List<UpcomingEvent> upcomingPregnancyEvents({
  required DateTime today,
  required List<Appointment> appointments,
  required bool milestones,
  DateTime? lastPeriod,
  DateTime? dueDate,
  int limit = 4,
}) {
  final day = DateTime(today.year, today.month, today.day);
  final events = <UpcomingEvent>[
    for (final a in appointments)
      if (storedCalendarDate(a.eventDate) case final d? when !d.isBefore(day))
        UpcomingEvent(date: d, title: a.title, sub: _time(a.eventTime) ?? '', appointment: a),
    if (milestones && lastPeriod != null)
      for (final m in kPregnancyMilestones)
        if (milestoneDate(m, lastPeriod, dueDate: dueDate) case final d when !d.isBefore(day))
          UpcomingEvent(date: d, title: m.title, sub: m.sub, milestone: m),
  ];
  // List.sort is not stable: keep the input order for equal dates explicitly.
  final indexed = events.indexed.toList()
    ..sort((x, y) {
      final c = x.$2.date.compareTo(y.$2.date);
      return c != 0 ? c : x.$1.compareTo(y.$1);
    });
  return [for (final e in indexed.take(limit)) e.$2];
}

String? _time(String? t) => t == null || t.isEmpty ? null : (t.length > 5 ? t.substring(0, 5) : t);
