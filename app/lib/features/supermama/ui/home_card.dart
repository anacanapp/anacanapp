// Ported from: src/components/supermama/SupermamaHomeCard.tsx, the SupermamaHomeCard condition of
//              src/components/Dashboard.tsx (bump and mommy only)
//
// Home card (flag home_card): opens the Supermama partner page. Hidden while the flags load or are off.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../state/user_store.dart';
import '../../settings/ui/settings_ui.dart' show px;
import '../data/flags.dart';
import '../supermama_providers.dart';
import 'sm_ui.dart';

class SupermamaHomeCard extends ConsumerWidget {
  const SupermamaHomeCard({super.key, this.onOpen});
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flags = ref.watch(supermamaFlagsProvider);
    final lifeStage = ref.watch(userStoreProvider.select((s) => s.lifeStage));
    if (onOpen == null || !supermamaHomeCardVisible(flags, lifeStage)) return const SizedBox.shrink();
    final t = ref.watch(smTextProvider);
    final a = context.a;
    return Padding(
      key: const ValueKey('supermama-home-card'),
      padding: const EdgeInsets.only(top: 14),
      child: Semantics(
        button: true,
        label: t('home_cta'),
        child: SmCard(
          onTap: onOpen,
          child: Row(children: [
            Container(
              width: 56,
              height: 48,
              // White plate behind the partner logo (`background: #fff` in React) in both themes.
              decoration: BoxDecoration(color: const Color(0xFFFFFFFF), borderRadius: BorderRadius.circular(14)),
              child: Image.asset(kSmLogo, fit: BoxFit.contain),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: SmCol(gap: 2, children: [
                SmBadge(t('partner'), language: t.language),
                Text(t('home_title'), style: px(15, weight: FontWeight.w700, color: a.ink, height: 1.3)),
                SmSmall(t('home_sub')),
              ]),
            ),
            const SizedBox(width: 8),
            AIcon(AIcons.chevronRight, size: 18, color: a.ink),
          ]),
        ),
      ),
    );
  }
}
