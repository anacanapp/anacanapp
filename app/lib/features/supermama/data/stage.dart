// Ported from: src/lib/supermama/stage.ts
//
// The optional "pregnancy week / baby age" note of a request. It is health data, so it is only sent when the person
// ticks the separate box (share_stage); the server drops it otherwise.

import '../../../core/text/utf16_safe.dart';

const int _dayMs = 86400000;

/// `fill(template, vars)` of feature-text: `{name}` placeholders, unknown names stay.
String smFill(String template, Map<String, Object?> vars) =>
    template.replaceAllMapped(RegExp(r'\{([A-Za-z_][A-Za-z0-9_]*)\}'), (m) => vars.containsKey(m[1]) ? '${vars[m[1]]}' : m[0]!);

/// `Math.round` (halves up).
int _jsRound(double v) => (v + 0.5).floor();

int? pregnancyWeekFromDue(DateTime dueDate, DateTime now) {
  final daysLeft = _jsRound((dueDate.millisecondsSinceEpoch - now.millisecondsSinceEpoch) / _dayMs);
  final week = ((280 - daysLeft) / 7).floor();
  return week >= 1 && week <= 42 ? week : null;
}

int? babyMonths(DateTime birth, DateTime now) {
  if (birth.isAfter(now)) return null;
  var months = (now.year - birth.year) * 12 + now.month - birth.month;
  if (now.day < birth.day) months -= 1;
  return months >= 0 && months <= 36 ? months : null;
}

String _cut(String s) => safeSlice(s, 0, 60);

/// `stageNote(input, text)`.
String? stageNote({
  required String? lifeStage,
  required DateTime? dueDate,
  required DateTime? babyBirthDate,
  required DateTime now,
  required String stageWeek,
  required String stageBaby,
}) {
  if (lifeStage == 'bump' && dueDate != null) {
    final week = pregnancyWeekFromDue(dueDate, now);
    return week != null ? _cut(smFill(stageWeek, {'n': week})) : null;
  }
  if (lifeStage == 'mommy' && babyBirthDate != null) {
    final months = babyMonths(babyBirthDate, now);
    return months != null ? _cut(smFill(stageBaby, {'n': months})) : null;
  }
  return null;
}
