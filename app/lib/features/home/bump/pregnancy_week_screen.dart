// v4 HamileHefte artboard: the pregnancy week guide opened from the bump home ("Həftənin bələdçisi", "Davamını oxu",
// "Hamısı"). Week selector, hero (fruit size, pregnancy day, length, weight, progress), content tabs from the
// day's `pregnancy_daily_content` row, the week's tests checklist (device-local ticks per week, "x/N") and the
// compact medical disclaimer footnote.
//
// A week other than the current one shows the content of its first day (the current week shows today).
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../domain/js_compat.dart' show jsNumberToString;
import '../../../domain/pregnancy/fetal_size.dart';
import '../../../domain/pregnancy/pregnancy_utils.dart' show getTrimester;
import '../../../state/persisted_store.dart' show localStoreProvider;
import '../../../state/user_store.dart';
import '../data/pregnancy_content.dart';
import '../home_inputs.dart';
import '../widgets/home_widgets.dart' show cssUppercase;
import 'bump_v4.dart';

const String _file = 'pregnancy_week_screen.dart';

/// Tabs of the week page (and of the home's "Bu həftə" card).
enum PregnancyWeekTab { baby, body, tip, symptoms, multiples }

/// Opens the week page over the app (back pops it).
Future<void> openPregnancyWeek(BuildContext context, {PregnancyWeekTab tab = PregnancyWeekTab.baby}) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      settings: const RouteSettings(name: 'pregnancy-week'),
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (context, _, _) => PregnancyWeekScreen(initialTab: tab),
      transitionsBuilder: (context, a, _, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  );
}

String? _str(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

List<String> _list(Object? v) {
  if (v is List) return [for (final e in v) if (e is String && e.trim().isNotEmpty) e.trim()];
  if (v is String && v.trim().isNotEmpty) return [v.trim()];
  return const [];
}

class _Block {
  const _Block(this.text, [this.heading]);

  /// The first sentence as the coloured heading when the text has more than one sentence (artboard blocks).
  factory _Block.lead(String text) {
    final m = RegExp(r'^(.{12,90}?[.!?])\s+(\S.*)$', dotAll: true).firstMatch(text);
    if (m == null) return _Block(text);
    final h = m[1]!.endsWith('.') ? m[1]!.substring(0, m[1]!.length - 1) : m[1]!;
    return _Block(m[2]!, h);
  }

  final String? heading;
  final String text;
}

class _Panel {
  const _Panel(this.tab, this.label, this.title, this.tint, this.fg, this.icon, this.blocks, this.chips);
  final PregnancyWeekTab tab;
  final String label, title;
  final Color tint, fg;
  final String icon;
  final List<_Block> blocks;
  final List<String> chips;
}

List<_Panel> _panels(Map<String, dynamic>? c, {required bool isMultiple}) {
  if (c == null) return const [];
  final out = <_Panel>[];
  void add(_Panel p) {
    if (p.blocks.isNotEmpty || p.chips.isNotEmpty) out.add(p);
  }

  add(_Panel(
    PregnancyWeekTab.baby,
    tr('dashboard_korpenin_inkisafi_269d83', 'Körpənin inkişafı'),
    tr('dashboard_korpenin_inkisafi_269d83', 'Körpənin inkişafı'),
    V4.greenTint,
    V4.greenInk,
    '<path d="M7 20h10M10 20c5.5-2.5.8-6.4 3-10M9.5 9.4c1.1.8 1.8 2.2 2.3 3.7-2 .4-3.5.4-4.8-.3-1.2-.6-2.3-1.9-3-4.2 2.8-.5 4.4 0 5.5.8zM14.1 6a7 7 0 0 0-1.1 4c1.9-.1 3.3-.6 4.3-1.4 1-1 1.6-2.3 1.7-4.6-2.7.1-4 1-4.9 2z"/>',
    [
      if (_str(c['baby_development']) case final t?) _Block.lead(t),
      if (_str(c['baby_message']) case final t?) _Block(t, trInline(_file, 'Körpədən mesaj')),
    ],
    const [],
  ));
  add(_Panel(
    PregnancyWeekTab.body,
    trInline(_file, 'Bədəndəki dəyişikliklər'),
    trInline(_file, 'Bədəndəki dəyişikliklər'),
    V4.lavTint,
    V4.lavInk,
    '<path d="M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM12 8v4l3 2"/>',
    [
      if (_str(c['body_changes']) case final t?) _Block.lead(t),
      if (_str(c['mother_tips']) case final t?) _Block(t, trInline(_file, 'Ana üçün məsləhət')),
    ],
    const [],
  ));
  add(_Panel(
    PregnancyWeekTab.tip,
    trInline(_file, 'Günün tövsiyəsi'),
    trInline(_file, 'Günün tövsiyəsi'),
    V4.amberTint,
    V4.amberInk,
    '<path d="M9 18h6M10 22h4M12 2a7 7 0 0 0-4 12.7V16h8v-1.3A7 7 0 0 0 12 2z"/>',
    [
      if (_str(c['daily_tip']) case final t?) _Block(t),
      if (_str(c['nutrition_tip']) case final t?) _Block(t, trInline(_file, 'Qidalanma')),
      if (_str(c['exercise_tip']) case final t?) _Block(t, trInline(_file, 'Məşq')),
      if (_str(c['emotional_tip']) case final t?) _Block(t, trInline(_file, 'Emosional sağlamlıq')),
    ],
    _list(c['recommended_foods']),
  ));
  add(_Panel(
    PregnancyWeekTab.symptoms,
    trInline(_file, 'Simptomlar'),
    trInline(_file, 'Mümkün simptomlar'),
    V4.pinkTint,
    V4.primaryText,
    '<path d="M22 12h-4l-3 9L9 3l-3 9H2"/>',
    [if (_str(c['mother_warnings']) case final t?) _Block(t, trInline(_file, 'Diqqət'))],
    _list(c['mother_symptoms']),
  ));
  if (isMultiple) {
    add(_Panel(
      PregnancyWeekTab.multiples,
      tr('dashboard_ekiz_hameleliyiniz_ucun', 'Əkiz Hamiləliyiniz üçün'),
      tr('dashboard_ekiz_hameleliyiniz_ucun', 'Əkiz Hamiləliyiniz üçün'),
      V4.blueTint,
      V4.blueInk,
      '<circle cx="9" cy="8" r="4"/><path d="M2 21a7 7 0 0 1 14 0"/><path d="M16 3.5a4 4 0 0 1 0 7.5M22 21a7 7 0 0 0-4-6.3"/>',
      [if (_str(c['multiples_tip']) case final t?) _Block(t)],
      const [],
    ));
  }
  return out;
}

class PregnancyWeekScreen extends ConsumerStatefulWidget {
  const PregnancyWeekScreen({super.key, this.initialTab = PregnancyWeekTab.baby, this.onBack});
  final PregnancyWeekTab initialTab;
  final VoidCallback? onBack;

  @override
  ConsumerState<PregnancyWeekScreen> createState() => _PregnancyWeekScreenState();
}

class _PregnancyWeekScreenState extends ConsumerState<PregnancyWeekScreen> {
  int? _week;
  late PregnancyWeekTab _tab = widget.initialTab;
  ScrollController? _weeks;

  @override
  void dispose() {
    _weeks?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userStoreProvider);
    final language = user.language;
    final nav = PregnancyDayNavigation.of(user.getPregnancyData()?.lastPeriodDate);
    final currentWeek = nav.selectedWeek;
    final week = _week ?? currentWeek;
    final day = week == currentWeek ? nav.selectedDay : math.max(1, week * 7 + 1);
    final firstWeek = math.min(1, math.max(0, currentWeek));
    final lastWeek = math.max(40, currentWeek);
    _weeks ??= ScrollController(initialScrollOffset: math.max(0, (currentWeek - firstWeek) * 56.0 - 140));

    final profile = ref.watch(homeProfileRowProvider);
    final multiples = profile?['multiples_type'];
    final isMultiple = multiples is String && multiples.isNotEmpty && multiples != 'single';
    final content = ref.watch(pregnancyContentByDayQuery(day)).data;
    final fruitImages = ref.watch(fruitImagesQuery).data ?? const [];
    final illustrations = ref.watch(fetusIllustrationsQuery).data ?? const [];
    final fruit = getDynamicFruitData(fruitImages, day, week, content);
    final month = math.min((week / 4.4).ceil(), 9);
    final fetus = BumpFetus(
      remote: fetusIllustrationForMonth(illustrations, month < 1 ? 1 : month),
      month: month,
      week: week,
      preload: const [],
      alt: '$week ${tr('dashboard_week_baby', 'həftəlik körpə')}',
    );
    final left = math.max(280 - day, 0);
    final pct = (day / 280 * 100).round().clamp(0, 100);
    final panels = _panels(content, isMultiple: isMultiple);
    final panel = panels.where((p) => p.tab == _tab).firstOrNull ?? panels.firstOrNull;
    final tests = _list(content?['tests_to_do']);
    final doctorTip = _str(content?['doctor_visit_tip']);
    final store = ref.watch(localStoreProvider);
    final checksKey = bumpChecksKey(ref.watch(homeUserIdProvider), 'week:$week');
    final checked = readBumpChecks(store, checksKey);
    final checks = [
      if (doctorTip != null) (id: 'doctor', label: trInline(_file, 'Həkim görüşü'), note: doctorTip),
      for (final t in tests) (id: 'test:$t', label: t, note: null as String?),
    ];
    final doneCount = checks.where((c) => checked.contains(c.id)).length;
    void toggle(String id) {
      final next = {...checked};
      if (!next.remove(id)) next.add(id);
      writeBumpChecks(store, checksKey, next);
      setState(() {});
    }

    final top = MediaQuery.paddingOf(context).top;

    return V4Screen(
      key: const ValueKey('pregnancy-week-screen'),
      mid: 280,
      end: 640,
      children: [
        // Header (design padding-top 58 = status bar + 11).
        Padding(
          padding: EdgeInsets.fromLTRB(20, top + 11, 20, 0),
          child: Row(children: [
            V4RoundButton(
              key: const ValueKey('pregnancy-week-back'),
              semanticLabel: tr('common_back', 'Geri'),
              onTap: widget.onBack ?? () => Navigator.of(context).maybePop(),
              child: const V4Svg('<path d="M19 12H5M12 19l-7-7 7-7"/>', size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(
                  cssUppercase(bumpTrimester(getTrimester(week)), language),
                  style: V4.t(11, weight: FontWeight.w600, color: V4.soft, ls: 0.06, height: 1.3),
                ),
                const SizedBox(height: 2),
                Semantics(
                  header: true,
                  child: Text(trInline(_file, 'Hamiləlik həftəsi'), style: V4.t(22, weight: FontWeight.w600, ls: -0.01, height: 1.25)),
                ),
              ]),
            ),
          ]),
        ),
        // Week selector.
        Padding(
          padding: const EdgeInsets.only(top: 18),
          child: SizedBox(
            height: 60,
            child: ListView.separated(
              key: const ValueKey('pregnancy-week-selector'),
              controller: _weeks,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: lastWeek - firstWeek + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final n = firstWeek + i;
                final sel = n == week;
                final fg = sel ? V4.onPrimary : V4.ink;
                return Semantics(
                  button: true,
                  selected: sel,
                  label: '$n${tr('dashboard_hefte_5af01f', '. həftə,')}',
                  excludeSemantics: true,
                  child: GestureDetector(
                    key: ValueKey('week-$n'),
                    onTap: () => setState(() => _week = n),
                    child: Container(
                      width: 48,
                      height: 60,
                      decoration: BoxDecoration(color: sel ? V4.primary : V4.white, borderRadius: BorderRadius.circular(18)),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Opacity(opacity: 0.85, child: Text(trInline(_file, 'həftə'), style: V4.t(10, weight: FontWeight.w500, color: fg, height: 1.25))),
                        const SizedBox(height: 2),
                        Text('$n', style: V4.t(17, weight: FontWeight.w700, color: fg, height: 1.25)),
                        const SizedBox(height: 2),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: n == currentWeek ? (sel ? V4.white : V4.primary) : const Color(0x00000000),
                          ),
                        ),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        // Hero.
        Container(
          key: const ValueKey('pregnancy-week-hero'),
          margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          padding: const EdgeInsets.all(18),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            gradient: V4.linear(155, const [V4.surface, V4Auto(0xFFFFE6E6), V4Auto(0xFFF9C4C7)], const [0, 0.5, 1]),
            boxShadow: V4.heroShadow,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              // svg 132×132 with margin -6 0 -6 -6.
              SizedBox(
                width: 126,
                height: 120,
                child: Stack(clipBehavior: Clip.none, children: [Positioned(left: -6, top: -6, child: BumpWeekArt(fetus: fetus))]),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  BumpBadge(formatTrInline(_file, 'Həftə {inline_0}', [week]), weight: FontWeight.w700),
                  const SizedBox(height: 6),
                  Text(trInline(_file, 'Körpəniz indi'), style: V4.t(13, color: V4.soft2, height: 1.3)),
                  const SizedBox(height: 6),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: capitalizeFirst(fruit.fruit, language)),
                      TextSpan(
                        text: ' ${trInline(_file, 'boyda')}',
                        style: const TextStyle(fontWeight: FontWeight.w500, color: V4.soft2),
                      ),
                    ]),
                    key: const ValueKey('pregnancy-week-size'),
                    style: V4.t(22, weight: FontWeight.w700, ls: -0.01, height: 1.2),
                  ),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _Stat(label: trInline(_file, 'Gün'), value: '$day.')),
              const SizedBox(width: 8),
              Expanded(
                child: Tooltip(
                  message: fetalLengthNote(language),
                  child: _Stat(
                    label: trInline(_file, 'Boy'),
                    value: fruit.lengthCm > 0 ? '${jsNumberToString(fruit.lengthCm)} ${tr('dashboard_sm', 'sm')}' : '—',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Stat(
                  label: trInline(_file, 'Çəki'),
                  value: fruit.weightG > 0 ? '${formatFetalWeight(fruit.weightG)} ${tr('dashboard_qr', 'qr')}' : '—',
                ),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Text('$pct%', style: V4.t(12, weight: FontWeight.w700, color: V4.primaryText, height: 1.3)),
              const Spacer(),
              Text('$left ${tr('dashboard_gun_qaldi_993281', 'gün qaldı')}', style: V4.t(12, color: V4.soft2, height: 1.3)),
            ]),
            const SizedBox(height: 6),
            Semantics(
              label: trInline(_file, 'Hamiləlik irəliləyişi'),
              value: '$pct%',
              child: BumpProgress(value: pct / 100, height: 8, track: const V4Auto(0xCCFFFFFF), minFill: 8),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Text(tr('dashboard_baslangic_e9d2d5', 'Başlanğıc'), style: V4.t(11, color: V4.soft, height: 1.3)),
              const Spacer(),
              Text(tr('dashboard_dogus_6b7bfd', 'Doğuş'), style: V4.t(11, color: V4.soft, height: 1.3)),
            ]),
          ]),
        ),
        // Content tabs + panel.
        if (panel != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: V4ChipRow(children: [
              for (final p in panels)
                V4Chip(
                  key: ValueKey('week-tab-${p.tab.name}'),
                  label: p.label,
                  fontSize: 13,
                  selected: p.tab == panel.tab,
                  onTap: () => setState(() => _tab = p.tab),
                ),
            ]),
          ),
          Container(
            key: ValueKey('week-panel-${panel.tab.name}'),
            margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(26), boxShadow: V4.cardShadow),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                V4IconTile(svg: panel.icon, size: 40, radius: 14, tint: panel.tint, ink: panel.fg, iconSize: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(panel.title, style: V4.t(17, weight: FontWeight.w700, height: 1.25))),
              ]),
              for (final b in panel.blocks) ...[
                const SizedBox(height: 14),
                if (b.heading != null) ...[
                  Text(b.heading!, style: V4.t(12, weight: FontWeight.w700, color: panel.fg, ls: 0.02, height: 1.3)),
                  const SizedBox(height: 4),
                ],
                Text(b.text, style: V4.t(14, color: V4.body, height: 1.6)),
              ],
              if (panel.chips.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final c in panel.chips)
                    Container(
                      constraints: const BoxConstraints(minHeight: 30),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(color: panel.tint, borderRadius: BorderRadius.circular(15)),
                      child: Text(c, style: V4.t(12, weight: FontWeight.w600, color: panel.fg, height: 1.8)),
                    ),
                ]),
              ],
            ]),
          ),
        ],
        // Checklist: the week's tests and doctor visit tip.
        if (checks.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
            child: Row(children: [
              Expanded(child: Text(trInline(_file, 'Bu həftə üçün yoxlama siyahısı'), style: V4.t(18, weight: FontWeight.w700, height: 1.25))),
              Text('$doneCount/${checks.length}', key: const ValueKey('pregnancy-week-checks-count'), style: V4.t(13, weight: FontWeight.w600, color: V4.soft2)),
            ]),
          ),
          Container(
            key: const ValueKey('pregnancy-week-checklist'),
            margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
            child: Column(children: [
              for (var i = 0; i < checks.length; i++)
                _CheckRow(
                  key: ValueKey('week-check-${checks[i].id}'),
                  label: checks[i].label,
                  note: checks[i].note,
                  done: checked.contains(checks[i].id),
                  last: i == checks.length - 1,
                  onTap: () => toggle(checks[i].id),
                ),
            ]),
          ),
        ],
        // Disclaimer.
        const BumpDisclaimerFootnote(
          key: ValueKey('pregnancy-week-disclaimer'),
          margin: EdgeInsets.fromLTRB(20, 18, 20, 0),
          toggleKey: ValueKey('pregnancy-week-disclaimer-toggle'),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(color: const V4Auto(0xE0FFFFFF), borderRadius: BorderRadius.circular(16)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: V4.t(11, color: V4.soft, height: 1.3)),
      const SizedBox(height: 2),
      Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(15, weight: FontWeight.w700, height: 1.3)),
    ]),
  );
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({super.key, required this.label, this.note, required this.done, required this.last, required this.onTap});
  final String label;
  final String? note;
  final bool done, last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: done,
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: V4Auto(0xFFF4ECEC)))),
        child: Row(children: [
          // Checkbox 26, radius 9, 1.8 px border (#D9C9CC; done: coral fill with a white tick).
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: done ? V4.primary : V4.surface,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: done ? V4.primary : const V4Auto(0xFFD9C9CC), width: 1.8),
            ),
            child: done ? const V4Svg(bumpCheck, size: 14, color: V4.onPrimary, strokeWidth: 2.6) : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(
                label,
                style: V4.t(14, weight: FontWeight.w600, height: 1.3).copyWith(decoration: done ? TextDecoration.lineThrough : null),
              ),
              if (note != null) ...[
                const SizedBox(height: 2),
                Text(note!, style: V4.t(12, color: V4.soft2, height: 1.4)),
              ],
            ]),
          ),
        ]),
      ),
    ),
  );
}
