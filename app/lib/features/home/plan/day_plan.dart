// Ported from: (Flutter-only) prototype `planItems()` (anacanapp/prototype/anacan-prototype.html): the "Bu günün
//              planı" items of the bump / mommy / flow homes.
//
// Every tick is derived from what the user already logs elsewhere: vitamin intakes of the vitamin tracker, water
// glasses vs the stage's water target (WaterWidget), a kick-counter session today (pregnancy week 28+), the mood of
// today's daily log (mood diary). Items without a tracker in the app (walk, mommy tummy time) are manual ticks kept on
// this device per day. No item carries a medical number: the water goal is the app's existing stage target and the
// kick item only opens the kick counter.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../state/local_store.dart';
import '../bump/bump_v4.dart' show bumpChecksKey, readBumpChecks, writeBumpChecks;
import 'home_plan_copy.dart';

/// Today's state of a tracker owned by another feature (vitamins, kicks). The app root wires the real data
/// (app_wiring.dart); the default is [unavailable], which hides the item.
@immutable
class HomeTrackerToday {
  const HomeTrackerToday({required this.available, this.done = false, this.loading = false, this.count = 0, this.total = 0});

  /// The tracker is not wired, or (vitamins) the user has nothing scheduled: the plan leaves the item out.
  static const HomeTrackerToday unavailable = HomeTrackerToday(available: false);

  final bool available;
  final bool done;

  /// Data still loading: the plan never celebrates on a partial picture.
  final bool loading;

  /// Vitamins: schedules taken today / schedules.
  final int count, total;
}

/// Vitamin tracker today: available when the user has at least one vitamin schedule; done when every schedule has an
/// intake today (`vitamin_intake_logs` of the local day). Default: unavailable.
final homeVitaminsTodayProvider = Provider<HomeTrackerToday>((ref) => HomeTrackerToday.unavailable);

/// Kick counter today: done when a session was saved today (phone's local day). Default: unavailable.
final homeKickSessionTodayProvider = Provider<HomeTrackerToday>((ref) => HomeTrackerToday.unavailable);

/// Pregnancy week from which the plan asks for a kick-counting session (task spec, prototype `p.week >= 28`).
const int kPlanKickFromWeek = 28;

enum DayPlanAction { tool, manual }

/// One row of the plan.
@immutable
class DayPlanItem {
  const DayPlanItem({required this.id, required this.label, this.sub, required this.done, required this.action, this.toolId});
  final String id;
  final String label;
  final String? sub;
  final bool done;
  final DayPlanAction action;

  /// Tool opened on tap ([DayPlanAction.tool]).
  final String? toolId;
}

/// What the plan reads, in one value (pure input of [buildDayPlan]).
@immutable
class DayPlanInputs {
  const DayPlanInputs({
    required this.stage,
    this.pregnancyWeek,
    this.vitamins = HomeTrackerToday.unavailable,
    this.kicks = HomeTrackerToday.unavailable,
    required this.water,
    required this.waterGoal,
    required this.moodLogged,
    this.manual = const {},
  });

  /// `bump` | `mommy` | `flow`.
  final String stage;
  final int? pregnancyWeek;
  final HomeTrackerToday vitamins, kicks;
  final int water, waterGoal;
  final bool moodLogged;

  /// Manual ticks of today ([DayPlanItem.id]s).
  final Set<String> manual;
}

/// `planItems()`: the plan of [inputs.stage], in the prototype's order.
List<DayPlanItem> buildDayPlan(DayPlanInputs inputs) {
  final stage = inputs.stage;
  final mommy = stage == 'mommy';
  return [
    if (inputs.vitamins.available)
      DayPlanItem(
        id: 'vit',
        label: homePlanText('plan_vitamins', 'Vitaminləri qəbul et'),
        sub: inputs.vitamins.total > 1
            ? homePlanText('plan_vitamins_sub', '{taken}/{total} qəbul edildi', {'taken': inputs.vitamins.count, 'total': inputs.vitamins.total})
            : null,
        done: inputs.vitamins.done,
        action: DayPlanAction.tool,
        toolId: 'vitamin-tracker',
      ),
    if (inputs.waterGoal > 0)
      DayPlanItem(
        id: 'water',
        label: homePlanText('plan_water', 'Su iç'),
        sub: homePlanText('plan_water_sub', '{count}/{goal} stəkan', {'count': inputs.water.clamp(0, inputs.waterGoal), 'goal': inputs.waterGoal}),
        done: inputs.water >= inputs.waterGoal,
        action: DayPlanAction.tool,
        toolId: 'nutrition',
      ),
    if (stage == 'bump' && (inputs.pregnancyWeek ?? 0) >= kPlanKickFromWeek && inputs.kicks.available)
      DayPlanItem(
        id: 'kick',
        label: homePlanText('plan_kicks', 'Təpikləri say'),
        done: inputs.kicks.done,
        action: DayPlanAction.tool,
        toolId: 'kick',
      ),
    if (mommy)
      DayPlanItem(
        id: 'tummy',
        label: homePlanText('plan_tummy', 'Qarın üstə oyun vaxtı'),
        sub: homePlanText('plan_tummy_sub', 'Yalnız körpə oyaq və nəzarət altında olanda'),
        done: inputs.manual.contains('tummy'),
        action: DayPlanAction.manual,
      ),
    DayPlanItem(
      id: 'walk',
      label: mommy ? homePlanText('plan_walk_baby', 'Körpə ilə gəzinti') : homePlanText('plan_walk', 'Gəzinti'),
      sub: mommy ? null : homePlanText('plan_walk_sub', 'Özünüzü yaxşı hiss edirsinizsə'),
      done: inputs.manual.contains('walk'),
      action: DayPlanAction.manual,
    ),
    DayPlanItem(
      id: 'mood',
      label: homePlanText('plan_mood', 'Əhvalını qeyd et'),
      done: inputs.moodLogged,
      action: DayPlanAction.tool,
      toolId: 'mood-diary',
    ),
  ];
}

// ── device-local state (per user, per local day) ──────────────────────────────────────────────────────────────

String _manualKey(String? uid, String day) => bumpChecksKey(uid, 'plan:$day');
String _cheerKey(String? uid, String day) => bumpChecksKey(uid, 'plan-cheer:$day');

/// Manual ticks of [day] (`YYYY-MM-DD`).
Set<String> readPlanManualTicks(LocalStore store, String? uid, String day) => readBumpChecks(store, _manualKey(uid, day));

/// Toggles a manual tick of [day]; earlier days' ticks are dropped.
Set<String> togglePlanManualTick(LocalStore store, String? uid, String day, String id) {
  final next = {...readPlanManualTicks(store, uid, day)};
  if (!next.remove(id)) next.add(id);
  writeBumpChecks(store, _manualKey(uid, day), next, dropPrefix: bumpChecksKey(uid, 'plan:'));
  return next;
}

/// Whether the completion celebration already ran on [day].
bool planCelebrated(LocalStore store, String? uid, String day) => readBumpChecks(store, _cheerKey(uid, day)).isNotEmpty;

/// Remembers that the celebration ran on [day] (once per day).
void markPlanCelebrated(LocalStore store, String? uid, String day) =>
    writeBumpChecks(store, _cheerKey(uid, day), {'shown'}, dropPrefix: bumpChecksKey(uid, 'plan-cheer:'));
