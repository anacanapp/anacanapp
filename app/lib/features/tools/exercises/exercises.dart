// Ported from: src/components/tools/Exercises.tsx
//
// Pregnancy / postpartum exercises (`exercise`): today's stats, the day's tip, Health workouts of the week (shown
// separately from the fixed-value completions), the filtered list and the step-by-step detail with "Done".
// v4 layout: design artboard Masqlar.dc.html.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../state/user_store.dart';
import '../../settings/data/health_service.dart' show healthConnectedProvider, healthWorkoutsQuery;
import '../../settings/ui/settings_ui.dart' show FadeRise;
import '../data/dynamic_config.dart' show exercisesQuery;
import '../health_common/health_ui.dart';
import '../kit/kit.dart';
import '../v4_common/v4_tool.dart';
import 'exercise_logs.dart';

class Exercises extends ConsumerStatefulWidget {
  const Exercises({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  ConsumerState<Exercises> createState() => _ExercisesState();
}

class _ExercisesState extends ConsumerState<Exercises> {
  String? _selectedId;
  int _currentStep = 0;

  (Color, Color) _levelStyle(String level) => switch (level) {
        'easy' => (const V4Auto(0xFFE6F5EA), V4.greenInk),
        'medium' => (const V4Auto(0xFFFFF1DE), const V4Auto(0xFF9A5A00)),
        'hard' => (V4.pinkTint, V4.primaryText),
        _ => (const V4Auto(0xFFF6EFEE), V4.body),
      };

  String _levelLabel(String level) => level == 'easy'
      ? tr('exercises_level_easy', 'Asan')
      : level == 'medium'
          ? tr('exercises_level_medium', 'Orta')
          : tr('exercises_cetin_4bf032', 'Çətin');

  void _close() => setState(() {
        _selectedId = null;
        _currentStep = 0;
      });

  Future<void> _complete(ExerciseItem? e) async {
    if (e != null) await ref.read(exerciseLogsProvider.notifier).addLog(e.id, e.name, e.duration, e.calories);
    if (mounted) _close();
  }

  @override
  Widget build(BuildContext context) {
    final logs = ref.watch(exerciseLogsProvider);
    final exQ = ref.watch(exercisesQuery);
    if (logs.loading || exQ.isLoading) return const ToolLoading();

    final store = ref.watch(userStoreProvider);
    final trimester = store.getPregnancyData()?.trimester ?? 2;
    final isMommy = store.lifeStage == 'mommy';
    final postpartum = isMommy ? store.getPostpartumWeek() : null;
    final postpartumWeek = postpartum?.week ?? 0;
    final exercises = [for (final r in exQ.data ?? const <Map<String, dynamic>>[]) ExerciseItem.fromRow(r)];
    final filtered = filterExercises(exercises, isMommy: isMommy, trimester: trimester, postpartumWeek: postpartumWeek, deliveryType: postpartum?.deliveryType);
    final selected = exercises.where((e) => e.id == _selectedId).firstOrNull;
    final stats = logs.todayStats();
    final streak = exerciseStreak(logs.logs);
    final connected = ref.watch(healthConnectedProvider);
    final workouts = connected ? (ref.watch(healthWorkoutsQuery(7)).data ?? const []) : const [];
    final weekMinutes = (workouts.fold<num>(0, (s, w) => s + w.duration) / 60).round();
    final weekCalories = workouts.fold<num>(0, (s, w) => s + w.calories);

    // Stat tile: `radius 24; padding 14px 12px; gap 6`, tinted, icon 20, value 24px w700, label 12px w600.
    Widget stat(Color bg, Color ink, String icon, String value, String label, int delay) => Expanded(
          child: FadeRise(
            delay: Duration(milliseconds: delay),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                V4Svg(icon, size: 20, color: ink),
                const SizedBox(height: 6),
                Text(value, style: V4.t(24, weight: FontWeight.w700, ls: -0.02, height: 1.2)),
                const SizedBox(height: 6),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(12, weight: FontWeight.w600, color: ink, height: 1.3)),
              ]),
            ),
          ),
        );

    // v4 artboard Masqlar.dc.html.
    return V4ToolPage(children: [
      V4ToolTop(
        onBack: selected != null ? _close : widget.onBack,
        gap: 12,
        eyebrow: isMommy
            ? '${tr('exercises_postpartum_week_prefix', 'Doğuşdan')} $postpartumWeek. ${tr('exercises_postpartum_week_suffix', 'həftə')}'
            : '$trimester${tr('exercises_trimester_ucun_a94dca', '. trimester üçün')}',
        title: selected != null
            ? selected.name
            : isMommy
                ? tr('exercises_postpartum_title', 'Doğuşdan Sonra Məşqlər')
                : tr('exercises_hamile_mesqleri_139b99', 'Hamilə Məşqləri'),
      ),
      V4Gap(
        top: 18,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          stat(V4.blueTint, V4.blueInk, '<path d="M5 12l5 5L20 7"/>', '${stats.completedCount}', tr('exercises_bu_gun_786fd4', 'Bu gün'), 100),
          const SizedBox(width: 10),
          stat(V4.pinkTint, V4.primaryText,
              '<path d="M8.5 14.5A2.5 2.5 0 0 0 11 12c0-1.4-.5-2-1-3-1.1-2.1-.2-4 2-6 .5 2.5 2 4.9 4 6.5 2 1.6 3 3.5 3 5.5a7 7 0 1 1-14 0c0-1.2.4-2.3 1-3.3.4 1.6 1.4 2.8 2.5 2.8z"/>',
              _n(stats.totalCalories), tr('untranslated_kalori_y6oaf2', 'Kalori'), 150),
          const SizedBox(width: 10),
          stat(const V4Auto(0xFFFFF1DE), const V4Auto(0xFF9A5A00),
              '<path d="M6 9H4.5a2.5 2.5 0 0 1 0-5H6M18 9h1.5a2.5 2.5 0 0 0 0-5H18M4 22h16M10 14.7V17c0 .6-.5 1-1 1.2-1.2.5-2 2-2 3.8M14 14.7V17c0 .6.5 1 1 1.2 1.2.5 2 2 2 3.8M18 2H6v7a6 6 0 0 0 12 0z"/>',
              '$streak', tr('exercises_gun_ardicil_42e659', 'Gün ardıcıl'), 200),
        ]),
      ),
      V4Gap(
        top: 14,
        child: KeyedSubtree(
          key: ValueKey(selected == null ? 'list' : 'detail'),
          child: selected == null ? _list(context, filtered, logs, connected, workouts.length, weekMinutes, weekCalories) : _detail(context, selected),
        ),
      ),
      V4Gap(
        child: SafetyStrip(
          signs: isMommy
              ? tr('safety_exercise_signs_postpartum', 'Dayanın, zəng edin: güclü qanaxma, döş ağrısı, təngnəfəslik, baldır ağrısı, başgicəllənmə')
              : tr('safety_exercise_signs', 'Dayanın, zəng edin: qanaxma, su gəlməsi, başgicəllənmə, döş/baldır ağrısı, ağrılı sancılar'),
        ),
      ),
      if (!isMommy)
        V4Gap(
          child: SafetyMore(
            summary: tr('safety_exercise_check_title', 'Əvvəlcə həkimlə danışın, əgər:'),
            text: tr('safety_exercise_check_text', 'plasenta previa, serklaj və ya uşaqlıq boynu çatışmazlığı, qanaxma, vaxtından əvvəl doğuş riski, ağır anemiya, preeklampsiya'),
          ),
        ),
    ]);
  }

  static String _n(num v) => v == v.roundToDouble() ? '${v.toInt()}' : '$v';

  Widget _list(BuildContext context, List<ExerciseItem> filtered, ExerciseLogsState logs, bool connected, int workoutCount, int weekMinutes, num weekCalories) {
    final doneCount = filtered.where((e) => logs.isCompletedToday(e.id)).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Recommendation: `radius 28; linear-gradient(150deg, #FFF, #FFE7E1 60%, #FBC4C9); padding 16; gap 12`.
      FadeRise(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: V4.linear(150, const [V4.surface, V4Auto(0xFFFFE7E1), V4Auto(0xFFFBC4C9)], const [0, 0.6, 1]),
            boxShadow: V4.heroShadow,
          ),
          child: Row(children: [
            const V4IconTile(
              svg: '<path d="M12 2l3.1 6.3 6.9 1-5 4.9 1.2 6.8L12 17.8 5.8 21l1.2-6.8-5-4.9 6.9-1z"/>',
              size: 48,
              radius: 16,
              tint: V4.white,
              ink: V4.primaryText,
              iconSize: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('exercises_gunun_tovsiyesi_f10d9b', 'Günün tövsiyəsi'), style: V4.t(12, weight: FontWeight.w600, color: V4.deep, height: 1.3)),
                const SizedBox(height: 2),
                Text(tr('exercises_20_deq_gezinti_kegel_mesqleri_797636', '20 dəq gəzinti + Kegel məşqləri'), style: V4.t(15, weight: FontWeight.w600, height: 1.3)),
              ]),
            ),
            // `Başla`: `height 44; padding 0 16; radius 22; #D93A40; 14px w600`, opens the plan's walk (or Kegel) exercise.
            if (_planStart(filtered) case final start?) ...[
              const SizedBox(width: 12),
              V4PillButton(
                key: const ValueKey('exercises-plan-start'),
                expand: false,
                label: tr('mentalhealthtracker_basla_4820bc', 'Başla'),
                height: 44,
                fontSize: 14,
                onTap: () => setState(() => _selectedId = start.id),
              ),
            ],
          ]),
        ),
      ),
      if (connected && workoutCount > 0)
        FadeRise(
          delay: const Duration(milliseconds: 50),
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: V4Card(
              color: const V4Auto(0xFFEFE9FD),
              shadow: const [],
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                const V4IconTile(icon: AIcons.heartPulse, size: 48, radius: 16, tint: V4.white, ink: V4.lavInk, iconSize: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('exercises_health_real_activity', 'Bu həftə real fəaliyyətiniz (Health-dən)'), style: V4.t(14, weight: FontWeight.w600, color: V4.lavDeep, height: 1.3)),
                    const SizedBox(height: 2),
                    Text('$workoutCount ${tr('health_workouts_week', 'Məşq (7 gün)').toLowerCase()} · $weekMinutes ${tr('health_min', 'dəq')} · ${_n(weekCalories)} kcal',
                        style: V4.t(12, color: V4.lavInk, height: 1.4)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(tr('exercises_sizin_ucun_mesqler_d614cc', 'Sizin üçün məşqlər'), style: V4.t(19, weight: FontWeight.w600, ls: -0.01, height: 1.3)),
            ),
          ),
          if (filtered.isNotEmpty) Text('$doneCount/${filtered.length} ${trInline('Exercises.tsx', 'tamamlandı')}', style: V4.t(13, color: V4.soft2)),
        ]),
      ),
      const SizedBox(height: 12),
      if (filtered.isEmpty)
        V4Card(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 30),
          child: Column(children: [
            const V4IconTile(icon: AIcons.dumbbell, size: 64, radius: 22, tint: V4.blueTint, ink: V4.blueInk, iconSize: 30),
            const SizedBox(height: 14),
            Text(tr('exercises_mesq_tapilmadi_088b54', 'Məşq tapılmadı'), style: V4.t(15, weight: FontWeight.w600, height: 1.3)),
            const SizedBox(height: 4),
            Text(tr('exercises_admin_panelden_mesq_elave_edin_acce7f', 'Admin paneldən məşq əlavə edin'), textAlign: TextAlign.center, style: V4.t(13, color: V4.soft2)),
          ]),
        )
      else
        vgap(10, [
          for (var i = 0; i < filtered.length; i++)
            FadeRise(delay: Duration(milliseconds: (i * 80).clamp(0, 400)), child: _exerciseCard(context, i, filtered[i], logs.isCompletedToday(filtered[i].id))),
        ]),
    ]);
  }

  /// The exercise the recommendation's `Başla` opens: the walk, else Kegel, else the first of the list.
  static ExerciseItem? _planStart(List<ExerciseItem> list) {
    bool has(ExerciseItem e, List<String> words) => words.any((w) => e.name.toLowerCase().contains(w));
    return list.where((e) => has(e, const ['gəzinti', 'walk', 'yürüyüş'])).firstOrNull ??
        list.where((e) => has(e, const ['kegel'])).firstOrNull ??
        list.firstOrNull;
  }

  /// The artboard's line icon of a known exercise (by name or emoji), null for others (their emoji is shown).
  static String? _iconPath(ExerciseItem e) {
    final n = e.name.toLowerCase();
    bool any(List<String> words) => words.any(n.contains) || words.contains(e.icon.trim());
    if (any(const ['kegel', '🧘'])) return 'M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM12 8a4 4 0 1 1 0 8 4 4 0 0 1 0-8z';
    if (any(const ['gəzinti', 'walk', 'yürüyüş', '🚶', '🚶‍♀️'])) return 'M13 4a1 1 0 1 0 2 0 1 1 0 1 0-2 0M4 17l5-1 2-4 3 3v5M9 9l3-2 3 2 2 3h3';
    if (any(const ['üzgüçülük', 'swim', 'yüzme', '🏊', '🏊‍♀️'])) {
      return 'M2 18c2 0 2-1.5 4-1.5s2 1.5 4 1.5 2-1.5 4-1.5 2 1.5 4 1.5 2-1.5 4-1.5M2 22c2 0 2-1.5 4-1.5s2 1.5 4 1.5 2-1.5 4-1.5 2 1.5 4 1.5 2-1.5 4-1.5M17 7a2 2 0 1 0 0-.01M5 14l5-5 3 2 3-3';
    }
    if (any(const ['nəfəs', 'breath', 'nefes', '🌬️', '🌬', '💨'])) return 'M17.7 7.7a2.5 2.5 0 1 1 1.8 4.3H2M9.6 4.6A2 2 0 1 1 11 8H2M12.6 19.4A2 2 0 1 0 14 16H2';
    if (any(const ['çanaq əyil', 'pelvic', 'pelvik'])) return 'M3 18c3-6 6-9 9-9s6 3 9 9M7 18h10M12 9V5';
    return null;
  }

  /// Icon tile tints of the list, cycled (lavender, mint, sky, pink, amber like the artboard).
  static const List<(Color, Color)> _tints = [
    (V4Auto(0xFFEFE9FD), V4.lavInk),
    (V4Auto(0xFFE6F5EA), V4.greenInk),
    (V4.blueTint, V4.blueInk),
    (V4.pinkTint, V4.primaryText),
    (V4Auto(0xFFFFF1DE), V4Auto(0xFF9A5A00)),
  ];

  Widget _chip(String text, {Color bg = const V4Auto(0xFFF6EFEE), Color fg = V4.body, bool clock = false}) => Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (clock) ...[V4Svg('<path d="M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM12 7v5l3 2"/>', size: 12, color: fg), const SizedBox(width: 4)],
          Text(text, style: V4.t(11, weight: FontWeight.w600, color: fg, height: 1.2)),
        ]),
      );

  Widget _exerciseCard(BuildContext context, int index, ExerciseItem e, bool done) {
    final tint = _tints[index % _tints.length];
    final (lbg, lfg) = _levelStyle(e.level);
    return ATap(
      semanticLabel: e.name,
      onTap: () => setState(() => _selectedId = e.id),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: V4.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: done ? const V4Auto(0xFFBFE3C9) : V4.white, width: 1.5),
          boxShadow: V4.cardShadow,
        ),
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: tint.$1, borderRadius: BorderRadius.circular(18)),
            child: switch (_iconPath(e)) {
              final d? => V4Svg('<path d="$d"/>', size: 24, color: tint.$2),
              null => Text(e.icon, style: const TextStyle(fontSize: 24, height: 1.2)),
            },
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.name, style: V4.t(15, weight: FontWeight.w600, height: 1.26)),
              const SizedBox(height: 5),
              Text(e.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(12, color: V4.soft2, height: 1.26)),
              const SizedBox(height: 5),
              Wrap(spacing: 6, runSpacing: 6, children: [
                _chip('${_n(e.duration)} ${tr('exercises_deq_780a5c', 'dəq')}', clock: true),
                _chip('${_n(e.calories)} kcal'),
                _chip(_levelLabel(e.level), bg: lbg, fg: lfg),
              ]),
            ]),
          ),
          const SizedBox(width: 12),
          Container(
            key: done ? ValueKey('exercise-done-${e.id}') : null,
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: done ? V4.green2 : V4.primary, shape: BoxShape.circle),
            child: done
                ? const V4Svg('<path d="M5 12l5 5L20 7"/>', size: 18, color: V4.onPrimary, strokeWidth: 2.4)
                : const V4Svg('<path d="M7 4.5v15a1 1 0 0 0 1.5.9l12-7.5a1 1 0 0 0 0-1.8l-12-7.5A1 1 0 0 0 7 4.5z"/>',
                    size: 16, color: V4.onPrimary, fill: '#FFFFFF', strokeWidth: 0),
          ),
        ]),
      ),
    );
  }

  Widget _detail(BuildContext context, ExerciseItem e) {
    Widget metric(Color bg, Color ink, AIconData icon, String value, String label) => Column(children: [
          Container(
            width: 40,
            height: 40,
            margin: const EdgeInsets.only(bottom: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
            child: AIcon(icon, size: 20, color: ink),
          ),
          Text(value, style: V4.t(16, weight: FontWeight.w700, height: 1.5)),
          Text(label, style: V4.t(11, color: V4.soft)),
        ]);
    return FadeRise(
      dx: 50,
      dy: 0,
      child: V4Card(
        padding: EdgeInsets.zero,
        clip: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(gradient: V4.linear(150, const [V4.surface, V4.blueTint, V4Auto(0xFFC2E1F7)])),
            child: Column(children: [
              Container(
                width: 80,
                height: 80,
                margin: const EdgeInsets.only(bottom: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(26)),
                child: Text(e.icon, style: const TextStyle(fontSize: 36, height: 1.2)),
              ),
              // `color: '#153e57'` (Exercises.tsx literal)
              Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(e.name, textAlign: TextAlign.center, style: V4.t(20, weight: FontWeight.w700, color: V4.blueInk, height: 1.3))),
              Text(e.description, textAlign: TextAlign.center, style: V4.t(14, color: V4.soft3, height: 1.45)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: V4.line))),
            child: AGridCols(columns: 3, gap: 12, children: [
              metric(V4.blueTint, V4.blueInk, AIcons.clock, _n(e.duration), tr('exercises_deqiqe_94641a', 'dəqiqə')),
              metric(V4.pinkTint, V4.primaryText, AIcons.flame, _n(e.calories), 'kcal'),
              metric(const V4Auto(0xFFEFE9FD), V4.lavInk, AIcons.award, _levelLabel(e.level), tr('exercises_seviyye_f242cf', 'səviyyə')),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  const AIcon(AIcons.play, size: 16, color: V4.primary),
                  const SizedBox(width: 8),
                  Text(tr('exercises_addimlar_7d0a29', 'Addımlar'), style: V4.t(17, weight: FontWeight.w600)),
                ]),
              ),
              vgap(8, [
                for (var i = 0; i < e.steps.length; i++)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: i == _currentStep ? V4.coralTint : const V4Auto(0xFFFBF5F3), borderRadius: BorderRadius.circular(16)),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < _currentStep ? V4.green2 : i == _currentStep ? V4.primary : V4.line2,
                        ),
                        child: Text(i < _currentStep ? '✓' : '${i + 1}',
                            style: V4.t(12, weight: FontWeight.w700, color: i <= _currentStep ? V4.onPrimary : V4.soft, height: 1.3)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(e.steps[i],
                              style: V4.t(14, weight: i == _currentStep ? FontWeight.w600 : FontWeight.w400, color: i == _currentStep ? V4.ink : V4.soft2, height: 1.45)),
                        ),
                      ),
                    ]),
                  ),
              ]),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Expanded(child: V4PillButton(label: tr('common_back', 'Geri'), height: 52, bg: const V4Auto(0xFFFBF5F3), fg: V4.ink, onTap: _close)),
              const SizedBox(width: 10),
              Expanded(
                child: V4PillButton(
                  label: tr('exercises_bitirdim', 'Bitirdim'),
                  leading: const V4Svg('<path d="M5 12l5 5L20 7"/>', size: 16, color: V4.onPrimary, strokeWidth: 2.4),
                  height: 52,
                  bg: V4.green2,
                  onTap: () => _complete(e),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
