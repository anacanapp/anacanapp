// v4 HamileMain "Anacan Aptek · Doğuşa hazırlıq" compact product rail (artboard "Aptek compact"): 140 px cards
// with a tinted image box, discount badge, two-line name, price (+ struck old price) and a round add button.
// Data: the real Aptek catalogue and the pregnancy offer rule (`homeOfferContext('bump')` = newborn), exactly
// what AptekHomeCard offers on this page; the server cart. Nothing is shown when the store is unavailable.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../domain/aptek/aptek_offers.dart' show homeOfferContext, offerProducts;
import '../../commerce/aptek/aptek_data.dart';
import '../../commerce/aptek/aptek_entry.dart' show openAptekScreen;
import '../../commerce/common/commerce_ui.dart' show CommerceImage;
import 'bump_v4.dart';

/// The offered products for the bump home, or [] (store hidden, placement off, nothing matches).
List<AptekProduct> bumpAptekOffer(WidgetRef ref) {
  final availability = ref.watch(aptekAvailableProvider);
  if (!availability.available) return const [];
  final products = ref.watch(aptekProductsQuery).data ?? const <AptekProduct>[];
  final ctx = homeOfferContext('bump', null);
  final placements = availability.config?.placements;
  if (products.isEmpty || ctx == null || placements?['home'] == false) return const [];
  return offerProducts<AptekProduct>(ctx, products, placements);
}

class BumpAptekRail extends ConsumerWidget {
  const BumpAptekRail({super.key, required this.products, this.onOpen});
  final List<AptekProduct> products;

  /// Opens an Aptek screen (`aptek`, `aptek/p:ID`); default: the shell's push intent.
  final void Function(String screen)? onOpen;

  static const _tints = [V4.blueTint, V4.greenTint, V4.amberTint, V4.pinkTint, V4.lavTint];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(aptekCartProvider);
    void open(String screen) => onOpen != null ? onOpen!(screen) : openAptekScreen(ref, screen);
    void setQty(AptekProduct p, int n) {
      final wasEmpty = cart.quantityOf(p.id) == 0;
      final toast = _toast(context);
      unawaited(cart.setQuantity(p.id, n).catchError((Object _) => toast?.error(ap('err_generic'))));
      if (wasEmpty && n > 0) toast?.success(ap('added'), duration: const Duration(milliseconds: 1500));
    }

    return Column(
      key: const ValueKey('bump-aptek'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        BumpSectionHeader(
          title: ap('title'),
          subtitle: ap('offer_newborn_t'),
          link: ap('filter_all'),
          linkKey: const ValueKey('bump-aptek-all'),
          onLink: () => open('aptek'),
        ),
        BumpBleed(
          height: 187 + 18,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
            itemCount: products.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final p = products[i];
              final qty = cart.quantityOf(p.id);
              return _ProductCard(
                product: p,
                tint: _tints[i % _tints.length],
                added: qty > 0,
                onOpen: () => open('aptek/p:${p.id}'),
                onAdd: () => setQty(p, qty > 0 ? 0 : 1),
              );
            },
          ),
        ),
      ],
    );
  }
}

AToastController? _toast(BuildContext context) {
  try {
    return AToastHost.of(context);
  } catch (_) {
    return null;
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.tint, required this.added, required this.onOpen, required this.onAdd});
  final AptekProduct product;
  final Color tint;
  final bool added;
  final VoidCallback onOpen, onAdd;

  @override
  Widget build(BuildContext context) {
    final off = discountPct(product);
    return Container(
      key: ValueKey('bump-aptek-${product.id}'),
      width: 140,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      decoration: BoxDecoration(color: V4.surface, borderRadius: BorderRadius.circular(22), boxShadow: V4.cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          label: product.name,
          child: GestureDetector(
            onTap: onOpen,
            child: Container(
              height: 82,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(16)),
              child: Stack(children: [
                if (product.images.isNotEmpty)
                  Positioned.fill(
                    child: Padding(padding: const EdgeInsets.all(8), child: CommerceImage(product.images.first, fit: BoxFit.contain)),
                  )
                else
                  const Center(
                    child: V4Svg(
                      '<path d="M6 2 3 6v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4zM3 6h18M16 10a4 4 0 0 1-8 0"/>',
                      size: 30,
                      color: V4.deep,
                      strokeWidth: 1.8,
                    ),
                  ),
                if (off > 0)
                  PositionedDirectional(
                    start: 6,
                    top: 6,
                    child: Container(
                      height: 22,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: V4.primary, borderRadius: BorderRadius.circular(11)),
                      child: Text('−$off%', style: V4.t(11, weight: FontWeight.w700, color: V4.onPrimary, height: 1)),
                    ),
                  ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: SizedBox(
              height: 31,
              child: Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: V4.t(12, weight: FontWeight.w500, height: 1.3)),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(formatAzn(product.price), maxLines: 1, style: V4.t(14, weight: FontWeight.w700, height: 1.25)),
                if (off > 0 && product.originalPrice != null)
                  Text(
                    formatAzn(product.originalPrice!),
                    maxLines: 1,
                    style: V4.t(10, color: V4.soft, height: 1.2).copyWith(decoration: TextDecoration.lineThrough, decorationColor: V4.soft),
                  ),
              ]),
            ),
            Semantics(
              button: true,
              label: '${ap('add_to_cart')}: ${product.name}',
              child: GestureDetector(
                key: ValueKey('bump-aptek-add-${product.id}'),
                onTap: () {
                  unawaited(HapticFeedback.lightImpact());
                  onAdd();
                },
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: added ? V4.green2 : V4.primary, shape: BoxShape.circle),
                  child: V4Svg(added ? bumpCheck : bumpPlus, size: 16, color: V4.onPrimary, strokeWidth: 1.8),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
