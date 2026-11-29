// Ported from: src/components/Dashboard.tsx (MommyDashboard, getBabyFunFacts / getBabyDailyFunFact are unused there)
//
// The mommy stage body of the shared home (inside `.a-shell`, below stories / banners / recap). Order of the
// blocks, conditions and spacing follow the TSX one to one; blocks owned by other features come from
// [MommyHomeSlots]. Navigation defaults to the shell (`openScreen` / `openToolId`).
//
// Sakit design test (branch design/sakit-ana): the body renders inside a [SakitScope] with the Sakit mockup's
// mint hero card, illustrated "Anaya Mesaj" card and white radius-22 cards; texts, order and data are unchanged.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/i18n/language_controller.dart';
import '../../core/i18n/tr.dart';
import '../../core/offline/outbox_copy.dart';
import '../../design/design.dart';
import '../../design/sakit/sakit.dart';
import '../../shell/nav/ids.dart' show isCakesAvailable;
import '../../shell/nav/shell_controller.dart';
import '../../state/persisted_store.dart';
import '../baby/data/baby_repository.dart';
import '../baby/hooks/baby_services.dart';
import '../baby/hooks/use_baby_insight.dart';
import '../baby/hooks/use_baby_logs.dart';
import '../baby/hooks/use_baby_records.dart';
import '../baby/hooks/use_children.dart';
import '../baby/hooks/use_content_queries.dart';
import '../recovery/recovery_home_card.dart';
import 'mommy_home_slots.dart';
import 'period/mommy_period_banner.dart';
import 'widgets/baby_crisis_widget.dart';
import 'widgets/care_trackers.dart';
import 'widgets/development_tips_widget.dart';
import 'widgets/growth_tracker_widget.dart';
import 'widgets/mommy_hero_baby.dart';
import 'widgets/mommy_ui.dart';
import 'widgets/prematurity_backfill_card.dart';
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
  const MommyDashboard({super.key, this.onNavigate, this.onNavigateToTool});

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
  final _logTodayKey = GlobalKey(debugLabel: 'mommy-log-today');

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
    final env = ref.watch(mommyHomeEnvProvider);
    final disabled = ref.watch(mommyDisabledToolsProvider);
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
          if (_rail.hasClients) _rail.jumpTo((first * 70.0).clamp(0, _rail.position.maxScrollExtent));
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

    final headline = tr('mommy_hero_headline', '{days} gündür {name} həyatınızdadır').replaceFirst('{days}', '${age.dayNumber}');
    final nameAt = headline.indexOf('{name}');
    final heroBefore = nameAt < 0 ? headline : headline.substring(0, nameAt);
    final heroAfter = nameAt < 0 ? '' : headline.substring(nameAt + 6);
    final heroArt = mommyHeroBabyArt(selected.birthDate.isEmpty ? null : age.months);
    final p = SakitPalette.of(context);
    // `.mommy .hero .ey` (11.5px / 900, .08em, mint ink); the correction line uses the muted colour.
    final eyebrow = SakitText.eyebrow(p.mommyInk);
    final eyebrowStrong = eyebrow;
    final eyebrowMuted = SakitText.eyebrow(p.fg2);

    Widget section(Widget child) => Padding(padding: const EdgeInsets.only(top: 22), child: child);
    Widget gate(String feature, String title, String subtitle, Widget child, {String? blur}) =>
        slots.gate(context, PremiumGateArgs(feature: feature, title: title, subtitle: subtitle, blur: blur, child: child));

    final weeks = (age.days / 7).floor();

    return SakitScope(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Hero: `.mommy .hero` mint card (radius 28, padding 18/18/16) with the age-group baby illustration on the end side
      // (the orange baby mascot while the birth date is unknown).
      AFadeIn(
        child: Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Container(
            key: const ValueKey('mommy-hero'),
            clipBehavior: Clip.antiAlias,
            constraints: BoxConstraints(minHeight: heroArt == 'm_orange_baby' ? 150 : 172),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: LinearGradient(
                begin: const Alignment(-0.34, -1),
                end: const Alignment(0.34, 1),
                colors: p.heroGradient,
                stops: const [0, 0.55, 1],
              ),
              // `0 8px 24px rgba(55,190,156,.12)`
              boxShadow: p.dark ? const [] : const [BoxShadow(color: Color(0x1F37BE9C), offset: Offset(0, 8), blurRadius: 20.2)],
            ),
            child: Stack(children: [
              if (heroArt == 'm_orange_baby')
                const PositionedDirectional(end: -4, top: 8, child: SakitArt('m_orange_baby', size: 142))
              else
                // Age-group baby, bottom end, contain-fit inside the column the headline leaves free (end 132).
                PositionedDirectional(
                  end: 10,
                  bottom: 8,
                  child: Image.asset(
                    SakitArt.path(heroArt),
                    key: ValueKey('mommy-hero-baby-$heroArt'),
                    width: 118,
                    height: 156,
                    fit: BoxFit.contain,
                    alignment: AlignmentDirectional.bottomEnd,
                    filterQuality: FilterQuality.medium,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => const SizedBox(width: 118, height: 156),
                  ),
                ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 18, 132, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(upper(tr('mommy_hero_day_label', 'Gün')), style: eyebrow),
                    const SizedBox(width: 5),
                    Text('${age.dayNumber}', style: eyebrowStrong),
                    const SizedBox(width: 5),
                    Flexible(child: Text(upper('· ${selected.name}'), style: eyebrow, overflow: TextOverflow.ellipsis)),
                  ]),
                  const SizedBox(height: 8),
                  Text.rich(
                    key: const ValueKey('mommy-hero-headline'),
                    TextSpan(children: [
                      TextSpan(text: heroBefore),
                      // `.hero h4 em { color: var(--pri); font-style: italic }`
                      TextSpan(text: selected.name, style: const TextStyle(fontStyle: FontStyle.italic, color: SakitPalette.pri)),
                      TextSpan(text: heroAfter),
                    ]),
                    style: TextStyle(fontSize: 23, height: 1.18, fontWeight: FontWeight.w900, letterSpacing: -0.5, color: p.fg),
                  ),
                  if (age.correctionApplied)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Wrap(spacing: 6, runSpacing: 2, children: [
                        Text(upper('${tr('preemie_corrected_label', 'Korreksiya olunmuş yaş')}:'), style: eyebrowMuted),
                        Text(upper(age.correctedDisplayText), style: eyebrow),
                        if (age.gestationalWeeksAtBirth != null)
                          Text(
                            upper('· ${age.gestationalWeeksAtBirth}${(age.gestationalExtraDays ?? 0) != 0 ? '+${age.gestationalExtraDays}' : ''} '
                                '${tr('preemie_weeks_born', 'həftəlik doğulub')}'),
                            style: eyebrowMuted,
                          ),
                      ]),
                    ),
                ]),
              ),
            ]),
          ),
        ),
      ),

      slots.slot(context, MommySlot.illnessActive, slotArgs),
      PrematurityBackfillCard(child: selected, onSaved: () => ref.read(childrenActionsProvider).refetch()),
      slots.slot(context, MommySlot.weaningHome, slotArgs),

      if (!disabled.contains('preemie-hub') && age.isPremature && months < 36)
        section(PressScale(
          scale: 0.98,
          onTap: () => _navigateTool('preemie-hub'),
          child: AFadeIn(
            child: SakitCard(
              child: Row(children: [
                SakitIconChip(art: 'm_red_heart', tint: p.priSoft, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('preemie_dash_entry_title', 'Preemie Bələdçisi'), style: SakitText.rowTitle(p)),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(tr('preemie_dash_entry_sub', 'NICU, kenquru qayğısı, qidalanma və korreksiya olunmuş yaş'), style: SakitText.rowSub(p)),
                    ),
                  ]),
                ),
                const SizedBox(width: 12),
                AIcon(AIcons.chevronRight, size: 18, color: p.dark ? p.muted : const Color(0xFFCDBFB3), mirrorInRtl: true),
              ]),
            ),
          ),
        )),

      if (dailyInfo != null) section(_TodayInfo(info: dailyInfo, contentDay: contentDay, age: age, months: months, remainingDays: remainingDays)),
      if (mommyMessage != null)
        section(_MommyMessage(
          message: '${mommyMessage['message'] ?? ''}',
          contentDay: contentDay,
          onLogToday: () {
            final c = _logTodayKey.currentContext;
            if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 400), curve: ACurves.cssEase);
          },
        )),

      MommyPeriodBanner(onOpen: () => _navigate('mommy-period')),
      slots.slot(context, MommySlot.upcomingAppointments, slotArgs),
      RecoveryHomeCard(onOpen: () => _navigate('recovery')),
      slots.slot(context, MommySlot.illnessEntry, slotArgs),
      slots.slot(context, MommySlot.parentingHome, slotArgs),
      if (env.isAdmin || language == 'az') slots.slot(context, MommySlot.booksCarousel, slotArgs),

      section(Column(key: _logTodayKey, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ASectionHead(
          title: tr('mommy_log_today_title', 'Bu günü qeyd et'),
          link: ASectionLinkText(tr('mommy_log_today_hint', 'Toxun və əlavə et')),
        ),
        slots.slot(context, MommySlot.waterWidget, slotArgs),
      ])),

      gate(
        'baby_care_tracking',
        tr('premiumgate_babycare_title', 'Qulluq izləmə alətləri'),
        tr('premiumgate_babycare_sub', 'Yuxu, qidalanma və bez dəyişmə qeydləri Premium-da'),
        MommyCareTrackers(
          baby: CareBaby(ageInMonths: months),
          insight: insight,
          slotArgs: slotArgs,
          onNavigate: _navigate,
          onNavigateToTool: _navigateTool,
        ),
      ),

      gate(
        'weekly_stats',
        tr('premiumgate_weekly_title', 'Həftəlik inkişaf icmalı'),
        tr('premiumgate_weekly_sub', 'Yuxu, qidalanma və bez statistikası — körpənizin həftəlik analizi Premium-da'),
        const QuickStatsWidget(),
      ),

      section(gate(
        'teething',
        tr('premiumgate_teething_title', 'Diş çıxarma izləyicisi'),
        tr('premiumgate_teething_sub', 'Hər dişin vaxtı, simptomlar və rahatlatma bələdçisi Premium-da'),
        TeethingWidget(onOpen: () => _navigateTool('teething')),
        blur: 'sm',
      )),

      section(gate(
        'growth',
        tr('premiumgate_growth_title', 'Boy-çəki artım əyriləri'),
        tr('premiumgate_growth_sub', 'ÜST standartları ilə müqayisəli inkişaf qrafikləri Premium-da'),
        const GrowthTrackerWidget(),
      )),

      slots.slot(context, MommySlot.aptekHome, slotArgs),
      slots.slot(context, MommySlot.partnerHome, slotArgs),

      if (!disabled.contains('cakes') && isCakesAvailable(env.countryCode, language) && months < 12)
        section(PressScale(
          scale: 0.98,
          onTap: () => _navigateTool('cakes'),
          // `.eyc` on `--sun`: eyebrow title, bold line, the cake art cropped at the bottom end corner.
          child: AFadeIn(
            child: SakitCard(
              key: const ValueKey('mommy-cakes'),
              color: p.sun,
              shadow: const [],
              clip: true,
              padding: EdgeInsets.zero,
              child: Stack(children: [
                const PositionedDirectional(end: -4, bottom: -8, child: SakitArt('i_cake', size: 90)),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 78),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 96, 14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(upper(tr('dashboard_xususi_tortlar_ba1400', 'Xüsusi Tortlar')), style: SakitText.eyebrow(p.sunInk)),
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                          months > 0
                              ? tr('dashboard_order_monthly_cake', '{n}-ci aylıq tortunu sifariş ver!').replaceFirst('{n}', '${months + 1}')
                              : tr('dashboard_korpeniz_ucun_milestone_tortla_3bcbc1', 'Körpəniz üçün milestone tortları'),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, height: 1.3, color: p.fg),
                        ),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        )),

      // Development: milestones rail + one tip
      section(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ASectionHead(
          title: tr('dashboard_inkisaf_merheleleri_d6d887', 'İnkişaf mərhələləri'),
          link: ASectionLinkText('${achieved.where((a) => a).length}/${all.length}'),
        ),
        AFadeIn(
          child: SakitCard(
            padding: const EdgeInsets.only(top: 14, bottom: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SingleChildScrollView(
                key: const ValueKey('milestone-rail'),
                controller: _rail,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 2),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (var i = 0; i < all.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    _MilestoneChip(
                      key: ValueKey('milestone-${all[i].id}'),
                      emoji: all[i].emoji,
                      label: all[i].label,
                      on: achieved[i],
                      onTap: () => onMilestone(all[i].id),
                    ),
                  ],
                ]),
              ),
              const DevelopmentTipsWidget(embedded: true),
            ]),
          ),
        ),
      ])),

      // Baby crisis calendar: hidden after week 75 (last crisis ends)
      if (weeks <= 75) section(BabyCrisisWidget(babyAgeWeeks: weeks, babyName: selected.name)),
    ]));
  }
}

class _TodayInfo extends StatelessWidget {
  const _TodayInfo({required this.info, required this.contentDay, required this.age, required this.months, required this.remainingDays});
  final Map<String, dynamic> info;
  final int contentDay;
  final ChildAge age;
  final int months;
  final int remainingDays;

  @override
  Widget build(BuildContext context) {
    final lines = '${info['info'] ?? ''}'.split('\n').where((l) => l.trim().isNotEmpty).map((l) => l.trim()).toList();
    final meta = StringBuffer('${tr('mommy_hero_day_label', 'Gün')} $contentDay');
    if (age.correctionApplied) meta.write(' (${tr('preemie_corrected_short', 'korreksiya')})');
    meta.write(' · ');
    meta.write(age.days == 0
        ? tr('pregnancy_utils_first_day', '1-ci gün')
        : '$months ${tr('mommy_meta_months', 'ay')}, $remainingDays ${tr('mommy_meta_days', 'gün')}');
    final p = SakitPalette.of(context);
    // `.msg`: white card; mint eyebrow + `.pl` pill, muted meta, 13.5px body.
    return AFadeIn(
      child: SakitCard(
        key: const ValueKey('today-info'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(upper(tr('dashboard_todays_info', 'Bu günün məlumatları')), style: SakitText.eyebrow(p.mommyInk))),
            const SizedBox(width: 10),
            SakitPill(text: upper(tr('dashboard_daily_badge', 'Gündəlik')), background: p.mommyL, color: p.mommyInk),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(meta.toString(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.muted, height: 1.4)),
          ),
          for (var i = 0; i < lines.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(lines[i], style: SakitText.body(p)),
            ),
        ]),
      ),
    );
  }
}

/// "Anaya Mesaj": the day badge becomes the section head; the message sits top-start on the `c_mommy`
/// illustration card (`.check`, radius 26, art pinned to the bottom at full width) and the coral `.cta` pill
/// ("Bu günü qeyd et", scrolls to the log section) overlaps its bottom edge by 24px.
class _MommyMessage extends StatelessWidget {
  const _MommyMessage({required this.message, required this.contentDay, required this.onLogToday});
  final String message;
  final int contentDay;
  final VoidCallback onLogToday;

  /// Sky colour at the top of `c_mommy.jpg` (fills the card above the art when the message is long).
  static const Color _sky = Color(0xFFD7F5EA);

  @override
  Widget build(BuildContext context) {
    final p = SakitPalette.of(context);
    final lines = message.split('\n').where((l) => l.trim().isNotEmpty).map((l) => l.trim()).toList();
    // The illustration is light in both themes, so its text keeps the mockup's dark greens.
    const headline = TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: -0.4, height: 1.2, color: Color(0xFF32221B));
    const body = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.4, color: Color(0xFF335C50));
    return AFadeIn(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SakitSectionHead(title: '${tr('mommy_hero_day_label', 'Gün')} $contentDay · ${tr('dashboard_message_for_mom', 'Anaya Mesaj')}'),
        Stack(clipBehavior: Clip.none, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 32),
            child: Container(
              key: const ValueKey('mommy-message'),
              clipBehavior: Clip.antiAlias,
              constraints: const BoxConstraints(minHeight: 262),
              decoration: BoxDecoration(
                color: _sky,
                borderRadius: BorderRadius.circular(26),
                boxShadow: p.cardShadow,
                image: const DecorationImage(
                  image: AssetImage('assets/design_sakit/c_mommy.jpg'),
                  fit: BoxFit.fitWidth,
                  alignment: Alignment.bottomCenter,
                ),
              ),
              child: Padding(
                // Text over the sky; the bottom 150px stay clear for the mascot and the CTA.
                padding: const EdgeInsetsDirectional.fromSTEB(18, 18, 96, 150),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (var i = 0; i < lines.length; i++)
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
                      child: Text(lines[i], style: i == 0 ? headline : body),
                    ),
                ]),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 56,
            child: PressScale(
              scale: 0.97,
              onTap: onLogToday,
              child: Semantics(
                button: true,
                child: Container(
                  key: const ValueKey('mommy-message-cta'),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: SakitPalette.pri,
                    borderRadius: BorderRadius.circular(999),
                    // `0 10px 22px rgba(255,92,97,.35)`
                    boxShadow: const [BoxShadow(color: Color(0x59FF5C61), offset: Offset(0, 10), blurRadius: 18.2)],
                  ),
                  child: Stack(fit: StackFit.expand, children: [
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 52),
                        child: Text(tr('mommy_log_today_title', 'Bu günü qeyd et'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFFFFFFFF), height: 1.3)),
                      ),
                    ),
                    const PositionedDirectional(
                      end: 22,
                      top: 0,
                      bottom: 0,
                      child: Center(child: AIcon(AIcons.arrowRight, size: 22, strokeWidth: 2.4, color: Color(0xFFFFFFFF), mirrorInRtl: true)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// `.a-dev-ms` (64px column: 38px circle + 2-line label; `.on`: grad-peach + green check).
class _MilestoneChip extends StatelessWidget {
  const _MilestoneChip({super.key, required this.emoji, required this.label, required this.on, required this.onTap});
  final String emoji;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = SakitPalette.of(context);
    return Semantics(
      button: true,
      toggled: on,
      child: PressScale.css(
        scale: 0.9,
        duration: const Duration(milliseconds: 150),
        onTap: onTap,
        child: SizedBox(
          width: 64,
          child: Column(children: [
            Stack(clipBehavior: Clip.none, children: [
              // Sakit: mint tile for achieved (`.box` mint check), sand for open.
              Opacity(
                opacity: on ? 1 : 0.7,
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(13), color: on ? p.mommyL : p.sec),
                  child: Text(emoji, style: const TextStyle(fontSize: 18)),
                ),
              ),
              if (on)
                PositionedDirectional(
                  end: -3,
                  bottom: -3,
                  child: Container(
                    width: 17,
                    height: 17,
                    decoration: BoxDecoration(
                      color: SakitPalette.mommy,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: p.card, width: 1.5),
                    ),
                    child: const Center(child: AIcon(AIcons.check, size: 10, strokeWidth: 3, color: Color(0xFFFFFFFF))),
                  ),
                ),
            ]),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, height: 1.2, fontWeight: on ? FontWeight.w800 : FontWeight.w700, color: on ? p.fg : p.muted),
            ),
          ]),
        ),
      ),
    );
  }
}
