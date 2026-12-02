// Ported from: src/components/flow/FlowRemindersCard.tsx
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import 'copy/flow_copy.dart';
import 'data/flow_hooks.dart';
import 'widgets/flow_ui.dart';
import 'widgets/flow_v4.dart';

class FlowRemindersCard extends ConsumerStatefulWidget {
  const FlowRemindersCard({super.key});
  @override
  ConsumerState<FlowRemindersCard> createState() => _FlowRemindersCardState();
}

class _FlowRemindersCardState extends ConsumerState<FlowRemindersCard> {
  bool _showAll = false;
  bool _initFired = false;

  @override
  Widget build(BuildContext context) {
    final q = ref.watch(flowRemindersQuery);
    final reminders = q.data ?? const <Map<String, dynamic>>[];
    final toggling = ref.watch(toggleReminderMutation).isPending;
    ref.watch(initializeFlowRemindersMutation);

    // Default reminders on the first open when there are none.
    if (!q.isLoading && reminders.isEmpty && !_initFired) {
      _initFired = true;
      scheduleMicrotask(() {
        if (mounted) ref.read(initializeFlowRemindersMutation.notifier).mutate(null);
      });
    }
    if (q.isLoading) {
      return const FlowSkeletonCard(bars: [(height: 48, radius: 14), (height: 48, radius: 14)]);
    }
    final shown = _showAll ? reminders : reminders.take(3).toList();
    final enabledCount = reminders.where((r) => r['is_enabled'] == true).length;

    Widget row(Map<String, dynamic> r, {bool last = false}) {
      final type = r['reminder_type'] as String? ?? 'custom';
      final enabled = r['is_enabled'] == true;
      final time = r['time_of_day'] as String?;
      final daysBefore = (r['days_before'] as num?) ?? 0;
      final st = _typeStyle[type] ?? _typeStyle['custom']!;
      // Saved titles keep the language of the day they were created; show the current one.
      final title = type != 'custom' ? feature37Text('reminder_$type') : (r['title'] as String? ?? '');
      final when = [
        time != null && time.length >= 5 ? time.substring(0, 5) : '09:00',
        if (daysBefore > 0) tr('flow_days_before', '{days} gün əvvəl').replaceFirst('{days}', '$daysBefore'),
      ].join(' · ');
      return Container(
        constraints: const BoxConstraints(minHeight: 70),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: FlowColors.divider))),
        child: Row(children: [
          V4IconTile(size: 42, radius: 14, tint: st.$2, ink: st.$3, svg: st.$1, iconSize: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: V4.t(14, weight: FontWeight.w700, height: 1.3)),
              const SizedBox(height: 3),
              Row(children: [
                const V4Svg(FlowIcons.clock, size: 13, color: V4.soft2),
                const SizedBox(width: 5),
                Flexible(child: Text(when, style: V4.t(12, color: V4.soft2, height: 1.3))),
              ]),
            ]),
          ),
          const SizedBox(width: 12),
          FlowSwitch(
            checked: enabled,
            semanticLabel: title,
            onChanged: toggling
                ? null
                : (_) => unawaited(ref.read(toggleReminderMutation.notifier).mutateAsync((id: r['id'] as String, isEnabled: !enabled)).then((_) {}, onError: (Object _) {})),
          ),
        ]),
      );
    }

    return AFadeIn(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Row(children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(tr('flowreminderscard_xatirlatmalar_ddd8e7', 'Xatırlatmalar'), style: V4.t(18, weight: FontWeight.w700, height: 1.3)),
              ),
            ),
            FlowTag('$enabledCount ${tr('flowreminderscard_aktiv_d7a82c', 'aktiv')}', bg: V4.pinkTint, fg: V4.primaryText, height: 28, fontSize: 12, padding: 12, weight: FontWeight.w700),
          ]),
        ),
        Container(
          margin: const EdgeInsets.only(top: 10),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
          child: reminders.isNotEmpty
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var i = 0; i < shown.length; i++) row(shown[i], last: i == shown.length - 1 && reminders.length <= 3),
                  if (reminders.length > 3)
                    Semantics(
                      button: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _showAll = !_showAll),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 52),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(children: [
                            Expanded(
                              child: Text(
                                _showAll
                                    ? tr('flowreminderscard_daha_az_goster_47a81d', 'Daha az göstər')
                                    : tr('flowreminderscard_hamisini_goster_f123bc', 'Hamısını göstər ({count})').replaceFirst('{count}', '${reminders.length}'),
                                style: V4.t(13, weight: FontWeight.w600, color: V4.primaryText, height: 1.3),
                              ),
                            ),
                            AnimatedRotation(
                              turns: _showAll ? 0.25 : 0,
                              duration: const Duration(milliseconds: 150),
                              child: const V4Svg(FlowIcons.chevronRight, size: 15, color: V4.primaryText),
                            ),
                          ]),
                        ),
                      ),
                    ),
                ])
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                  child: Column(children: [
                    const V4Svg(FlowIcons.bell, size: 32, color: V4.faint),
                    const SizedBox(height: 8),
                    Text(tr('flowreminderscard_hec_bir_xatirlatma_yoxdur_dc234b', 'Heç bir xatırlatma yoxdur'), style: V4.t(14, weight: FontWeight.w700, height: 1.3)),
                    const SizedBox(height: 3),
                    Text(tr('flowreminderscard_tenzimlemelerden_xatirlatmalar_389fd8', 'Tənzimləmələrdən xatırlatmalar əlavə edin'),
                        textAlign: TextAlign.center, style: V4.t(12, color: V4.soft2, height: 1.4)),
                  ]),
                ),
        ),
      ]),
    );
  }
}

/// Reminder type icon (svg, tint, ink).
const Map<String, (String, Color, Color)> _typeStyle = {
  'period_start': (FlowIcons.drop, V4.pinkTint, V4.primaryText),
  'period_end': (FlowIcons.check, V4.pinkTint, V4.primaryText),
  'ovulation': (FlowIcons.sparkle, FlowColors.lavTint, V4.lavInk),
  'fertile_start': (FlowIcons.heart, FlowColors.greenTint, V4.greenInk),
  'fertile_end': (FlowIcons.calendar, FlowColors.greenTint, V4.greenInk),
  'pms': (FlowIcons.bolt, FlowColors.amberTint, V4.amberInk),
  'pill': (FlowIcons.pill, FlowColors.amberTint, V4.amberInk),
  'custom': (FlowIcons.bell, V4.blueTint, V4.blueInk),
};
