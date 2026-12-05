// Ported from: src/components/OfflineSyncIndicator.tsx
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/language_controller.dart' show appLanguageProvider;
import '../../core/i18n/tr.dart' show tr;
import '../../core/offline/offline_providers.dart' show offlineSyncIndicatorVisibleProvider;
import '../../design/a_icon.dart';
import '../../design/icons.g.dart' show AIcons;
import '../../design/theme.dart';
import '../../design/widgets/a_v4.dart';
import '../../design/widgets/v4.dart';

/// Small, non-blocking "offline, will sync" pill for a signed-in account (z-60, touch passes through).
class OfflineSyncIndicator extends ConsumerWidget {
  const OfflineSyncIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appLanguageProvider); // re-render on language change
    if (!ref.watch(offlineSyncIndicatorVisibleProvider)) return const SizedBox.shrink();
    return OfflineSyncPill(text: tr('netsync_offline_indicator', 'Oflayn · internet gələndə sinxronlanacaq'));
  }
}

/// The pill itself: `pointer-events-none fixed inset-x-0 z-[60] flex justify-center px-4`,
/// `top: calc(env(safe-area-inset-top) + 6px)`.
class OfflineSyncPill extends StatelessWidget {
  const OfflineSyncPill({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = AnacanTokens.of(context);
    final a = tokens.a;
    final top = MediaQuery.viewPaddingOf(context).top + 6;
    // v4 status pill: white, radius 999, card shadow, coral icon, 12px w600 ink.
    final pill = Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(9999), boxShadow: V4.cardShadow),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AIcon(AIcons.cloudOff, size: 14, strokeWidth: 1.8, color: a.coralText),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AV4
                  .text(12, weight: FontWeight.w600, height: 1.25, color: a.ink)
                  .copyWith(decoration: TextDecoration.none),
            ),
          ),
        ],
      ),
    );
    return Positioned(
      top: top,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Center(child: pill),
          ),
        ),
      ),
    );
  }
}
