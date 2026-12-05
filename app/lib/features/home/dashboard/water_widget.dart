// Ported from: src/components/dashboard/WaterWidget.tsx (both variants), src/styles/anacan-design.css
//              (.a-water-row, .a-water-main, .a-water-count, .a-water-bar, .a-water-add)
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/i18n/app_languages.dart' show appLanguageLocale, normalizeAppLanguage;
import '../../../core/i18n/count_format.dart' show formatIntlNumber;
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../state/user_store.dart';
import '../data/daily_logs.dart';
import '../widgets/home_widgets.dart';

/// Fallback targets for the life stages.
const Map<String, int> waterFallbackTargets = {'bump': 10, 'mommy': 12, 'flow': 8};

enum WaterWidgetVariant { standard, anacan }

String _percent(double fraction, String language) {
  try {
    return NumberFormat.percentPattern(appLanguageLocale(language).replaceAll('-', '_')).format(fraction);
  } catch (_) {
    // intl has no data for Turkmen; Node ICU (React) formats tk as `50 %` with a no-break space.
    final number = formatIntlNumber(language, fraction * 100, maximumFractionDigits: 0);
    return normalizeAppLanguage(language) == 'tk' ? '$number\u00a0%' : '$number%';
  }
}

class WaterWidget extends ConsumerWidget {
  const WaterWidget({super.key, this.variant = WaterWidgetVariant.standard});
  final WaterWidgetVariant variant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(dailyLogsProvider);
    final controller = ref.read(dailyLogsProvider.notifier);
    final glasses = controller.waterToday();
    final stage = ref.watch(userStoreProvider.select((s) => s.lifeStage)) ?? 'flow';
    final language = ref.watch(userStoreProvider.select((s) => s.language));
    final target = waterFallbackTargets[stage] ?? 8;
    final percentage = (glasses / target * 100).clamp(0, 100).toDouble();
    final t = context.a;

    void add() => controller.updateWaterIntake(1);

    if (variant == WaterWidgetVariant.anacan) {
      // Compact one-row tracker: icon, count + thin progress bar, add button.
      return AFadeIn(
        child: ACard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: t.blue1, borderRadius: BorderRadius.circular(14)),
                child: AIcon(AIcons.droplets, size: 20, color: t.blueInk),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(child: Text(tr('common_su_water', 'Su'), style: context.aText.aListTitle)),
                        const SizedBox(width: 8),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: '$glasses/$target'),
                              TextSpan(text: ' ${tr('waterwidget_glass_unit', 'stəkan')} · '),
                              TextSpan(
                                text: _percent(percentage / 100, language),
                                style: TextStyle(fontWeight: FontWeight.w600, color: t.ink),
                              ),
                            ],
                          ),
                          key: const ValueKey('water-count'),
                          softWrap: false,
                          style: AV4.text(12.5, weight: FontWeight.w500, color: AV4.soft2(context), height: 1.5),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Semantics(
                      value: '${glasses.clamp(0, target)}',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          height: 8,
                          color: t.lineStrong.withValues(alpha: 0.6),
                          alignment: AlignmentDirectional.centerStart,
                          child: AnimatedFractionallySizedBox(
                            duration: const Duration(milliseconds: 400),
                            curve: ACurves.cssEase,
                            widthFactor: percentage / 100,
                            heightFactor: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(color: t.blue2, borderRadius: BorderRadius.circular(999)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Semantics(
                button: true,
                label: tr('waterwidget_add_glass', '1 stəkan əlavə et'),
                child: GestureDetector(
                  key: const ValueKey('water-add'),
                  behavior: HitTestBehavior.opaque,
                  onTap: add,
                  child: PressScale(
                    scale: 0.9,
                    child: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: t.coral, shape: BoxShape.circle),
                      child: AIcon(AIcons.plus, size: 18, strokeWidth: 2.4, color: t.onCoral),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Default variant (v4): white card, blue tint, number + coral add button.
    return Container(
      constraints: const BoxConstraints(minHeight: 80),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AIcon(AIcons.droplets, size: 14, color: t.blueInk),
                        const SizedBox(width: 6),
                        Text(tr('common_su_water', 'Su'), style: AV4.text(12, weight: FontWeight.w600, color: t.blueInk)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '$glasses '),
                          TextSpan(text: '/ $target', style: AV4.text(12, weight: FontWeight.w500, color: AV4.soft2(context))),
                        ],
                      ),
                      style: AV4.text(24, weight: FontWeight.w700, ls: -0.02, height: 1, color: t.ink),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: add,
                child: PressScale(
                  scale: 0.9,
                  child: Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: t.coral, shape: BoxShape.circle),
                    child: AIcon(AIcons.plus, size: 16, color: t.onCoral),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 8,
              color: t.blue1,
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: percentage / 100,
                heightFactor: 1,
                child: ColoredBox(color: t.blue2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
