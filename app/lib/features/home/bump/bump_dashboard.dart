// Ported from: src/components/Dashboard.tsx (BumpDashboard: hero, trimester tips, daily content cards, upcoming
//              appointments, development trio, weekly tip, water + quick logs, store cards, "I gave birth").
// Visual: v4 "Yeni Dizayn" HamileMain artboard, full page 1:1: fetus size hero, "Körpəm · N. həftə" chat row
//         (baby chat slot), "Bu həftə" tabbed reading card, "Bu günü qeyd et" trackers, trimester tips checklist
//         ("Bu gün x/y yerinə yetirildi", device-local ticks per day), "Körpənin inkişafı" organ row, "Anacan Aptek ·
//         Doğuşa hazırlıq" product rail; "Kəşf et" and the compact disclaimer footnote follow in dashboard.dart.
//         Not on this page (the artboard has none; they stay reachable from their own screens): appointments
//         calendar, books card, partner shop card, recent blog posts. The headline with the mode switcher is
//         [BumpHeader] (placed by dashboard.dart instead of the greeting top bar).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/data/row.dart' hide Row;
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../domain/js_compat.dart' show jsNumberToString;
import '../../../domain/dates/local_date.dart' show todayKey;
import '../../../domain/pregnancy/fetal_size.dart';
import '../../../state/persisted_store.dart' show localStoreProvider;
import '../../../state/user_store.dart';
import '../dashboard/red_flag_banner.dart';
import '../data/daily_logs.dart';
import '../data/pregnancy_content.dart';
import '../home_inputs.dart';
import '../home_slots.dart';
import '../plan/day_plan_card.dart';
import '../widgets/home_widgets.dart';
import 'bump_aptek_rail.dart';
import 'bump_upcoming.dart';
import 'bump_v4.dart';
import 'pregnancy_week_screen.dart';

const String _file = 'bump_dashboard.dart';

/// `getMoodEmoji(mood)`.
String moodEmoji(num mood) {
  if (mood >= 4) return '😊';
  if (mood >= 3) return '🙂';
  if (mood >= 2) return '😐';
  if (mood >= 1) return '😔';
  return '❓';
}

/// `getTrimesterInfo(trimester)`.
({String title, String emoji}) trimesterInfo(int trimester) => switch (trimester) {
  1 => (title: tr('dashboard_1_ci_trimester_tovsiyeleri_0a4c84', '1-ci Trimester Tövsiyələri'), emoji: '🌱'),
  2 => (title: tr('dashboard_2_ci_trimester_tovsiyeleri_16e100', '2-ci Trimester Tövsiyələri'), emoji: '🌸'),
  _ => (title: tr('dashboard_3_cu_trimester_tovsiyeleri_93f711', '3-cü Trimester Tövsiyələri'), emoji: '🍼'),
};

String trimesterLabel(int trimester) => switch (trimester) {
  1 => tr('dashboard_1_trimester', '1-ci Trimester'),
  2 => tr('dashboard_2_trimester', '2-ci Trimester'),
  _ => tr('dashboard_3_trimester', '3-cü Trimester'),
};

/// v4 section title of the trimester tips ("1-ci trimester tövsiyələri").
String _tipsTitle(int trimester) => switch (trimester) {
  1 => trInline(_file, '1-ci trimester tövsiyələri'),
  2 => trInline(_file, '2-ci trimester tövsiyələri'),
  _ => trInline(_file, '3-cü trimester tövsiyələri'),
};

/// Mood 1–5 → the design's words.
String _moodWord(num mood) {
  if (mood >= 4) return trInline(_file, 'Yaxşı');
  if (mood >= 2) return trInline(_file, 'Normal');
  if (mood >= 1) return trInline(_file, 'Pis');
  return '—';
}

class BumpDashboard extends ConsumerWidget {
  const BumpDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userStoreProvider);
    final preg = user.getPregnancyData();
    final nav = ref.watch(homeNavigationProvider);
    final slots = ref.watch(homeSlotsProvider);
    final profile = ref.watch(homeProfileRowProvider);
    final language = user.language;
    final multiples = profile?['multiples_type'];
    final isMultiple = multiples is String && multiples.isNotEmpty && multiples != 'single';

    final navState = PregnancyDayNavigation.of(preg?.lastPeriodDate);
    final pregnancyDay = navState.selectedDay;
    final selectedWeek = navState.selectedWeek;
    final selectedTrimester = navState.selectedTrimester;

    final weeklyTips = ref.watch(weeklyTipsQuery((selectedWeek, 'bump'))).data ?? const [];
    final dayContent = ref.watch(pregnancyContentByDayQuery(pregnancyDay)).data;
    final tips = ref.watch(trimesterTipsQuery(selectedTrimester)).data ?? const [];
    final fruitImages = ref.watch(fruitImagesQuery).data ?? const [];
    final illustrations = ref.watch(fetusIllustrationsQuery).data ?? const [];
    ref.watch(dailyLogsProvider);
    final logs = ref.read(dailyLogsProvider.notifier);

    // Hooks run before the early return (React "Rendered more hooks" fix).
    final fetusMonth = math.min((selectedWeek / 4.4).ceil(), 9);
    final fetusRemote = fetusIllustrationForMonth(illustrations, fetusMonth);
    final fetusPrev = fetusIllustrationForMonth(illustrations, fetusMonth - 1 < 1 ? 1 : fetusMonth - 1);
    final fetusNext = fetusIllustrationForMonth(illustrations, fetusMonth + 1 > 9 ? 9 : fetusMonth + 1);

    if (preg == null) return const SizedBox.shrink();

    final weekData = getDynamicFruitData(fruitImages, pregnancyDay, selectedWeek, dayContent);
    final daysLeft = navState.daysUntilDueFromSelected;
    final progressPercent = pregnancyDay / 280 * 100;
    final waterCount = logs.waterToday();
    final currentMood = logs.visibleTodayLog()?.number('mood') ?? 0;
    final showBirthButton = preg.currentWeek >= 27;
    final currentWeekTip = weeklyTips.isEmpty ? null : weeklyTips.first;
    final weekDay = formatTrInline(_file, 'Həftə {inline_0} · Gün {inline_1}', [selectedWeek, navState.selectedDayInWeek]);

    Future<void> addWater() async {
      unawaited(HapticFeedback.lightImpact());
      await logs.updateWaterIntake(1);
      if (!context.mounted) return;
      _toast(context)?.show(
        title: tr('dashboard_su_elave_edildi_7b894d', 'Su əlavə edildi! 💧'),
        description: '${waterCount + 1}/8 ${tr('dashboard_glasses', 'stəkan')}',
      );
    }

    // "Bu həftə" tabs: the day's content plus the week's tip.
    final reads = <_Read>[
      if (_s(dayContent?['baby_development']) case final text?)
        _Read.split(PregnancyWeekTab.baby, tr('dashboard_korpenin_inkisafi_269d83', 'Körpənin inkişafı'), V4.green2, V4.greenInk, text, weekDay),
      if (_s(dayContent?['body_changes']) case final text?)
        _Read.split(PregnancyWeekTab.body, trInline(_file, 'Bədəndəki dəyişikliklər'), V4.primary, V4.primaryText, text, weekDay),
      if (_s(dayContent?['daily_tip']) case final text?)
        _Read.split(PregnancyWeekTab.tip, trInline(_file, 'Günün tövsiyəsi'), V4.amberInk, const V4Auto(0xFF8A4E00), text, trInline(_file, 'Günün məsləhəti')),
      if (currentWeekTip != null && _s(currentWeekTip.str('content')) != null)
        _Read(
          PregnancyWeekTab.tip,
          '${tr('dashboard_hefte_3aa886', 'Həftə')} $selectedWeek ${tr('dashboard_tovsiyesi_6412b4', 'Tövsiyəsi')}',
          V4.lavInk,
          V4.lavInk,
          _s(currentWeekTip.str('title')),
          currentWeekTip.str('content')!,
          weekDay,
          id: 'weekly',
        ),
      if (isMultiple && _s(dayContent?['multiples_tip']) != null)
        _Read.split(
          PregnancyWeekTab.multiples,
          tr('dashboard_ekiz_hameleliyiniz_ucun', 'Əkiz Hamiləliyiniz üçün'),
          V4.blueInk,
          V4.blueInk,
          _s(dayContent?['multiples_tip'])!,
          weekDay,
        ),
    ];

    final children = <Widget>[
      // Red flag: today's BP ≥140/90 → automatic warning.
      RedFlagBanner(onOpenTool: nav.openTool),
      _Hero(
        trimester: selectedTrimester,
        week: selectedWeek,
        pregnancyDay: pregnancyDay,
        daysLeft: daysLeft,
        fruit: weekData.fruit,
        lengthCm: weekData.lengthCm,
        weightG: weekData.weightG,
        progressPercent: progressPercent,
        isMultiple: isMultiple,
        fetus: BumpFetus(
          remote: fetusRemote,
          month: fetusMonth,
          week: selectedWeek,
          preload: [fetusNext, fetusPrev],
          alt: '$selectedWeek ${tr('dashboard_week_baby', 'həftəlik körpə')}',
        ),
        onGuide: () => openPregnancyWeek(context),
      ),
      homeSlot(context, slots.babyChatCard),
      if (showBirthButton) _BirthCta(onTap: () => slots.showBirthOnboarding?.call(context)),
      if (reads.isNotEmpty) ...[
        BumpSectionHeader(title: trInline(_file, 'Bu həftə'), trailingText: weekDay),
        _WeekReadCard(reads: reads, language: language),
      ],
      // Water + quick logs ("Bu günü qeyd et").
      BumpSectionHeader(
        title: trInline(_file, 'Bu günü qeyd et'),
        link: trInline(_file, 'Statistika'),
        linkKey: const ValueKey('bump-stats'),
        onLink: () => nav.navigate('calendar'),
      ),
      const SizedBox(height: 6),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: _Tracker(
            buttonKey: const ValueKey('bump-water-add'),
            valueKey: const ValueKey('bump-water-count'),
            svg: '<path d="M12 22a7 7 0 0 0 7-7c0-2-1-3.9-3-5.5s-3.5-4-4-6.5c-.5 2.5-2 4.9-4 6.5C6 11.1 5 13 5 15a7 7 0 0 0 7 7z"/>',
            tint: V4.blueTint,
            ink: V4.blueInk,
            buttonInk: V4.blueInk,
            value: '$waterCount / 10',
            label: tr('common_su_water', 'Su'),
            semantic: trInline(_file, 'Bir stəkan su əlavə et'),
            onTap: addWater,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Tracker(
            buttonKey: const ValueKey('quick-vitamin'),
            svg: '<path d="M10.5 20.5l10-10a4.95 4.95 0 1 0-7-7l-10 10a4.95 4.95 0 1 0 7 7zM8.5 8.5l7 7"/>',
            tint: V4.pinkTint,
            ink: V4.primaryText,
            buttonInk: V4.deep,
            value: '—',
            label: tr('dashboard_vitamin_8331ee', 'Vitamin'),
            semantic: trInline(_file, 'Vitamin qəbulunu qeyd et'),
            onTap: () => nav.openTool('vitamin-tracker'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Tracker(
            buttonKey: const ValueKey('quick-exercise'),
            svg: '<path d="M22 12h-4l-3 9L9 3l-3 9H2"/>',
            tint: V4.greenTint,
            ink: V4.greenInk,
            buttonInk: V4.greenInk,
            value: '—',
            label: tr('dashboard_mesq_046a80', 'Məşq'),
            semantic: tr('dashboard_mesq_046a80', 'Məşq'),
            onTap: () => nav.openTool('safety'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Tracker(
            buttonKey: const ValueKey('quick-mood'),
            svg: '<path d="M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM8.5 14.5a4.5 4.5 0 0 0 7 0M9 9.5h.01M15 9.5h.01"/>',
            tint: V4.amberTint,
            ink: V4.amberInk,
            buttonInk: V4.amberDeep,
            value: _moodWord(currentMood),
            label: tr('dashboard_ehval_0457f9', 'Əhval'),
            semantic: trInline(_file, 'Əhvalı qeyd et'),
            onTap: () => nav.openTool('mood-diary'),
          ),
        ),
      ]),
      // "Bu günün planı": ticks from the trackers above (prototype dayPlan).
      DayPlanCard(stage: 'bump', pregnancyWeek: preg.currentWeek),
      if (tips.isNotEmpty) _TrimesterTips(trimester: selectedTrimester, tips: tips),
      BumpSectionHeader(
        title: tr('dashboard_korpenin_inkisafi_269d83', 'Körpənin inkişafı'),
        subtitle: trInline(_file, 'Nə vaxt formalaşır'),
        link: trInline(_file, 'Hamısı'),
        linkKey: const ValueKey('bump-dev-all'),
        onLink: () => openPregnancyWeek(context),
      ),
      _Development(week: selectedWeek),
      // "Qarşıda": appointments + pregnancy milestones, only while `pregnancy_milestones_enabled` is on.
      const BumpUpcoming(),
      // Aptek (only where the app wires the store): the compact "Doğuşa hazırlıq" rail, or the store's own card
      // when nothing matches the pregnancy offer.
      if (slots.aptekHomeCard != null)
        if (bumpAptekOffer(ref) case final offer when offer.isNotEmpty)
          BumpAptekRail(products: offer)
        else
          slots.aptekHomeCard!(context, 'bump'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children);
  }
}

String? _s(Object? v) => v is String && v.isNotEmpty ? v : null;

AToastController? _toast(BuildContext context) {
  try {
    return AToastHost.of(context);
  } catch (_) {
    return null;
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.trimester,
    required this.week,
    required this.pregnancyDay,
    required this.daysLeft,
    required this.fruit,
    required this.lengthCm,
    required this.weightG,
    required this.progressPercent,
    required this.isMultiple,
    required this.fetus,
    required this.onGuide,
  });

  final int trimester, week, pregnancyDay, daysLeft;
  final String fruit;
  final num lengthCm, weightG;
  final double progressPercent;
  final bool isMultiple;
  final BumpFetus fetus;
  final VoidCallback onGuide;

  @override
  Widget build(BuildContext context) {
    final tpl = isMultiple
        ? tr('dashboard_hero_fruit_tpl_multiple', 'Körpələriniz təxminən {fruit} boydadır')
        : trInline(_file, 'Hazırda {fruit} boydayam');
    final parts = tpl.split('{fruit}');
    final pct = progressPercent.round().clamp(0, 100);
    return Container(
      key: const ValueKey('bump-hero'),
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(30), gradient: V4.heroGradient, boxShadow: V4.heroShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              BumpBadge('$pregnancyDay${tr('dashboard_gun_d96b5d', '. gün')} · $daysLeft ${tr('dashboard_gun_qaldi_993281', 'gün qaldı')}'),
              const SizedBox(height: 10),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: parts.first),
                  TextSpan(text: fruit, style: const TextStyle(color: V4.primaryText)),
                  if (parts.length > 1) TextSpan(text: parts[1]),
                ]),
                key: const ValueKey('bump-hero-headline'),
                style: V4.t(22, weight: FontWeight.w600, ls: -0.01, height: 1.2),
              ),
              if (lengthCm > 0 && weightG > 0) ...[
                const SizedBox(height: 6),
                Text(
                  formatTrInline(_file, 'Boyu təxminən {inline_0} sm, çəkisi {inline_1} qr.', [jsNumberToString(lengthCm), formatFetalWeight(weightG)]),
                  key: const ValueKey('bump-hero-size'),
                  style: V4.t(13, color: V4.soft3, height: 1.45),
                ),
              ],
            ]),
          ),
          const SizedBox(width: 6),
          // svg 140×150 with margin -6 -8 -8 0.
          SizedBox(
            width: 132,
            height: 136,
            child: Stack(clipBehavior: Clip.none, children: [Positioned(top: -6, left: 0, child: BumpMainArt(fetus: fetus))]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(tr('dashboard_baslangic_e9d2d5', 'Başlanğıc'), style: V4.t(11, weight: FontWeight.w600, color: V4.soft2, height: 1.3)),
          Text('$pct%', key: const ValueKey('bump-progress-pct'), style: V4.t(11, weight: FontWeight.w600, color: V4.primaryText, height: 1.3)),
          Text(tr('dashboard_dogus_6b7bfd', 'Doğuş'), style: V4.t(11, weight: FontWeight.w600, color: V4.soft2, height: 1.3)),
        ]),
        const SizedBox(height: 6),
        BumpProgress(value: progressPercent / 100),
        const SizedBox(height: 14),
        Semantics(
          button: true,
          child: GestureDetector(
            key: const ValueKey('bump-week-guide'),
            behavior: HitTestBehavior.opaque,
            onTap: onGuide,
            child: SizedBox(
              height: 44,
              child: Row(children: [
                Expanded(child: Text(trInline(_file, 'Həftənin bələdçisi'), style: V4.t(13, weight: FontWeight.w600, color: V4.deep, height: 1.2))),
                const V4Svg(bumpChevronRight, size: 16, color: V4.deep, strokeWidth: 1.8),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// One tab of the "Bu həftə" card.
class _Read {
  const _Read(this.tab, this.label, this.dot, this.kickerColor, this.title, this.body, this.meta, {String? id}) : id = id ?? '';

  /// First sentence as the title when the text has more than one sentence.
  factory _Read.split(PregnancyWeekTab tab, String label, Color dot, Color kicker, String text, String meta) {
    final m = RegExp(r'^(.{12,90}?[.!?])\s+(\S.*)$', dotAll: true).firstMatch(text.trim());
    if (m == null) return _Read(tab, label, dot, kicker, null, text.trim(), meta);
    final title = m[1]!.endsWith('.') ? m[1]!.substring(0, m[1]!.length - 1) : m[1]!;
    return _Read(tab, label, dot, kicker, title, m[2]!, meta);
  }

  final PregnancyWeekTab tab;
  final String id;
  final String label;
  final Color dot, kickerColor;
  final String? title;
  final String body;
  final String meta;

  String get key => id.isEmpty ? tab.name : id;
}

class _WeekReadCard extends StatefulWidget {
  const _WeekReadCard({required this.reads, required this.language});
  final List<_Read> reads;
  final String language;

  @override
  State<_WeekReadCard> createState() => _WeekReadCardState();
}

class _WeekReadCardState extends State<_WeekReadCard> {
  String? _sel;

  @override
  Widget build(BuildContext context) {
    final reads = widget.reads;
    final art = reads.where((r) => r.key == _sel).firstOrNull ?? reads.first;
    final language = widget.language;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      const SizedBox(height: 10),
      BumpBleed(
        height: 44,
        child: V4ChipRow(children: [
          for (final r in reads)
            V4Chip(
              key: ValueKey('bump-read-tab-${r.key}'),
              label: r.label,
              selected: r == art,
              dot: r == art ? V4.onPrimary : r.dot,
              onTap: () => setState(() => _sel = r.key),
            ),
        ]),
      ),
      Container(
        key: ValueKey('bump-read-${art.key}'),
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
        decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(28), boxShadow: V4.cardShadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(cssUppercase(art.label, language), style: V4.t(11, weight: FontWeight.w600, color: art.kickerColor, ls: 0.02, height: 1.3)),
          if (art.title != null) ...[
            const SizedBox(height: 4),
            Text(art.title!, style: V4.t(17, weight: FontWeight.w600, height: 1.3)),
          ],
          const SizedBox(height: 10),
          Text(art.body, maxLines: 4, overflow: TextOverflow.ellipsis, style: V4.t(14, color: V4.body, height: 1.6)),
          const SizedBox(height: 10),
          Container(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: V4.line))),
            child: Row(children: [
              Expanded(child: Text(art.meta, style: V4.t(11, color: V4.soft, height: 1.3))),
              Semantics(
                button: true,
                child: GestureDetector(
                  key: const ValueKey('bump-read-more'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => openPregnancyWeek(context, tab: art.tab),
                  child: SizedBox(
                    height: 44,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(trInline(_file, 'Davamını oxu'), style: V4.t(13, weight: FontWeight.w600, color: V4.primaryText, height: 1.2)),
                      const SizedBox(width: 2),
                      const V4Svg(bumpChevronRight, size: 15, color: V4.primaryText, strokeWidth: 1.8),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    ]);
  }
}

class _Tracker extends StatelessWidget {
  const _Tracker({
    required this.buttonKey,
    this.valueKey,
    required this.svg,
    required this.tint,
    required this.ink,
    required this.buttonInk,
    required this.value,
    required this.label,
    required this.semantic,
    required this.onTap,
  });
  final Key buttonKey;
  final Key? valueKey;
  final String svg;
  final Color tint, ink, buttonInk;
  final String value, label, semantic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(22), boxShadow: V4.cardShadow),
      child: Column(children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
          child: V4Svg(svg, size: 18, color: ink, strokeWidth: 1.8),
        ),
        const SizedBox(height: 6),
        Text(value, key: valueKey, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: V4.t(14, weight: FontWeight.w600, height: 1.25)),
        const SizedBox(height: 2),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: V4.t(11, color: V4.soft, height: 1.25)),
        const SizedBox(height: 6),
        Semantics(
          button: true,
          label: semantic,
          child: GestureDetector(
            key: buttonKey,
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(22)),
              child: V4Svg(bumpPlus, size: 16, color: buttonInk, strokeWidth: 1.8),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Trimester tips as a daily checklist: coloured icon tile, text, tick circle; ticks are device-local per day.
class _TrimesterTips extends ConsumerStatefulWidget {
  const _TrimesterTips({required this.trimester, required this.tips});
  final int trimester;
  final Rows tips;

  @override
  ConsumerState<_TrimesterTips> createState() => _TrimesterTipsState();
}

class _TrimesterTipsState extends ConsumerState<_TrimesterTips> {
  static const _tints = [
    (V4.greenTint, V4.greenInk),
    (V4.amberTint, V4.amberInk),
    (V4Auto(0xFFEFE9FD), V4.lavInk),
    (V4.pinkTint, V4.primaryText),
    (V4.blueTint, V4.blueInk),
  ];

  @override
  Widget build(BuildContext context) {
    final tips = widget.tips;
    final store = ref.watch(localStoreProvider);
    final uid = ref.watch(homeUserIdProvider);
    final key = bumpChecksKey(uid, 'tips:${todayKey()}');
    final done = readBumpChecks(store, key);
    String id(int i) => tips[i].str('id') ?? '$i';
    final doneCount = [for (var i = 0; i < tips.length; i++) id(i)].where(done.contains).length;
    void toggle(String tipId) {
      final next = {...done};
      if (!next.remove(tipId)) next.add(tipId);
      writeBumpChecks(store, key, next, dropPrefix: bumpChecksKey(uid, 'tips:'));
      setState(() {});
    }

    return Column(
      key: const ValueKey('trimester-tips'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        BumpSectionHeader(
          title: _tipsTitle(widget.trimester),
          subtitle: formatTrInline(_file, 'Bu gün {inline_0}/{inline_1} yerinə yetirildi', [doneCount, tips.length]),
        ),
        Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < tips.length; i++)
              Semantics(
                button: true,
                checked: done.contains(id(i)),
                child: GestureDetector(
                  key: ValueKey('tip-${id(i)}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => toggle(id(i)),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 56),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      border: i == tips.length - 1 ? null : const Border(bottom: BorderSide(color: V4Auto(0xFFF4ECEC))),
                    ),
                    child: Row(children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: _tints[i % _tints.length].$1, borderRadius: BorderRadius.circular(12)),
                        child: AEmoji(tips[i].str('icon') ?? '', size: 17),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          tips[i].str('tip_text') ?? '',
                          style: V4.t(13, weight: FontWeight.w500, color: done.contains(id(i)) ? V4.soft : V4.ink, height: 1.35),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _TickCircle(on: done.contains(id(i))),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ],
    );
  }
}

/// 24 px tick circle: white with a 1.5 px #D9C9CC ring, or green with a white tick.
class _TickCircle extends StatelessWidget {
  const _TickCircle({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: on ? V4.green2 : V4.surface,
      shape: BoxShape.circle,
      border: Border.all(color: on ? V4.green2 : const V4Auto(0xFFD9C9CC), width: 1.5),
    ),
    child: on ? const V4Svg(bumpCheck, size: 12, color: V4.onPrimary, strokeWidth: 3) : null,
  );
}

/// "Körpənin inkişafı" organ row (the app's milestone weeks: eyes 8, fingers 10, ears 16, kicks 18, hair 22).
class _Development extends StatelessWidget {
  const _Development({required this.week});
  final int week;

  @override
  Widget build(BuildContext context) {
    final items = [
      (tr('dashboard_goz_fbc05e', 'Göz'), 8, '<path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12zM12 9a3 3 0 1 1 0 6 3 3 0 0 1 0-6z"/>'),
      (tr('dashboard_qulaq_93ab', 'Qulaq'), 16, '<path d="M6 8.5a6.5 6.5 0 1 1 13 0c0 6-6 6-6 10a3.5 3.5 0 1 1-7 0M15 8.5a2.5 2.5 0 0 0-5 0v1a2 2 0 1 1 0 4"/>'),
      (
        tr('dashboard_barmaq_18bc', 'Barmaq'),
        10,
        '<path d="M18 11V6a2 2 0 0 0-4 0v5M14 10V4a2 2 0 0 0-4 0v6M10 10.5V6a2 2 0 0 0-4 0v8M18 8a2 2 0 1 1 4 0v6a8 8 0 0 1-8 8h-2c-2.8 0-4.5-.9-6-2.4l-3.6-3.6a2 2 0 0 1 2.8-2.8L7 15"/>',
      ),
      (
        tr('dashboard_tepik_9a873a', 'Təpik'),
        18,
        '<path d="M4 16v-2.4C4 11.5 3 10.5 3 8c0-2.7 1.5-6 4.5-6C9.4 2 10 3.8 10 5.5c0 3.1-2 5.7-2 8.7V16a2 2 0 1 1-4 0zM20 20v-2.4c0-2.1 1-3.1 1-5.6 0-2.7-1.5-6-4.5-6C14.6 6 14 7.8 14 9.5c0 3.1 2 5.7 2 8.7V20a2 2 0 1 0 4 0z"/>',
      ),
      (tr('dashboard_sac_a09eaa', 'Saç'), 22, '<path d="M4 14c0-5 3.6-9 8-9s8 4 8 9M7 8c1 2 3 3 5 3s4-1 5-3M12 5v6"/>'),
    ];
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(0, 14, 0, 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            _Organ(index: i, label: items[i].$1, fromWeek: items[i].$2, svg: items[i].$3, on: week >= items[i].$2),
          ],
        ]),
      ),
    );
  }
}

class _Organ extends StatelessWidget {
  const _Organ({required this.index, required this.label, required this.fromWeek, required this.svg, required this.on});
  final int index, fromWeek;
  final String label, svg;
  final bool on;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: ValueKey('dev-$index-${on ? 'on' : 'off'}'),
      width: 64,
      child: Column(children: [
        CustomPaint(
          foregroundPainter: on ? null : const BumpDashedBorder(color: V4.line2, radius: 18),
          child: Container(
            width: 54,
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? V4.coralTint : V4.white, borderRadius: BorderRadius.circular(18)),
            child: V4Svg(svg, size: 24, color: on ? V4.primaryText : V4.faint, strokeWidth: 1.8),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, textAlign: TextAlign.center, style: V4.t(11, weight: FontWeight.w600, height: 1.2)),
        const SizedBox(height: 2),
        Text(formatTrInline(_file, '~{inline_0}. həftə', [fromWeek]), style: V4.t(10, color: V4.soft, height: 1.2)),
      ]),
    );
  }
}

class _BirthCta extends StatelessWidget {
  const _BirthCta({required this.onTap});
  final VoidCallback onTap;

  /// Compact row under the hero (same shape as the "Körpəm" chat row): coral icon tile, title + sub, coral pill.
  @override
  Widget build(BuildContext context) {
    final label = tr('dashboard_dogum_etdim_e3eca9', 'Doğum etdim! 🎉').replaceAll(RegExp(r'[!\s]*🎉'), '').trim();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: PressScale(
          key: const ValueKey('birth-cta'),
          scale: 0.98,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: V4.coralTint, borderRadius: BorderRadius.circular(22)),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: V4.surface, shape: BoxShape.circle),
                child: const AIcon(AIcons.partyPopper, size: 18, color: V4.primaryText),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(14, weight: FontWeight.w600, height: 1.3)),
                  const SizedBox(height: 2),
                  Text(
                    tr('dashboard_analiq_seyahetinize_baslayin_b03582', 'Analıq səyahətinizə başlayın'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V4.t(12, color: V4.soft, height: 1.3),
                  ),
                ]),
              ),
              const SizedBox(width: 8),
              const AIcon(AIcons.chevronRight, size: 18, color: V4.primaryText),
            ]),
          ),
        ),
      ),
    );
  }
}
