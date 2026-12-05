// v4 artboard `PeriodStat` ("Təqvim və statistika"): the cycle calendar, statistics and reminders of the flow home in
// one pushed screen with three tabs. Everything below the tabs is the existing flow widgets (period calendar, daily
// logger, cycle stats, trend, anomaly insights, mood chart, symptom report, pill + flow reminders) behind the same
// premium gates the flow home used.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import 'cycle_anomaly_banner.dart';
import 'cycle_trend_chart.dart';
import 'flow_cycle_stats.dart';
import 'flow_daily_logger.dart';
import 'flow_mood_chart.dart';
import 'flow_period_calendar.dart';
import 'flow_platform.dart';
import 'flow_reminders_card.dart';
import 'pill_reminder_card.dart';
import 'symptom_pattern_report.dart';
import 'widgets/flow_v4.dart';

enum FlowCycleTab { calendar, stats, reminders }

/// Pushes [FlowCycleScreen] over the shell.
Future<void> openFlowCycleScreen(BuildContext context, {FlowCycleTab tab = FlowCycleTab.calendar, bool expandLogger = false}) {
  return Navigator.of(context, rootNavigator: true).push<void>(PageRouteBuilder<void>(
    settings: const RouteSettings(name: 'flow-cycle'),
    transitionDuration: const Duration(milliseconds: 280),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, _, _) => FlowCycleScreen(initialTab: tab, expandLogger: expandLogger),
    transitionsBuilder: (_, anim, _, child) {
      final t = ACurves.cssEase.transform(anim.value);
      return FadeTransition(opacity: anim, child: Transform.translate(offset: Offset(0, 24 * (1 - t)), child: child));
    },
  ));
}

class FlowCycleScreen extends ConsumerStatefulWidget {
  const FlowCycleScreen({super.key, this.initialTab = FlowCycleTab.calendar, this.expandLogger = false, this.onBack});
  final FlowCycleTab initialTab;

  /// Opens the daily log expanded (the home's mood / symptom "+" buttons).
  final bool expandLogger;
  final VoidCallback? onBack;

  @override
  ConsumerState<FlowCycleScreen> createState() => _FlowCycleScreenState();
}

class _FlowCycleScreenState extends ConsumerState<FlowCycleScreen> {
  late FlowCycleTab _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    final gate = ref.watch(flowPremiumGateProvider);
    final top = MediaQuery.paddingOf(context).top;
    Widget gated(String title, String description, String emoji, String feature, Widget child) =>
        Builder(builder: (ctx) => gate(ctx, title: title, description: description, emoji: emoji, feature: feature, child: child));
    Widget section(Widget child, {double top = 12}) => Padding(padding: EdgeInsets.fromLTRB(20, top, 20, 0), child: child);

    final header = Padding(
      padding: EdgeInsets.fromLTRB(20, top + 11, 20, 0),
      child: Row(children: [
        V4RoundButton(
          semanticLabel: trInline('flow_cycle_screen.dart', 'Geri'),
          onTap: widget.onBack ?? () => Navigator.of(context).maybePop(),
          child: const V4Svg(FlowIcons.arrowLeft, size: 20, strokeWidth: 1.7),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            flowEyebrow(trInline('flow_cycle_screen.dart', 'Dövr izləmə')),
            const SizedBox(height: 2),
            Semantics(
              header: true,
              child: Text(trInline('flow_cycle_screen.dart', 'Təqvim və statistika'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(22, weight: FontWeight.w600, ls: -0.01, height: 1.25)),
            ),
          ]),
        ),
      ]),
    );

    final tabs = section(
      FlowSegmented<FlowCycleTab>(
        label: trInline('flow_cycle_screen.dart', 'Bölmələr'),
        background: const V4Auto(0xBFFFFFFF),
        selBg: V4.primary,
        selFg: V4.onPrimary,
        fg: V4.ink,
        fontSize: 13,
        items: [
          (FlowCycleTab.calendar, trInline('flow_cycle_screen.dart', 'Təqvim')),
          (FlowCycleTab.stats, trInline('flow_cycle_screen.dart', 'Statistika')),
          (FlowCycleTab.reminders, trInline('flow_cycle_screen.dart', 'Xatırlatmalar')),
        ],
        selected: _tab,
        onTap: (t) => setState(() => _tab = t),
      ),
      top: 18,
    );

    final List<Widget> body = switch (_tab) {
      FlowCycleTab.calendar => [
          section(const FlowPeriodCalendar(), top: 16),
          section(
            gated(tr('flowdailylogger_gundelik_qeyd_32e154', 'Gündəlik Qeyd'),
                tr('pgate_flow_logger', 'Əhval, simptom, qanaxma və fertillik qeydləri — proqnozlar bunlarla dəqiqləşir'), '📝', 'flow_daily_logger',
                FlowDailyLogger(compact: !widget.expandLogger)),
          ),
        ],
      FlowCycleTab.stats => [
          section(
            gated(tr('pgate_cycle_stats_title', 'Tsikl statistikası'), tr('pgate_cycle_stats', 'Tsikl tarixçəniz və dəqiqlik göstəriciləri'), '📈',
                'flow_cycle_stats', const FlowCycleStats()),
            top: 16,
          ),
          section(gated(tr('pgate_trend_title', 'Tsikl trendi'), tr('pgate_trend', 'Son tsikllərin müqayisəli trend qrafiki'), '📉', 'flow_trend_chart',
              const CycleTrendChart())),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: CycleAnomalyBanner()),
          section(gated(tr('pgate_mood_chart_title', 'Əhval qrafiki'), tr('pgate_mood_chart', '30 günlük əhval, enerji və ağrı analizi'), '📊',
              'flow_mood_chart', FlowMoodChart(onLog: () => setState(() => _tab = FlowCycleTab.calendar)))),
          section(gated(tr('pgate_symptom_title', 'Simptom analizi'), tr('pgate_symptom', 'Fazalara görə simptom nümunələriniz'), '🧠',
              'flow_symptom_report', const SymptomPatternReport())),
        ],
      FlowCycleTab.reminders => [
          section(
            gated(
              tr('pgate_reminders_title', 'Xatırlatıcılar'),
              tr('pgate_reminders', 'Period, PMS, dərman və su xatırlatıcıları'),
              '🔔',
              'flow_reminders',
              const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [PillReminderCard(), FlowRemindersCard()]),
            ),
            top: 16,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: Text(
              trInline('flow_cycle_screen.dart',
                  'Proqnozlar qeyd etdiyiniz tsikllərə əsaslanır və dəqiq olmaya bilər. Kontrasepsiya üsulu kimi istifadə etməyin.'),
              style: V4.t(12, color: V4.soft2, height: 1.5),
            ),
          ),
        ],
    };

    return V4Screen(
      mid: 280,
      end: 640,
      children: [header, tabs, ...body],
    );
  }
}
