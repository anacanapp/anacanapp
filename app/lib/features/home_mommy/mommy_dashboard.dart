// Ported from: src/components/Dashboard.tsx (MommyDashboard, getBabyFunFacts / getBabyDailyFunFact are unused there)
//
//              v4 look: design artboard `Main`, section for section: headline + child switcher, baby hero card,
//              "Körpənin inkişafı" reading tabs, "Bu günü qeyd et" tiles, "Anacan Aptek" product rail, "İnkişaf
//              mərhələləri" strip. The shared home frame adds "Kəşf et" (stories) and the disclaimer below this body.
//              Blocks the artboard does not have are no longer rendered here; their features stay reachable from
//              their own tools and screens. Only two conditional cards remain: an active illness (health safety) and
//              the birth-term question that the corrected age depends on.
//
// The mommy stage body of the shared home (inside `.a-shell`, below stories / banners / recap). Blocks owned by
// other features come from [MommyHomeSlots]. Navigation defaults to the shell (`openScreen` / `openToolId`).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/i18n/language_controller.dart';
import '../../core/i18n/count_format.dart' show getOrdinal;
import '../../core/i18n/tr.dart';
import '../../core/offline/outbox_copy.dart';
import '../../design/design.dart';
import '../../shell/nav/shell_controller.dart';
import '../../state/persisted_store.dart';
import '../baby/data/baby_repository.dart';
import '../baby/hooks/baby_services.dart';
import '../baby/hooks/use_baby_insight.dart';
import '../baby/hooks/use_baby_logs.dart';
import '../baby/hooks/use_baby_records.dart';
import '../baby/hooks/use_children.dart';
import '../baby/hooks/use_content_queries.dart';
import '../baby/widgets/child_selector.dart';
import '../recovery/recovery_home_card.dart';
import '../search/global_search_sheet.dart' show GlobalSearchButton;
import 'mommy_home_slots.dart';
import 'period/mommy_period_banner.dart';
import 'mommy_parenting_tip.dart';
import 'widgets/care_trackers.dart';
import 'widgets/development_tips_widget.dart';
import 'widgets/mommy_aptek_rail.dart';
import 'widgets/mommy_ui.dart' show upper;
import 'widgets/mommy_v4.dart';
import 'widgets/prematurity_backfill_card.dart';
import 'widgets/baby_crisis_widget.dart';
import 'widgets/growth_tracker_widget.dart';
import 'widgets/quick_stats_widget.dart';
import 'widgets/teething_widget.dart';

/// Account facts the mommy home reads (`useAuth().isAdmin`, `profile.country_code`); tests override it.
class MommyHomeEnv {
  const MommyHomeEnv({this.isAdmin = false, this.countryCode});
  final bool isAdmin;
  final String? countryCode;
}

final mommyHomeEnvProvider = Provider<MommyHomeEnv>(
  (ref) => MommyHomeEnv(isAdmin: ref.watch(isAdminProvider), countryCode: ref.watch(authProfileProvider)?.countryCode),
);

/// `useDisabledTools().isToolDisabled` (disabled tools of the app language).
final mommyDisabledToolsProvider = Provider<List<String>>((ref) => ref.watch(disabledToolsProvider));

/// Backend url for the AI insight scope (`getBackendConfig().url`); '' while unknown.
final babyInsightBackendProvider = Provider<String>((ref) {
  try {
    return ref.watch(premiumEntitlementInputsProvider).backend;
  } catch (_) {
    return '';
  }
});

/// Formula ml of a log: `amount_ml`, else the `<n> ml` in its notes.
num formulaMlOf(BabyLog l) {
  if (l.amountMl != null) return l.amountMl!;
  final m = RegExp(r'(\d+)\s*ml', caseSensitive: false).firstMatch(l.notes ?? '');
  return int.tryParse(m?.group(1) ?? '0') ?? 0;
}

/// `aiInsightStats` from today's stats.
BabyInsightStats insightStatsOf(TodayStats s) => BabyInsightStats(
      sleepMinutes: s.sleepMinutes != 0 ? s.sleepMinutes : (s.sleepHours * 60).round(),
      sleepCount: s.sleepLogs.length,
      feedingCount: s.feedingCount,
      breastCount: s.breastFeedingCount,
      formulaCount: s.formulaCount,
      formulaMl: s.feedingLogs.where((l) => l.feedType == 'formula').fold<num>(0, (sum, l) => sum + formulaMlOf(l)),
      solidCount: s.solidCount,
      diaperCount: s.diaperCount,
      wetCount: s.wetCount,
      dirtyCount: s.dirtyCount,
      mixedCount: s.bothCount,
    );

class MommyDashboard extends ConsumerStatefulWidget {
  const MommyDashboard({super.key, this.onNavigate, this.onNavigateToTool, this.showHeader = true});

  /// Draws the v4 headline + child switcher (artboard `Main`). The shared home frame may hide it when it renders
  /// [MommyHomeHeader] itself.
  final bool showHeader;

  /// `onNavigate(screen)`; default: the shell opens the screen.
  final void Function(String screen)? onNavigate;

  /// `onNavigateToTool(tool)`; default: the shell opens the tool from the dashboard.
  final void Function(String tool)? onNavigateToTool;

  @override
  ConsumerState<MommyDashboard> createState() => _MommyDashboardState();
}

class _MommyDashboardState extends ConsumerState<MommyDashboard> {
  BabyInsightController? _insight;
  Timer? _minuteTick;
  int _milestonePage = 0;
  bool _milestonePageInit = false;
  final _rail = ScrollController();
  bool _railPositioned = false;
  int _tipOffset = 0;
  final _trackersKey = GlobalKey<MommyCareTrackersState>();

  static const _file = 'mommy_dashboard.dart';

  @override
  void initState() {
    super.initState();
    // Minute refresh for relative texts (the per-second timer text lives in ElapsedTime).
    _minuteTick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _minuteTick?.cancel();
    _insight?.dispose();
    _rail.dispose();
    super.dispose();
  }

  void _navigate(String screen) =>
      widget.onNavigate != null ? widget.onNavigate!(screen) : ref.read(shellProvider.notifier).openScreen(screen);
  void _navigateTool(String tool) =>
      widget.onNavigateToTool != null ? widget.onNavigateToTool!(tool) : ref.read(shellProvider.notifier).openToolId(tool);

  BabyInsightController _insightController() => _insight ??= BabyInsightController(
        store: ref.read(localStoreProvider),
        repository: ref.read(babyRepositoryProvider),
        peekRemainingDaily: (f) => ref.read(babyCareServicesProvider).peekRemainingDaily(f),
      );

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(appLanguageProvider);
    final children = ref.watch(childrenProvider);
    final slots = ref.watch(mommyHomeSlotsProvider);
    final selected = children.selectedChild;
    final age = selected == null ? null : getChildAge(selected);

    final contentDay = age == null ? 0 : (age.correctionApplied ? age.correctedDayNumber : age.dayNumber);
    final dailyInfo = ref.watch(babyDailyInfoQuery(contentDay > 0 ? contentDay : null)).data;
    final mommyMessage = ref.watch(mommyDailyMessageQuery(contentDay > 0 ? contentDay : null)).data;
    final logs = ref.watch(babyLogsProvider);

    // AI insight props (re-render).
    final insight = _insightController();
    insight.update(
      selected != null && age != null ? insightStatsOf(logs.todayStats) : null,
      selected != null && age != null ? BabyInsightChild(id: selected.id, ageMonths: age.months, ageDays: age.days, gender: selected.gender) : null,
      BabyInsightScope(backend: ref.watch(babyInsightBackendProvider), userId: ref.watch(authUserProvider)?.id, language: language),
    );

    if (selected == null && children.loadError) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 200),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(outboxCopy('children_load_failed_title'), textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.43, fontWeight: FontWeight.w500, color: AnacanTokens.of(context).shadcn.foreground)),
            const SizedBox(height: 12),
            Text(outboxCopy('children_load_failed_desc'), textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.33, color: AnacanTokens.of(context).shadcn.mutedForeground)),
            const SizedBox(height: 12),
            GestureDetector(
              key: const ValueKey('children-retry'),
              onTap: () => ref.read(childrenActionsProvider).refetch(),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: AnacanTokens.of(context).shadcn.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(outboxCopy('children_load_retry'),
                    style: TextStyle(fontSize: 14, height: 1.43, fontWeight: FontWeight.w500, color: AnacanTokens.of(context).shadcn.primary)),
              ),
            ),
          ]),
        ),
      );
    }
    if (selected == null || age == null) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 200),
        child: Center(
          child: APulseBox(
            child: Text(tr('dashboard_yuklenir_5557de', 'Yüklənir...'),
                style: TextStyle(fontSize: 14, height: 1.43, color: AnacanTokens.of(context).shadcn.mutedForeground)),
          ),
        ),
      );
    }

    final months = age.months;
    final remainingDays = age.remainingDays;
    final slotArgs = MommySlotArgs(
      onNavigate: _navigate,
      onNavigateToTool: _navigateTool,
      childMonths: age.months,
      babyMonths: months,
      babyName: selected.name,
    );

    // Milestones (all on the rail; a 5-per-page index drives the achievement checks like React).
    final ms = ref.watch(babyMilestonesProvider);
    final all = ms.definitions;
    final achieved = [for (final m in all) ms.isMilestoneAchieved(m.id)];
    final totalPages = (all.length / 5).ceil();
    if (!_milestonePageInit && all.isNotEmpty) {
      _milestonePageInit = true;
      for (var p = 0; p < totalPages; p++) {
        if (achieved.skip(p * 5).take(5).any((a) => !a)) {
          _milestonePage = p;
          break;
        }
      }
    }
    final pageAchieved = achieved.skip(_milestonePage * 5).take(5).toList();
    if (pageAchieved.isNotEmpty && pageAchieved.every((a) => a) && _milestonePage < totalPages - 1) _milestonePage++;
    if (!_railPositioned && all.isNotEmpty) {
      _railPositioned = true;
      final first = achieved.indexOf(false);
      if (first > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_rail.hasClients) _rail.jumpTo(((first - 1) * 72.0).clamp(0, _rail.position.maxScrollExtent));
        });
      }
    }

    Future<void> onMilestone(String id) async {
      final toast = AToastHost.of(context);
      await ref.read(babyCareServicesProvider).hapticMedium();
      await ref.read(babyMilestonesActionsProvider).toggleMilestone(
            id,
            toast: ({String? title, String? description, bool destructive = false}) =>
                toast.show(title: title, description: description, destructive: destructive),
          );
      final page = all.skip(_milestonePage * 5).take(5);
      final count = page.where((m) => ms.isMilestoneAchieved(m.id)).length;
      final services = ref.read(babyCareServicesProvider);
      if (count == 0) {
        unawaited(services.unlockAchievement('milestone_first', 'mommy'));
      } else if (count >= 4) {
        unawaited(services.unlockAchievement('milestone_5', 'mommy'));
      }
    }

    final lang = language;
    final eyebrow = V4.t(11, weight: FontWeight.w600, color: V4.soft, ls: 0.06);

    Widget section(Widget child, {double top = 26}) => Padding(padding: EdgeInsets.only(top: top), child: child);
    Widget sec({double top = 26, required Widget child}) => section(child, top: top);
    // A slot card (water, day plan) a little apart from the card above it; an empty slot adds no gap.
    Widget spacedSlot(MommySlot id) {
      final w = slots.slot(context, id, slotArgs);
      return w is SizedBox ? w : Padding(padding: const EdgeInsets.only(top: 14), child: w);
    }

    Widget gate(String feature, String title, String subtitle, Widget child, {String? blur}) =>
        slots.gate(context, PremiumGateArgs(feature: feature, title: title, subtitle: subtitle, blur: blur, child: child));

    // Hero: development tip of the (corrected) age group; tapping the card shows the next tip.
    final tipMonths = age.correctionApplied ? age.correctedMonths : months;
    final tips = ref.watch(developmentTipsQuery(developmentAgeGroup(tipMonths))).data ?? const <DevelopmentTip>[];
    final tip = tips.isEmpty ? null : tips[(contentDay + _tipOffset) % tips.length];
    final growth = ref.watch(babyGrowthQuery).data ?? const <Map<String, dynamic>>[];
    final latestGrowth = growth.isNotEmpty ? growth.first : null;
    final teeth = ref.watch(teethingSummaryProvider);
    String num1(Object? v) {
      if (v is! num) return '–';
      final s = v.toStringAsFixed(v == v.roundToDouble() ? 0 : (v * 10 == (v * 10).roundToDouble() ? 1 : 2));
      return s;
    }

    final weight = latestGrowth?['weight_kg'];
    final height = latestGrowth?['height_cm'];

    // Reading tabs: today's info and the message for mom.
    final meta = StringBuffer('${tr('mommy_hero_day_label', 'Gün')} $contentDay');
    if (age.correctionApplied) meta.write(' (${tr('preemie_corrected_short', 'korreksiya')})');
    meta.write(' · ');
    meta.write(age.days == 0
        ? tr('pregnancy_utils_first_day', '1-ci gün')
        : '$months ${tr('mommy_meta_months', 'ay')}, $remainingDays ${tr('mommy_meta_days', 'gün')}');
    (String?, String) split(String text) {
      final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
      if (lines.length > 1) return (lines.first, lines.skip(1).join('\n'));
      return (null, lines.isEmpty ? '' : lines.first);
    }

    final parentingTip = ref.watch(mommyParentingTipProvider);
    final readings = <MommyReading>[
      if (dailyInfo != null)
        () {
          final (title, body) = split('${dailyInfo['info'] ?? ''}');
          return MommyReading(
            id: 'dev',
            label: trInline(_file, 'Körpənin inkişafı'),
            dot: V4.green2,
            kicker: upper(tr('dashboard_todays_info', 'Bu günün məlumatları')),
            kickerColor: V4.greenInk,
            title: title,
            body: body,
            meta: meta.toString(),
            contentKey: const ValueKey('today-info'),
          );
        }(),
      if (mommyMessage != null)
        () {
          final (title, body) = split('${mommyMessage['message'] ?? ''}');
          return MommyReading(
            id: 'mom',
            label: trInline(_file, 'Anaya mesaj'),
            dot: V4.primary,
            kicker: upper(tr('dashboard_message_for_mom', 'Anaya Mesaj')),
            kickerColor: V4.primaryText,
            title: title,
            body: body,
            meta: meta.toString(),
            contentKey: const ValueKey('mommy-message'),
          );
        }(),
      // Tərbiyə: today's parenting tip, Premium only (null for free users or when no tip fits: no tab).
      if (parentingTip != null)
        MommyReading(
          id: 'edu',
          label: tr('par_tool_name', 'Tərbiyə'),
          dot: V4.amberInk,
          kicker: upper('${tr('par_tool_name', 'Tərbiyə')} · ${parentingTip.bandLabel}'),
          kickerColor: const V4Color(0xFF8A4E00, Color(0xFFF0BE73)),
          title: parentingTip.title,
          body: parentingTip.text,
          bodyMaxLines: 3,
          meta: tr('par_tip_title', 'Günün məsləhəti'),
          link: tr('partnerv2_davamini_oxu', 'Davamını oxu'),
          onLink: () => _navigateTool('parenting'),
          contentKey: const ValueKey('parenting-tip'),
        ),
    ];

    final achievedCount = achieved.where((a) => a).length;
    final env = ref.watch(mommyHomeEnvProvider);
    final disabled = ref.watch(mommyDisabledToolsProvider);
    final weeks = (age.days / 7).floor();
    final aptekOffer = ref.watch(mommyAptekOfferProvider(months));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Headline + child switcher
      if (widget.showHeader)
        Padding(
          padding: const EdgeInsets.only(top: 13),
          child: MommyHomeHeader(
            days: age.dayNumber,
            switcher: const Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              GlobalSearchButton(source: 'mommy'),
              SizedBox(width: 8),
              ChildSelector(v4: true),
            ]),
            below: age.correctionApplied
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(spacing: 6, children: [
                      Text(upper('${tr('preemie_corrected_label', 'Korreksiya olunmuş yaş')}:'), style: eyebrow),
                      Text(upper(age.correctedDisplayText), style: eyebrow.copyWith(color: V4.ink)),
                      if (age.gestationalWeeksAtBirth != null)
                        Text(
                          upper('· ${age.gestationalWeeksAtBirth}${(age.gestationalExtraDays ?? 0) != 0 ? '+${age.gestationalExtraDays}' : ''} '
                              '${tr('preemie_weeks_born', 'həftəlik doğulub')}'),
                          style: eyebrow,
                        ),
                    ]),
                  )
                : null,
          ),
        ),

      // Baby hero card
      sec(
        top: 18,
        child: MommyHeroCard(
          badge: trInline(_file, '{month} ay · {day} gün')
              .replaceFirst('{month}', getOrdinal(months, lang))
              .replaceFirst('{day}', getOrdinal(remainingDays, lang)),
          title: tip?.title ?? age.displayText,
          body: tip?.content,
          initial: selected.name.trim().isEmpty ? '' : String.fromCharCodes(selected.name.trim().runes.take(1)).toUpperCase(),
          onTap: tips.length > 1 ? () => setState(() => _tipOffset++) : null,
          stats: [
            MommyHeroStat(tr('growthtrackerwidget_ceki_b10cc4', 'Çəki'),
                weight is num ? '${num1(weight)} ${tr('growthtrackerwidget_unit_kg', 'kq')}' : '–', key: const ValueKey('hero-weight')),
            MommyHeroStat(tr('growthtrackerwidget_height', 'Boy'),
                height is num ? '${num1(height)} ${tr('growthtrackerwidget_unit_cm', 'sm')}' : '–', key: const ValueKey('hero-height')),
            MommyHeroStat(trInline(_file, 'Diş'), '${teeth.emergedCount} / ${teeth.totalTeeth > 0 ? teeth.totalTeeth : 20}',
                key: const ValueKey('hero-teeth')),
          ],
        ),
      ),

      // Shown only while the child is ill (health safety) or when the birth term is unknown (corrected age).
      slots.slot(context, MommySlot.illnessActive, slotArgs),
      PrematurityBackfillCard(child: selected, onSaved: () => ref.read(childrenActionsProvider).refetch()),
      slots.slot(context, MommySlot.weaningHome, slotArgs),

      // Preemie guide entry for a premature child (under 3 years).
      if (!disabled.contains('preemie-hub') && age.isPremature && months < 36)
        section(
          PressScale(
            scale: 0.98,
            onTap: () => _navigateTool('preemie-hub'),
            child: V4Card(
              key: const ValueKey('mommy-preemie-entry'),
              radius: 24,
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                const V4IconTile(icon: AIcons.heart, size: 44, radius: 14, tint: V4.coralTint, ink: V4.primaryText, iconSize: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('preemie_dash_entry_title', 'Preemie Bələdçisi'), style: V4.t(15, weight: FontWeight.w600, height: 1.3)),
                    const SizedBox(height: 2),
                    Text(tr('preemie_dash_entry_sub', 'NICU, kenquru qayğısı, qidalanma və korreksiya olunmuş yaş'),
                        style: V4.t(12, color: V4.soft, height: 1.4)),
                  ]),
                ),
                const SizedBox(width: 12),
                const AIcon(AIcons.chevronRight, size: 18, color: V4.soft, mirrorInRtl: true),
              ]),
            ),
          ),
          top: 18,
        ),

      // Körpənin inkişafı: today's info / message for mom
      if (readings.isNotEmpty)
        section(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          MommySectionHead(title: trInline(_file, 'Körpənin inkişafı'), trailing: '${tr('mommy_hero_day_label', 'Gün')} $contentDay'),
          MommyReadingTabs(key: ValueKey('reading-${selected.id}'), items: readings),
        ])),

      // Mother's own cards: period after birth, doctor visits, recovery, a sick-day entry.
      MommyPeriodBanner(onOpen: () => _navigate('mommy-period')),
      slots.slot(context, MommySlot.upcomingAppointments, slotArgs),
      RecoveryHomeCard(onOpen: () => _navigate('recovery')),
      slots.slot(context, MommySlot.illnessEntry, slotArgs),

      // Bu günü qeyd et: sleep / feeding / diaper
      section(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        MommySectionHead(
          title: tr('mommy_log_today_title', 'Bu günü qeyd et'),
          link: trInline(_file, 'Statistika'),
          linkKey: const ValueKey('care-stats-link'),
          onLink: () => _navigateTool('baby-tracker'),
        ),
        const SizedBox(height: 6),
        gate(
          'baby_care_tracking',
          tr('premiumgate_babycare_title', 'Qulluq izləmə alətləri'),
          tr('premiumgate_babycare_sub', 'Yuxu, qidalanma və bez dəyişmə qeydləri Premium-da'),
          MommyCareTrackers(
            key: _trackersKey,
            baby: CareBaby(ageInMonths: months),
            insight: insight,
            slotArgs: slotArgs,
            onNavigate: _navigate,
            onNavigateToTool: _navigateTool,
          ),
        ),
        spacedSlot(MommySlot.waterWidget),
        spacedSlot(MommySlot.dayPlan),
      ])),

      // Weekly sleep / feeding / diaper summary.
      section(gate(
        'weekly_stats',
        tr('premiumgate_weekly_title', 'Həftəlik inkişaf icmalı'),
        tr('premiumgate_weekly_sub', 'Yuxu, qidalanma və bez statistikası — körpənizin həftəlik analizi Premium-da'),
        const QuickStatsWidget(),
      )),

      // Growth: add weight, height and head circumference; WHO curves.
      section(gate(
        'growth',
        tr('premiumgate_growth_title', 'Boy-çəki artım əyriləri'),
        tr('premiumgate_growth_sub', 'ÜST standartları ilə müqayisəli inkişaf qrafikləri Premium-da'),
        const GrowthTrackerWidget(key: ValueKey('mommy-growth')),
      )),

      // Teething tracker.
      section(gate(
        'teething',
        tr('premiumgate_teething_title', 'Diş çıxarma izləyicisi'),
        tr('premiumgate_teething_sub', 'Hər dişin vaxtı, simptomlar və rahatlatma bələdçisi Premium-da'),
        TeethingWidget(onOpen: () => _navigateTool('teething')),
        blur: 'sm',
      )),

      // Anacan Aptek: the age-based offer as the compact product rail; without an offer, the commerce slot (store banner).
      if (aptekOffer != null)
        section(MommyAptekRail(offer: aptekOffer, onOpen: _navigate))
      else if (slots.has(MommySlot.aptekHome))
        slots.slot(context, MommySlot.aptekHome, slotArgs),

      // İnkişaf mərhələləri: milestone strip + progress
      if (all.isNotEmpty)
        section(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          MommySectionHead(
            title: tr('dashboard_inkisaf_merheleleri_d6d887', 'İnkişaf mərhələləri'),
            subtitle: '${developmentAgeLabel(tipMonths)} · $achievedCount/${all.length}',
            subtitleSize: 12,
            subtitleColor: V4.soft2,
          ),
          const SizedBox(height: 8),
          V4Card(
            radius: 24,
            padding: const EdgeInsets.only(top: 14, bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SingleChildScrollView(
                key: const ValueKey('milestone-rail'),
                controller: _rail,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (var i = 0; i < all.length; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    MommyMilestoneTile(
                      key: ValueKey('milestone-${all[i].id}'),
                      id: all[i].id,
                      emoji: all[i].emoji,
                      label: all[i].label,
                      done: achieved[i],
                      onTap: () => onMilestone(all[i].id),
                    ),
                  ],
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: V4Progress(value: all.isEmpty ? 0 : achievedCount / all.length, height: 6),
              ),
              const DevelopmentTipsWidget(embedded: true),
            ]),
          ),
        ])),

      // Wonder weeks: hidden after week 75 (the last one ends).
      if (weeks <= 75) section(BabyCrisisWidget(babyAgeWeeks: weeks, babyName: selected.name)),

      slots.slot(context, MommySlot.partnerHome, slotArgs),
      if (env.isAdmin || language == 'az') slots.slot(context, MommySlot.booksCarousel, slotArgs),

    ]);
  }
}
