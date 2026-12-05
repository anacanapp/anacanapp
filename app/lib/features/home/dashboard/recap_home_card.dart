// Ported from: src/components/recap/RecapEntry.tsx (RecapHomeCard), src/hooks/useRecap.ts (availability only),
//              src/lib/recap/copy.ts (recap_home_* copy, fillRecap)
//
// The Recap screen itself is not ported here: the card opens ScreenId `recap` through the shell.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cache/cache.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../data/home_repository.dart';
import '../home_inputs.dart';

const int recapYear = 2026;

/// The year whose recap is available for this person (`useRecap().recap?.year`), else null. Uses its own key
/// (`['anacan-recap-home', uid, year]`) until the recap feature exposes `useRecap`.
final recapHomeYearQuery = queryProvider<int?>((ref) {
  final uid = ref.watch(homeUserIdProvider);
  return QueryOptions<int?>(
    queryKey: ['anacan-recap-home', uid, recapYear],
    enabled: uid != null,
    staleTime: const Duration(minutes: 10),
    retry: retryTimes(1),
    queryFn: (_) async {
      final data = await ref.read(homeRepositoryProvider).recap(recapYear);
      if (data is Map && data['available'] == true) {
        final y = data['year'];
        return y is num ? y.toInt() : recapYear;
      }
      return null;
    },
  );
});

/// Dashboard: "Your 2026 is ready ✨" — only while the server says the recap is available.
class RecapHomeCard extends ConsumerWidget {
  const RecapHomeCard({super.key, this.onOpen, this.year});
  final VoidCallback? onOpen;

  /// Overrides the query (tests, previews).
  final int? year;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final y = year ?? ref.watch(recapHomeYearQuery).data;
    if (y == null || onOpen == null) return const SizedBox.shrink();
    String fill(String s) => s.replaceAll('{year}', '$y');
    final a = context.a;
    final dark = AV4.dark(context);
    // v4 hero card: 150deg white → #FFE6E6 → #F9C4C7 (flat surface in dark), radius 28, coral pill CTA.
    return Padding(
      key: const ValueKey('recap-home-card'),
      padding: const EdgeInsets.only(top: 22),
      child: GestureDetector(
        onTap: onOpen,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            color: dark ? a.surface : null,
            gradient: dark ? null : V4.heroGradient,
            boxShadow: V4.heroShadow,
          ),
          child: Stack(
            children: [
              PositionedDirectional(
                end: 14,
                bottom: 6,
                child: Text(
                  '$y',
                  style: AV4.text(64, weight: FontWeight.w700, height: 1, ls: -0.02, color: a.coral.withValues(alpha: 0.12)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AIcon(AIcons.sparkles, size: 14, color: a.coralText),
                        const SizedBox(width: 6),
                        Text(
                          'ANACAN RECAP $y',
                          style: AV4.text(11, weight: FontWeight.w600, ls: 0.06, color: a.coralText),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      fill(tr('recap_home_title', 'Sənin {year}-n hazırdır ✨')),
                      style: AV4.text(20, height: 1.25, weight: FontWeight.w600, ls: -0.01, color: a.ink),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr('recap_home_text', 'Bu ilin ən gözəl anları bir videoda. İzlə və paylaş.'),
                      style: AV4.text(13, height: 1.4, color: AV4.soft2(context)),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      height: 44,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      decoration: BoxDecoration(color: a.coral, borderRadius: BorderRadius.circular(22)),
                      child: Text(
                        tr('recap_home_cta', 'İzlə'),
                        style: AV4.text(14, weight: FontWeight.w600, color: a.onCoral, height: 1.2),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
