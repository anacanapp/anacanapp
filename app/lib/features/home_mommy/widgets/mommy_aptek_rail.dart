// v4 look: design artboard `Main` ("Anacan Aptek" compact product rail: 140px cards, tinted 82px image box, name,
//          price, QayğıCash line and a round coral add button).
//
// Data is the real Aptek catalogue: the same age-based offer the commerce AptekHomeCard shows (formula is never
// offered). When there is no offer for this baby the host falls back to the commerce slot (store banner).
import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/language_controller.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../domain/aptek/aptek_offers.dart';
import '../../commerce/aptek/aptek_data.dart';
import '../../commerce/common/commerce_ui.dart' show CommerceImage;
import '../../commerce/qaygicash/qaygicash.dart' show earnPreview, formatQc, rateOf, toMinor;
import '../../commerce/qaygicash/qaygicash_copy.dart' show qf;
import '../../commerce/qaygicash/qaygicash_hooks.dart' show qcWalletProvider;
import 'mommy_v4.dart';

const _file = 'mommy_aptek_rail.dart';

/// One product of the home rail.
class MommyAptekItem {
  const MommyAptekItem({required this.id, required this.name, required this.price, this.image, this.cash});
  final String id;
  final String name;

  /// Formatted price ("9,80 ₼").
  final String price;
  final String? image;

  /// Formatted QayğıCash earn line ("+0,09 ₼ bonus"); null when the product earns nothing.
  final String? cash;
}

/// The age-based Aptek offer of the mommy home; null when the store is unavailable or has no offer.
class MommyAptekOffer {
  const MommyAptekOffer({required this.subtitle, required this.items, required this.qtyOf, required this.setQty});
  final String subtitle;
  final List<MommyAptekItem> items;
  final int Function(String id) qtyOf;
  final Future<void> Function(String id, int n) setQty;
}

final mommyAptekOfferProvider = Provider.autoDispose.family<MommyAptekOffer?, num?>((ref, babyMonths) {
  final availability = ref.watch(aptekAvailableProvider);
  if (!availability.available) return null;
  final products = ref.watch(aptekProductsQuery).data ?? const <AptekProduct>[];
  if (products.isEmpty) return null;
  final config = availability.config;
  final ctx = homeOfferContext('mommy', babyMonths);
  if (ctx == null || config?.placements['home'] == false) return null;
  final list = offerProducts<AptekProduct>(ctx, products, config?.placements, babyMonths);
  if (list.isEmpty) return null;
  final cart = ref.watch(aptekCartProvider);
  final wallet = ref.watch(qcWalletProvider).wallet;
  final language = ref.watch(appLanguageProvider);
  final rate = rateOf(wallet, 'own_shop');
  String? cashOf(AptekProduct p) {
    if (!p.cashbackOwn || wallet == null || rate == 0) return null;
    final amount = earnPreview(toMinor(p.price), rate);
    return amount > 0 ? qf('qc_line_bonus', {'amount': formatQc(amount, language)}) : null;
  }

  return MommyAptekOffer(
    subtitle: ap('offer_${ctx}_t'),
    items: [
      for (final p in list)
        MommyAptekItem(id: p.id, name: p.name, price: formatAzn(p.price), image: p.images.isEmpty ? null : p.images.first, cash: cashOf(p)),
    ],
    qtyOf: cart.quantityOf,
    setQty: (id, n) => cart.setQuantity(id, n),
  );
});

/// "Anacan Aptek" head + horizontal product rail.
class MommyAptekRail extends StatelessWidget {
  const MommyAptekRail({super.key, required this.offer, required this.onOpen});
  final MommyAptekOffer offer;

  /// Opens an Aptek screen (`aptek`, `aptek/p:ID`).
  final void Function(String screen) onOpen;

  static const _tints = [V4.coralTint, V4.amberTint, V4.lavTint, V4.greenTint];

  @override
  Widget build(BuildContext context) {
    void setQty(String id, int n) {
      final wasEmpty = offer.qtyOf(id) == 0;
      final toast = AToastHost.of(context);
      unawaited(offer.setQty(id, n).catchError((Object _) {
        toast.show(title: ap('err_generic'), destructive: true);
      }));
      if (wasEmpty && n > 0) toast.show(title: ap('added'));
    }

    return Column(key: const ValueKey('mommy-aptek'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      MommySectionHead(
        title: trInline(_file, 'Anacan Aptek'),
        subtitle: offer.subtitle,
        link: tr('blogscreen_all_filter', 'Hamısı'),
        linkKey: const ValueKey('mommy-aptek-all'),
        onLink: () => onOpen('aptek'),
      ),
      const SizedBox(height: 8),
      MommyBleed(
        // Card: 8 + 82 + 6 + 31 + 6 + 44 + 10 (the rail does not clip, so the card shadow still shows).
        height: 187,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          clipBehavior: Clip.none,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < offer.items.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              _ProductCard(
                item: offer.items[i],
                tint: _tints[i % _tints.length],
                added: offer.qtyOf(offer.items[i].id) > 0,
                onOpen: () => onOpen('aptek/p:${offer.items[i].id}'),
                onToggle: () {
                  final id = offer.items[i].id;
                  setQty(id, offer.qtyOf(id) > 0 ? 0 : 1);
                },
              ),
            ],
          ]),
        ),
      ),
    ]);
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.item, required this.tint, required this.added, required this.onOpen, required this.onToggle});
  final MommyAptekItem item;
  final Color tint;
  final bool added;
  final VoidCallback onOpen;
  final VoidCallback onToggle;

  static const _cup = '<path d="M8 3h8l-1 3H9z"/><path d="M7 6h10v13a2 2 0 0 1-2 2H9a2 2 0 0 1-2-2z"/><path d="M17 9h1.5a1.5 1.5 0 0 1 0 5H17"/>';
  static const _plus = '<path d="M12 5v14M5 12h14"/>';

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 140,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      decoration: BoxDecoration(color: V4.surface, borderRadius: BorderRadius.circular(22), boxShadow: V4.cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          label: item.name,
          excludeSemantics: true,
          child: GestureDetector(
            key: ValueKey('mommy-aptek-open-${item.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: onOpen,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                height: 82,
                clipBehavior: Clip.antiAlias,
                padding: item.image != null ? const EdgeInsets.all(8) : null,
                decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(16)),
                alignment: Alignment.center,
                child: item.image != null
                    ? CommerceImage(item.image!, fit: BoxFit.contain)
                    : const V4Svg(_cup, size: 30, color: V4.deep, strokeWidth: 1.8),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: SizedBox(
                  height: 31,
                  child: Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: V4.t(12, weight: FontWeight.w500, height: 1.3)),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(item.price, maxLines: 1, style: V4.t(14, weight: FontWeight.w700)),
                if (item.cash != null)
                  Text(item.cash!, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(10, weight: FontWeight.w600, color: V4.deep)),
              ]),
            ),
            Semantics(
              button: true,
              toggled: added,
              label: '${ap('add_to_cart')}: ${item.name}',
              excludeSemantics: true,
              child: PressScale.css(
                key: ValueKey('mommy-aptek-add-${item.id}'),
                scale: 0.9,
                onTap: () {
                  HapticFeedback.lightImpact();
                  onToggle();
                },
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: added ? V4.green2 : V4.primary, shape: BoxShape.circle),
                  child: V4Svg(added ? MommyIcons.check : _plus, size: 16, color: V4.onPrimary, strokeWidth: 1.8),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
