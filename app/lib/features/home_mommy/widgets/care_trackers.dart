// Ported from: src/components/Dashboard.tsx (MommyDashboard: ElapsedTime, saveAndStopTimer, toggleSleep, toggleFeeding,
//              addFeeding, addDiaper and the Sleep / Feeding / Diaper / Today's-summary cards inside the
//              "baby_care_tracking" PremiumBlurGate, plus the solid-food-guide entry between them);
//              v4 look: design artboard `Main` ("Bu günü qeyd et" sleep / feeding / diaper tiles)
//
// Timers live in the timer store (per child for twins: `childId` of the selected child, child name only when
// there is more than one child). Stopping a timer saves a baby_logs row through the offline outbox; the timer is
// removed only once the row is saved or safely queued (a second tap while saving is ignored); a queued write shows
// the "saved offline" toast, a rejected one the destructive "not saved" toast and keeps the timer running.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/language_controller.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/offline/outbox_copy.dart';
import '../../../design/design.dart';
import '../../../domain/js_compat.dart';
import '../../../state/timer_store.dart';
import '../../baby/hooks/baby_services.dart';
import '../../baby/hooks/use_baby_insight.dart';
import '../../baby/hooks/use_baby_logs.dart';
import '../../baby/hooks/use_children.dart';
import '../../baby/locale_format.dart';
import '../../baby/models/baby_rules.dart';
import '../../baby/widgets/feeding_history_panel.dart';
import '../../baby/widgets/tracker_ai_insight.dart';
import '../copy/mommy_copy.dart';
import '../mommy_home_slots.dart';
import 'mommy_ui.dart';
import 'mommy_v4.dart';

/// `formatTimerDuration(seconds)` → `m:ss`.
String formatTimerDuration(int seconds) => '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// Live `m:ss` of one running timer; re-renders itself every second (not the whole dashboard).
class ElapsedTime extends ConsumerStatefulWidget {
  const ElapsedTime({super.key, required this.id, this.style});
  final String id;
  final TextStyle? style;
  @override
  ConsumerState<ElapsedTime> createState() => _ElapsedTimeState();
}

class _ElapsedTimeState extends ConsumerState<ElapsedTime> {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(timerStoreProvider);
    return Text(formatTimerDuration(ref.read(timerStoreProvider.notifier).getElapsedSeconds(widget.id)), style: widget.style);
  }
}

/// Inputs from MommyDashboard.
class CareBaby {
  const CareBaby({required this.ageInMonths});
  final int ageInMonths;
}

class MommyCareTrackers extends ConsumerStatefulWidget {
  const MommyCareTrackers({
    super.key,
    required this.baby,
    required this.insight,
    required this.slotArgs,
    this.onNavigate,
    this.onNavigateToTool,
  });

  final CareBaby baby;
  final BabyInsightController insight;
  final MommySlotArgs slotArgs;
  final void Function(String screen)? onNavigate;
  final void Function(String tool)? onNavigateToTool;

  @override
  ConsumerState<MommyCareTrackers> createState() => MommyCareTrackersState();
}

class MommyCareTrackersState extends ConsumerState<MommyCareTrackers> {
  final Set<String> _saving = <String>{};
  bool _showFeedingModal = false;
  bool _showFormula = false;
  bool _showSolid = false;
  bool _showDiaperModal = false;
  final _formulaMl = TextEditingController();
  final _solidName = TextEditingController();

  static const formulaMlPresets = [30, 60, 90, 120, 150, 180];

  @override
  void dispose() {
    _formulaMl.dispose();
    _solidName.dispose();
    super.dispose();
  }

  BabyCareServices get _services => ref.read(babyCareServicesProvider);

  void _toast({String? title, String? description, bool destructive = false}) {
    if (!mounted) return;
    AToastHost.of(context).show(title: title, description: description, destructive: destructive);
  }

  void _queued() => _toast(title: queuedToast().title);
  void _failed() {
    final f = saveFailedToast();
    _toast(title: f.title, description: f.description, destructive: true);
  }

  String? get _childId => ref.read(childrenProvider).selectedChild?.id;
  String? get _timerChildName {
    final v = ref.read(childrenProvider);
    return v.hasMultipleChildren ? v.selectedChild?.name : null;
  }

  ActiveTimer? _timer(String type, [String? feedType]) =>
      ref.read(timerStoreProvider.notifier).getActiveTimer(type, feedType: feedType, childId: _childId);

  /// `saveAndStopTimer(timer, log)` → `(durationSeconds, queued)` or null.
  Future<(int, bool)?> saveAndStopTimer(ActiveTimer timer, {required String logType, String? feedType}) async {
    if (_saving.contains(timer.id)) return null;
    _saving.add(timer.id);
    try {
      final end = DomainClock.nowMs();
      final result = await ref.read(babyLogsActionsProvider).addLog(
            logType: logType,
            feedType: feedType,
            startTime: jsToIsoString(DateTime.fromMillisecondsSinceEpoch(timer.startTime)),
            endTime: jsToIsoString(DateTime.fromMillisecondsSinceEpoch(end)),
            childId: timer.childId ?? _childId,
          );
      if (result.error != null) {
        _failed();
        return null;
      }
      ref.read(timerStoreProvider.notifier).stopTimer(timer.id);
      final duration = ((end - timer.startTime) / 1000).floor();
      if (result.queued) _queued();
      return (duration < 0 ? 0 : duration, result.queued);
    } finally {
      _saving.remove(timer.id);
    }
  }

  Future<void> toggleSleep() async {
    await _services.hapticMedium();
    final sleep = _timer('sleep');
    if (sleep != null) {
      final r = await saveAndStopTimer(sleep, logType: 'sleep');
      if (r != null && !r.$2) {
        _toast(title: tr('dashboard_sleep_ended', 'Yuxu bitdi! ☀️'), description: '${formatTimerDuration(r.$1)} ${tr('dashboard_slept', 'yatdı')}');
      }
    } else {
      ref.read(timerStoreProvider.notifier).startTimer('sleep', childId: _childId, childName: _timerChildName);
      _toast(title: tr('dashboard_yuxu_basladi_b503f7', 'Yuxu başladı! 😴'), description: tr('dashboard_bitirmek_ucun_yeniden_basin_37b592', 'Bitirmək üçün yenidən basın'));
    }
  }

  Future<void> toggleFeeding(String side) async {
    await _services.hapticMedium();
    final active = _timer('feeding', side);
    if (active != null) {
      final r = await saveAndStopTimer(active, logType: 'feeding', feedType: side == 'left' ? 'breast_left' : 'breast_right');
      if (r != null) {
        if (!r.$2) {
          _toast(
            title: side == 'left' ? tr('dashboard_left_breast_done', 'Sol sinə bitti!') : tr('dashboard_right_breast_done', 'Sağ sinə bitti!'),
            description: '${tr('dashboard_duration', 'Müddət:')} ${formatTimerDuration(r.$1)}',
          );
        }
        if (ref.read(babyLogsProvider).todayStats.feedingCount >= 9) unawaited(_services.unlockAchievement('feeding_pro', 'mommy'));
      }
    } else {
      ref.read(timerStoreProvider.notifier).startTimer('feeding', feedType: side, childId: _childId, childName: _timerChildName);
      setState(() => _showFeedingModal = false);
    }
  }

  Future<void> addFeeding(String type, {int? amountMl, String? foodName}) async {
    await _services.hapticMedium();
    String? notes;
    if (type == 'formula' && amountMl != null && amountMl > 0) notes = '$amountMl ml';
    if (type == 'solid' && foodName != null && foodName.isNotEmpty) notes = foodName;
    final result = await ref.read(babyLogsActionsProvider).addLog(logType: 'feeding', feedType: type, notes: notes);
    if (result.error != null) {
      _failed(); // keep the panel and the typed amount / food for a retry
      return;
    }
    if (mounted) {
      setState(() {
        _showFeedingModal = false;
        _showFormula = false;
        _showSolid = false;
      });
    }
    _formulaMl.clear();
    _solidName.clear();
    if (result.queued) return _queued();
    final label = type == 'formula'
        ? (amountMl != null && amountMl > 0
            ? '${tr('dashboard_sud_evezedicisi', 'Süd əvəzedicisi')} $amountMl ml 🍼'
            : tr('dashboard_sud_evezedicisi_057b37', 'Süd əvəzedicisi 🍼'))
        : (foodName != null && foodName.isNotEmpty ? '$foodName 🥣' : tr('dashboard_elave_qida_0e11a2', 'Əlavə qida 🥣'));
    _toast(title: '$label ${tr('dashboard_qeyd_edildi', 'qeyd edildi!')}');
  }

  void submitFormula() {
    final ml = int.tryParse(_formulaMl.text.trim()) ?? 0;
    addFeeding('formula', amountMl: ml > 0 ? ml : null);
  }

  Future<void> addDiaper(String type) async {
    await _services.hapticMedium();
    final result = await ref.read(babyLogsActionsProvider).addLog(logType: 'diaper', diaperType: type == 'both' ? 'mixed' : type);
    if (result.error != null) return _failed();
    if (mounted) setState(() => _showDiaperModal = false);
    if (result.queued) return _queued();
    const emojis = {'wet': '💧', 'dirty': '💩', 'both': '💧💩'};
    _toast(title: '${tr('dashboard_diaper_change', 'Bez dəyişmə:')} ${emojis[type]}');
    if (ref.read(babyLogsProvider).todayStats.diaperCount >= 9) unawaited(_services.unlockAchievement('diaper_hero', 'mommy'));
  }

  static String diaperIcon(String type) => switch (type) {
        'dirty' => '💩',
        'both' || 'mixed' => '💧💩',
        _ => '💧',
      };

  /// Today's sleep label of the sleep card.
  static String sleepToday(int minutes) {
    final h = minutes ~/ 60, rm = minutes % 60;
    if (h == 0 && rm == 0) return tr('dashboard_0_deq_86d70a', '0 dəq');
    if (h == 0) return '$rm ${tr('common_minutes_short', 'dəq')}';
    if (rm == 0) return '$h ${tr('common_hours', 'saat')}';
    return '$h${tr('common_h_short', 's')} $rm${tr('common_m_short', 'd')}';
  }

  /// Total of the summary row.
  static String sleepSummary(int minutes) {
    final h = minutes ~/ 60, m = minutes % 60;
    if (h == 0 && m == 0) return tr('dashboard_0_deq_86d70a', '0 dəq');
    if (h == 0) return '$m ${tr('dashboard_min', 'dəq')}';
    if (m == 0) return '$h ${tr('common_hours', 'saat')}';
    return '$h ${tr('dashboard_hour', 'saat')} $m ${tr('dashboard_min', 'dəq')}';
  }

  /// Opens the diaper picker (the summary's diaper row).
  void openDiaperPicker() => setState(() => _showDiaperModal = true);

  /// Opens the feeding picker.
  void openFeedingPicker() => setState(() => _showFeedingModal = true);

  /// Latest log of [logs] by start time.
  static BabyLog? latest(List<BabyLog> logs) {
    BabyLog? best;
    for (final l in logs) {
      final s = l.start;
      if (s == null) continue;
      if (best == null || s.isAfter(best.start!)) best = l;
    }
    return best;
  }

  /// Azerbaijani ablative suffix of a spoken `HH:MM` ("12:40-dan", "11:05-dən").
  static bool _backVowelTime(DateTime d) {
    bool backOf(int n) {
      final u = n % 10;
      if (u != 0) return u == 6 || u == 9;
      final tens = n % 100;
      if (tens == 0) return true; // sıfır
      return tens == 10 || tens == 30 || tens == 40;
    }

    return d.minute != 0 ? backOf(d.minute) : backOf(d.hour);
  }

  static const _file = 'care_trackers.dart';

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    ref.watch(timerStoreProvider);
    final view = ref.watch(babyLogsProvider);
    final stats = view.todayStats;
    final slots = ref.watch(mommyHomeSlotsProvider);
    final childId = ref.watch(childrenProvider).selectedChild?.id;
    final store = ref.read(timerStoreProvider.notifier);
    final sleepTimer = store.getActiveTimer('sleep', childId: childId);
    final leftTimer = store.getActiveTimer('feeding', feedType: 'left', childId: childId);
    final rightTimer = store.getActiveTimer('feeding', feedType: 'right', childId: childId);
    final t = context.a;
    final x = context.aText;
    final months = widget.baby.ageInMonths;
    final sleepMinutes = stats.sleepMinutes != 0 ? stats.sleepMinutes : jsRoundInt(stats.sleepHours * 60);
    final timesUnit = tr('dashboard_times_unit', 'dəfə');
    final last = trInline(_file, 'son');

    String sub(String label, BabyLog? log, {bool end = false}) {
      final at = log == null ? null : (end ? (log.end ?? log.start) : log.start);
      return at == null ? label : '$label · $last ${localeTimeHm(at)}';
    }

    Widget tile({
      required Key key,
      required String icon,
      required Color iconBg,
      required Color iconFg,
      required String value,
      required String label,
      required String button,
      required Key buttonKey,
      required Color buttonBg,
      required Color buttonFg,
      required VoidCallback onTap,
      Color bg = V4.white,
      Color valueColor = V4.ink,
      Color labelColor = V4.soft,
      Border? border,
      bool shadow = true,
    }) =>
        Expanded(
          child: Container(
            key: key,
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(24),
              border: border,
              boxShadow: shadow ? V4.cardShadow : null,
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
                child: V4Svg(icon, size: 19, color: iconFg, strokeWidth: 1.8),
              ),
              const SizedBox(height: 10),
              Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(15, weight: FontWeight.w600, color: valueColor)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(label, maxLines: 1, style: V4.t(11, color: labelColor)),
              ),
              const Spacer(),
              const SizedBox(height: 10),
              Semantics(
                button: true,
                child: PressScale(
                  key: buttonKey,
                  scale: 0.96,
                  onTap: onTap,
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: buttonBg, borderRadius: BorderRadius.circular(22)),
                    child: Text(button, maxLines: 1, style: V4.t(13, weight: FontWeight.w600, color: buttonFg, height: 1)),
                  ),
                ),
              ),
            ]),
          ),
        );

    // ── Sleep tile (awake: today's total; sleeping: lavender "Yatıb" with the start time) ──
    final Widget sleepTile;
    if (sleepTimer != null) {
      final since = DateTime.fromMillisecondsSinceEpoch(sleepTimer.startTime);
      final sinceText = (_backVowelTime(since) ? trInline(_file, '{time}-dan bəri') : trInline(_file, '{time}-dən bəri'))
          .replaceFirst('{time}', localeTimeHm(since));
      sleepTile = tile(
        key: const ValueKey('care-sleep'),
        icon: MommyIcons.moon,
        bg: V4.lavTint,
        border: Border.all(color: const V4Auto(0xFFB9A6F2), width: 1.5),
        shadow: false,
        iconBg: V4.white,
        iconFg: V4.lavInk,
        value: trInline(_file, 'Yatıb'),
        valueColor: const V4Auto(0xFF3D2780),
        label: sinceText,
        labelColor: V4.lavDeep,
        button: trInline(_file, 'Oyandı'),
        buttonKey: const ValueKey('sleep-toggle'),
        buttonBg: V4.lavInk,
        buttonFg: V4.white,
        onTap: toggleSleep,
      );
    } else {
      sleepTile = tile(
        key: const ValueKey('care-sleep'),
        icon: MommyIcons.moon,
        iconBg: V4.lavTint,
        iconFg: V4.lavInk,
        value: sleepToday(sleepMinutes),
        label: sub(trInline(_file, 'Yuxu'), latest(stats.sleepLogs), end: true),
        button: trInline(_file, '+ Yatdı'),
        buttonKey: const ValueKey('sleep-toggle'),
        buttonBg: V4.lavTint,
        buttonFg: V4.lavDeep,
        onTap: toggleSleep,
      );
    }

    final feedTile = tile(
      key: const ValueKey('care-feeding'),
      icon: MommyIcons.bottle,
      iconBg: V4.coralTint,
      iconFg: V4.primaryText,
      value: '${stats.feedingCount} $timesUnit',
      label: sub(trInline(_file, 'Qida'), latest(stats.feedingLogs)),
      button: trInline(_file, '+ Qeyd'),
      buttonKey: const ValueKey('feeding-add'),
      buttonBg: V4.coralTint,
      buttonFg: V4.deep,
      onTap: () => setState(() => _showFeedingModal = !_showFeedingModal),
    );

    final diaperTile = tile(
      key: const ValueKey('care-diaper'),
      icon: MommyIcons.diaper,
      iconBg: V4.amberTint,
      iconFg: V4.amberInk,
      value: '${stats.diaperCount} $timesUnit',
      label: sub(trInline(_file, 'Bez'), latest(stats.diaperLogs)),
      button: trInline(_file, '+ Qeyd'),
      buttonKey: const ValueKey('diaper-add'),
      buttonBg: V4.amberTint,
      buttonFg: V4.amberDeep,
      onTap: () => setState(() => _showDiaperModal = !_showDiaperModal),
    );

    Widget panel(Widget child) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: V4Card(padding: const EdgeInsets.all(14), radius: 24, child: child),
        );

    // ── Feeding picker ──
    final breast = offersBreastfeeding(months);
    final feedingPicker = FramerExpand(
      open: _showFeedingModal || _showFormula || _showSolid,
      child: panel(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_showFeedingModal)
          AGrid(columns: 2, marginTop: 0, children: [
            if (breast) ...[
              AChoice(
                key: const ValueKey('feed-left'),
                tint: (t) => t.pink1,
                running: leftTimer != null,
                onTap: () => toggleFeeding('left'),
                children: [
                  const Text('🤱', style: TextStyle(fontSize: 24, height: 1.33)),
                  leftTimer != null ? ElapsedTime(id: leftTimer.id) : Text(tr('dashboard_sol_sine_92503e', 'Sol Sinə')),
                ],
              ),
              AChoice(
                key: const ValueKey('feed-right'),
                tint: (t) => t.pink1,
                running: rightTimer != null,
                onTap: () => toggleFeeding('right'),
                children: [
                  const Text('🤱', style: TextStyle(fontSize: 24, height: 1.33)),
                  rightTimer != null ? ElapsedTime(id: rightTimer.id) : Text(tr('dashboard_sag_sine_590332', 'Sağ Sinə')),
                ],
              ),
            ],
            AChoice(
              key: const ValueKey('feed-formula'),
              tint: (t) => t.blue1,
              onTap: () => setState(() => _showFormula = true),
              children: [const Text('🍼', style: TextStyle(fontSize: 20, height: 1.4)), Text(tr('dashboard_sud_evezedicisi_4ba2dd', 'Süd Əvəzedicisi'))],
            ),
            AChoice(
              key: const ValueKey('feed-solid'),
              tint: (t) => t.peach1,
              onTap: () => setState(() => _showSolid = true),
              children: [const Text('🥣', style: TextStyle(fontSize: 20, height: 1.4)), Text(tr('dashboard_elave_qida_676032', 'Əlavə Qida'))],
            ),
          ]),
        if (_showFeedingModal && breast) slots.slot(context, MommySlot.weaningFeedingLink, widget.slotArgs),
        FramerExpand(
          open: _showFormula,
          child: Padding(
            padding: EdgeInsets.only(top: _showFeedingModal ? 10 : 0),
            child: AInsetPanel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    const Text('🍼', style: TextStyle(fontSize: 18, height: 1.55)),
                    const SizedBox(width: 8),
                    Text(tr('dashboard_nece_ml_c9f7a6', 'Neçə ml?'), style: x.aListTitle),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final ml in formulaMlPresets)
                      ATag(key: ValueKey('formula-$ml'), on: true, onTap: () => addFeeding('formula', amountMl: ml), child: Text('$ml ml')),
                  ]),
                ),
                Row(children: [
                  Expanded(child: AInput(controller: _formulaMl, number: true, placeholder: tr('dashboard_diger_ml_ph', 'Digər (ml)'))),
                  const SizedBox(width: 8),
                  APillButton(solid: true, onPressed: submitFormula, child: Text(tr('dashboard_qeyd_et_f12345', 'Qeyd et'))),
                  const SizedBox(width: 8),
                  ATag(
                    onTap: () {
                      setState(() => _showFormula = false);
                      _formulaMl.clear();
                    },
                    child: Text(tr('dashboard_legv_f7100a', 'Ləğv')),
                  ),
                ]),
              ]),
            ),
          ),
        ),
        FramerExpand(
          open: _showSolid,
          child: Padding(
            padding: EdgeInsets.only(top: _showFeedingModal || _showFormula ? 10 : 0),
            child: AInsetPanel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    const Text('🥣', style: TextStyle(fontSize: 18, height: 1.55)),
                    const SizedBox(width: 8),
                    Text(tr('dashboard_elave_qida_676032', 'Əlavə Qida'), style: x.aListTitle),
                  ]),
                ),
                Row(children: [
                  Expanded(child: AInput(controller: _solidName, placeholder: tr('dashboard_qida_ph', 'Məs: balkabaqlı püre'))),
                  const SizedBox(width: 8),
                  APillButton(
                    solid: true,
                    onPressed: () {
                      final name = _solidName.text.trim();
                      if (name.isNotEmpty) addFeeding('solid', foodName: name);
                    },
                    child: Text(tr('dashboard_qeyd_et_f12345', 'Qeyd et')),
                  ),
                  const SizedBox(width: 8),
                  ATag(
                    onTap: () {
                      setState(() => _showSolid = false);
                      _solidName.clear();
                    },
                    child: Text(tr('dashboard_legv_f7100a', 'Ləğv')),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      ])),
    );

    // ── Running breast timer ──
    final runningFeed = (leftTimer != null || rightTimer != null) && !_showFeedingModal
        ? panel(Row(children: [
            APulseDot(color: t.pink2),
            const SizedBox(width: 12),
            Expanded(
              child: DefaultTextStyle.merge(
                style: V4.t(14, weight: FontWeight.w600),
                child: Row(children: [
                  Flexible(child: Text('${leftTimer != null ? tr('dashboard_left_breast', 'Sol sinə') : tr('dashboard_right_breast', 'Sağ sinə')}: ')),
                  ElapsedTime(id: (leftTimer ?? rightTimer)!.id),
                ]),
              ),
            ),
            APillButton(
              key: const ValueKey('feeding-finish'),
              solid: true,
              onPressed: () => toggleFeeding(leftTimer != null ? 'left' : 'right'),
              child: Text(tr('dashboard_bitir_btn', 'Bitir')),
            ),
          ]))
        : null;

    // ── Diaper picker + today's diapers ──
    final recentDiapers = stats.diaperLogs.length > 5 ? stats.diaperLogs.sublist(stats.diaperLogs.length - 5) : stats.diaperLogs;
    final diaperPicker = FramerExpand(
      open: _showDiaperModal,
      child: panel(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AGrid(columns: 3, marginTop: 0, children: [
          AChoice(key: const ValueKey('diaper-wet'), tint: (t) => t.blue1, onTap: () => addDiaper('wet'), children: const [
            Text('💧', style: TextStyle(fontSize: 24, height: 1.33)),
          ]),
          AChoice(key: const ValueKey('diaper-dirty'), tint: (t) => t.yellow1, onTap: () => addDiaper('dirty'), children: const [
            Text('💩', style: TextStyle(fontSize: 24, height: 1.33)),
          ]),
          AChoice(key: const ValueKey('diaper-both'), tint: (t) => t.lav1, onTap: () => addDiaper('both'), children: const [
            Text('💧💩', style: TextStyle(fontSize: 20, height: 1.4)),
          ]),
        ]),
        if (recentDiapers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final (i, log) in recentDiapers.reversed.indexed) ...[
                  if (i > 0) const SizedBox(width: 6),
                  ATag(
                    key: ValueKey('diaper-log-${log.id}'),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(diaperIcon(log.diaperType ?? 'wet'), style: const TextStyle(fontSize: 16, height: 1.5)),
                      const SizedBox(width: 6),
                      Text(log.start == null ? '' : localeTimeHm(log.start!)),
                    ]),
                  ),
                ],
              ]),
            ),
          ),
      ])),
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // min-height 146, equal heights, the button pinned to the bottom (`margin-top: auto`).
      IntrinsicHeight(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 146),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        sleepTile,
        const SizedBox(width: 10),
        feedTile,
        const SizedBox(width: 10),
        diaperTile,
          ]),
        ),
      ),
      feedingPicker,
      ?runningFeed,
      diaperPicker,
    ]);
  }
}

/// Solid food guide entry (6+ months; was between the feeding and diaper cards).
class SolidFoodGuideEntry extends ConsumerWidget {
  const SolidFoodGuideEntry({super.key, required this.months, required this.onOpen});
  final int months;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(appLanguageProvider);
    if (!solidFoodGuideRelevant(months)) return const SizedBox.shrink();
    return V4Card(
      key: const ValueKey('sfg-entry'),
      onTap: onOpen,
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        const V4IconTile(size: 44, radius: 14, tint: V4.greenTint, ink: V4.greenInk, child: Text('🥣', style: TextStyle(fontSize: 20))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(feature37Text('sfg_home_title', language), style: V4.t(15, weight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(feature37Text(months < 6 ? 'sfg_home_sub_before' : 'sfg_home_sub_after', language), style: V4.t(12, color: V4.soft)),
          ]),
        ),
        const SizedBox(width: 12),
        const V4Svg(MommyIcons.chevronRight, size: 18, color: V4.faint, strokeWidth: 1.8),
      ]),
    );
  }
}

/// "Bugünkü xülasə": sleep list, feeding history, diaper counts and the three AI insights (v4 white card).
class MommyCareSummary extends ConsumerStatefulWidget {
  const MommyCareSummary({super.key, required this.insight, this.onNavigate, this.onOpenDiaper});
  final BabyInsightController insight;
  final void Function(String screen)? onNavigate;
  final VoidCallback? onOpenDiaper;

  @override
  ConsumerState<MommyCareSummary> createState() => _MommyCareSummaryState();
}

class _MommyCareSummaryState extends ConsumerState<MommyCareSummary> {
  bool _sleepExpanded = false;

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    final stats = ref.watch(babyLogsProvider).todayStats;
    final sleepMinutes = stats.sleepMinutes != 0 ? stats.sleepMinutes : jsRoundInt(stats.sleepHours * 60);
    final sleepRows = stats.sleepLogs.reversed.toList();

    Widget icon(String svg, Color tint, Color ink) => Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
          child: V4Svg(svg, size: 18, color: ink, strokeWidth: 1.8),
        );
    Widget titleSub(String title, String sub) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: V4.t(14, weight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(sub, style: V4.t(12, color: V4.soft)),
        ]);
    Widget value(String v, {Color color = V4.ink}) => Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(v, style: V4.t(14, weight: FontWeight.w600, color: color)),
          const SizedBox(height: 1),
          Text(tr('dashboard_bu_gun_7d7f30', 'bu gün'), style: V4.t(11, color: V4.soft)),
        ]);
    Widget round(String svg, VoidCallback onTap, {String? label}) => V4RoundButton(
          size: 36,
          color: V4.coralTint,
          onTap: onTap,
          semanticLabel: label,
          child: V4Svg(svg, size: 16, color: V4.primaryText, strokeWidth: 1.8),
        );

    return V4Card(
      key: const ValueKey('care-summary'),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(tr('dashboard_bugunku_xulase_e1e1b3', 'Bugünkü xülasə'), style: V4.t(17, weight: FontWeight.w600, height: 1.3))),
          if (widget.onNavigate != null) ...[
            round('<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><path d="M14 2v6h6M16 13H8M16 17H8M10 9H8"/>',
                () => widget.onNavigate!('doctor-report'),
                label: tr('dash_pdf_report', 'Həkim hesabatı (PDF)')),
            const SizedBox(width: 8),
          ],
          round('<path d="M21 12a9 9 0 1 1-9-9c2.52 0 4.93 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/>',
              () => ref.read(babyLogsActionsProvider).refetch()),
        ]),
        const SizedBox(height: 8),
        GestureDetector(
          key: const ValueKey('sleep-summary-toggle'),
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _sleepExpanded = !_sleepExpanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              icon(MommyIcons.moon, V4.lavTint, V4.lavInk),
              const SizedBox(width: 12),
              Expanded(
                child: titleSub(tr('dashboard_yuxu_xulasesi_b2dc87', 'Yuxu xülasəsi'),
                    '${stats.sleepLogs.length} ${tr('dashboard_sleep_recorded', 'yuxu qeydə alınıb')}'),
              ),
              const SizedBox(width: 12),
              value(MommyCareTrackersState.sleepSummary(sleepMinutes)),
              const SizedBox(width: 8),
              V4Svg(_sleepExpanded ? '<path d="M18 15l-6-6-6 6"/>' : MommyIcons.chevronDown, size: 16, color: V4.faint, strokeWidth: 1.8),
            ]),
          ),
        ),
        FramerExpand(
          open: _sleepExpanded,
          duration: const Duration(milliseconds: 200),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: sleepRows.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(tr('dashboard_bu_gun_yuxu_qeyde_alinmayib_8a3535', 'Bu gün yuxu qeydə alınmayıb'),
                        textAlign: TextAlign.center, style: V4.t(12, color: V4.soft)),
                  )
                : Column(children: [
                    for (final (i, log) in sleepRows.indexed) ...[if (i > 0) const SizedBox(height: 6), _sleepRow(log)],
                  ]),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: V4.line))),
          child: const FeedingHistoryPanel(),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onOpenDiaper,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: V4.line))),
            child: Row(children: [
              icon(MommyIcons.diaper, V4.amberTint, V4.amberInk),
              const SizedBox(width: 12),
              Expanded(
                child: titleSub(tr('dashboard_bez_deyisme_647cbc', 'Bez dəyişmə'),
                    '💧${stats.wetCount} 💩${stats.dirtyCount} 💧💩${stats.bothCount}'),
              ),
              const SizedBox(width: 12),
              value('${stats.diaperCount} ${tr('dashboard_defe_420246', 'dəfə')}', color: V4.primaryText),
            ]),
          ),
        ),
        TrackerAIInsight(section: 'sleep', controller: widget.insight),
        TrackerAIInsight(section: 'feeding', controller: widget.insight),
        TrackerAIInsight(section: 'diaper', controller: widget.insight),
      ]),
    );
  }

  Widget _sleepRow(BabyLog log) {
    final start = log.start;
    final end = log.end;
    final durationSec = start != null && end != null ? jsRoundInt((end.millisecondsSinceEpoch - start.millisecondsSinceEpoch) / 1000) : 0;
    final dH = durationSec ~/ 3600, dM = (durationSec % 3600) ~/ 60, dS = durationSec % 60;
    final dur = dH > 0
        ? '$dH${tr('dashboard_h', 's')} $dM${tr('dashboard_m', 'd')}'
        : dM > 0
            ? '$dM ${tr('dashboard_min', 'dəq')} $dS ${tr('dashboard_sec', 'san')}'
            : '$dS ${tr('dashboard_sec', 'san')}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: V4.lavTint.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        const V4Svg(MommyIcons.moon, size: 14, color: V4.lavInk, strokeWidth: 1.8),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${start == null ? '' : localeTimeHm(start)}${end != null ? ' – ${localeTimeHm(end)}' : ''}',
            style: V4.t(12, color: V4.ink),
          ),
        ),
        Text(end != null ? dur : tr('dashboard_davam_edir_88d3a2', 'Davam edir...'), style: V4.t(12, weight: FontWeight.w600, color: V4.primaryText)),
      ]),
    );
  }
}
