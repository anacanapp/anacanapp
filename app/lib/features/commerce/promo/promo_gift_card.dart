// Flutter addition (Sağlam Ailə offer, 2026-12-23): when a QR gift campaign was bought by a clinic or another partner
// (promo_campaigns.sponsor_name), the granted gift opens as a small coupon card instead of a toast: the Anacan coral
// card with the white Anacan mark and the partner's logo on a white tile, "{sponsor} sizə hədiyyə etdi", the
// duration and one button. Anacan's own campaigns keep the toast.
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show showDialog;

import '../../../design/design.dart';
import '../../settings/copy/feature_copy.dart' as copy show fill;
import '../../settings/ui/settings_ui.dart' show ShadButton, px;
import '../../startup/startup_screen.dart' show kBrandMarkWhiteAsset;

/// Shows the gift card; completes when it closes.
Future<void> showPromoGiftCard(
  BuildContext context, {
  required String sponsor,
  String? logoUrl,
  required String duration,
  required String Function(String key) text,
}) => showDialog<void>(
  context: context,
  barrierColor: const Color(0xCC000000),
  builder: (_) => PromoGiftCard(sponsor: sponsor, logoUrl: logoUrl, duration: duration, text: text),
);

class PromoGiftCard extends StatelessWidget {
  const PromoGiftCard({
    super.key,
    required this.sponsor,
    required this.logoUrl,
    required this.duration,
    required this.text,
  });
  final String sponsor;
  final String? logoUrl;

  /// The localised duration label ("1 il").
  final String duration;
  final String Function(String key) text;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    const white = Color(0xFFFFFCFB);
    final tile = Container(
      key: const ValueKey('promo-gift-sponsor'),
      padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 12, 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [BoxShadow(color: Color(0x2E500A14), offset: Offset(0, 4), blurRadius: 12)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (logoUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Image.network(
                logoUrl!,
                width: 34,
                height: 34,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox(width: 0, height: 34),
              ),
            ),
          if (logoUrl != null) const SizedBox(width: 8),
          Flexible(
            child: Text(
              sponsor,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: px(13, weight: FontWeight.w700, color: const Color(0xFF1C5A80)),
            ),
          ),
        ],
      ),
    );
    return Center(
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        namesRoute: true,
        label: copy.fill(text('gift_from'), {'sponsor': sponsor}),
        child: Container(
          key: const ValueKey('promo-gift-card'),
          constraints: const BoxConstraints(maxWidth: 360),
          margin: const EdgeInsets.symmetric(horizontal: 24),
          decoration: BoxDecoration(
            color: a.surface,
            borderRadius: BorderRadius.circular(28),
            boxShadow: AToastShadows.tailwindLg,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The coupon face: the same coral gradient as the printed card.
              Container(
                padding: const EdgeInsets.fromLTRB(20, 18, 18, 22),
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.topLeft,
                    radius: 1.6,
                    colors: [Color(0xFFF26B6F), Color(0xFFE5484E), Color(0xFFC4262E)],
                    stops: [0, 0.38, 1],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Image.asset(
                            kBrandMarkWhiteAsset,
                            height: 22,
                            errorBuilder: (_, _, _) => const SizedBox(height: 22),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Anacan',
                            style: px(17, weight: FontWeight.w800, color: white),
                          ),
                        ),
                        const Spacer(),
                        Flexible(child: tile),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Text(
                      copy.fill(text('gift_from'), {'sponsor': sponsor}).toUpperCase(),
                      style: px(11, weight: FontWeight.w700, color: const Color(0xFFFFD9D6), ls: 0.12),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      text('gift_title'),
                      style: px(28, weight: FontWeight.w800, color: white, ls: -0.03, height: 1.05),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0x29FFFCFB),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        duration,
                        key: const ValueKey('promo-gift-duration'),
                        style: px(13, weight: FontWeight.w800, color: white),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      copy.fill(text('gift_body'), {'duration': duration}),
                      style: px(14, color: a.inkSoft, height: 1.45),
                    ),
                    const SizedBox(height: 16),
                    ShadButton(
                      key: const ValueKey('promo-gift-ok'),
                      expand: true,
                      pill: true,
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(text('gift_ok')),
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
