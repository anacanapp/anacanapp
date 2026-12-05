// Ported from: src/components/MedicalDisclaimer.tsx, src/hooks/useEmergencyNumber.ts
//
// Reusable medical disclaimer (Google Play Health Content policy). Variants: banner (default), compact, inline,
// anacan (`.a-disclaimer`). Tailwind amber literals for banner/compact.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth.dart';
import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import '../../domain/health/emergency.dart';
import '../../state/state.dart' show userStoreProvider;

enum MedicalDisclaimerVariant { banner, compact, inline, anacan }

/// `useEmergencyNumber()`: profile country, else the stored country.
final emergencyNumberProvider = Provider<String>((ref) {
  final profileCountry = ref.watch(authProfileProvider)?.countryCode;
  final stored = ref.watch(userStoreProvider.select((s) => s.countryCode));
  return getEmergencyNumber((profileCountry?.isNotEmpty ?? false) ? profileCountry : stored);
});

class MedicalDisclaimer extends ConsumerWidget {
  const MedicalDisclaimer({super.key, this.variant = MedicalDisclaimerVariant.banner});
  final MedicalDisclaimerVariant variant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = fillEmergencyNumber(
      tr('medical_disclaimer_full', tr('medical_disclaimer_text', 'Bu məlumat yalnız maarifləndirmə məqsədi daşıyır və tibbi məsləhət, diaqnoz və ya müalicə əvəzi DEYİL. Hər hansı tibbi qərar verməzdən əvvəl mütləq həkiminizə və ya ixtisaslı tibb işçisinə müraciət edin. Təcili hallarda {emergency} nömrəsinə zəng edin.')),
      ref.watch(emergencyNumberProvider),
    );
    final dark = context.tokens.isDark;
    final a = context.a;
    switch (variant) {
      case MedicalDisclaimerVariant.anacan:
        return Container(
          margin: const EdgeInsets.only(top: 24),
          // v4 info row: radius 24, rgba(255,255,255,.7), 16px icon, 12px #6B5A56 copy.
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: AV4.translucent(context), borderRadius: BorderRadius.circular(24)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Padding(padding: const EdgeInsets.only(top: 1), child: AIcon(AIcons.stethoscope, size: 16, color: a.coralText)),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: AV4.text(12, weight: FontWeight.w500, color: AV4.soft2(context), height: 1.5))),
          ]),
        );
      case MedicalDisclaimerVariant.inline:
        return Text('⚕️ $text', style: AV4.text(12, color: AV4.soft2(context), height: 1.55));
      case MedicalDisclaimerVariant.compact:
      case MedicalDisclaimerVariant.banner:
        final compact = variant == MedicalDisclaimerVariant.compact;
        // v4 amber tint (#FFF0DC / #9A5A00) without a border; theme tokens keep dark readable.
        final bg = a.yellow1;
        final icon = a.yellowInk;
        final ink = dark ? a.yellowInk : a.warnInk;
        return Container(
          padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 16, vertical: compact ? 10 : 14),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(compact ? 18 : 24)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Padding(padding: const EdgeInsets.only(top: 1), child: AIcon(AIcons.circleAlert, size: 16, color: icon)),
            SizedBox(width: compact ? 8 : 10),
            Expanded(child: Text(text, style: AV4.text(compact ? 12 : 12.5, weight: FontWeight.w500, color: ink, height: 1.5))),
          ]),
        );
    }
  }
}
