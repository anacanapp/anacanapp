// Influencer discount codes (docs/DISCOUNT_CODES.md): an applied code points the paywall at its own RevenueCat
// offering, whose store products carry the lower price. The purchase intent then uses the code's source
// ('influencer:<code>') so the server attributes the purchase to the code.
//
// The applied discount is kept per signed-in user in LocalStore (`anacan:discount`) so the paywall can show it at
// once; commerce/promo refreshes it from `discount_my_active_v1` on sign-in and after a code is applied. When the
// offering is not in the store response (not configured yet, or a store problem) the paywall shows the regular
// prices and no discount line: a code can never make the paywall empty.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../native/purchases/purchases.dart';
import '../../state/persisted_store.dart' show localStoreProvider;
import '../settings/copy/feature_copy.dart' as copy show fill, promoText;

const String kDiscountStoreKey = 'anacan:discount';

/// How long a saved discount is trusted without the server (the server keeps applications for 30 days too).
const Duration kDiscountCacheTtl = Duration(days: 30);

/// The card of `discount_apply_v1` / `discount_my_active_v1`.
class ActiveDiscount {
  const ActiveDiscount({required this.code, required this.title, required this.offeringId, required this.source, this.percentOff, this.endsAt});

  final String code;
  final String title;
  final String offeringId;

  /// Purchase-intent source, `influencer:<code>` in lower case.
  final String source;
  final int? percentOff;
  final DateTime? endsAt;

  static final RegExp _codeRe = RegExp(r'^[A-Z0-9][A-Z0-9-]{2,31}$');
  static final RegExp _offeringRe = RegExp(r'^[A-Za-z0-9_.-]{1,64}$');
  static final RegExp _sourceRe = RegExp(r'^[a-z0-9_:.-]{1,48}$');

  /// Null for anything that is not a complete, well-formed card.
  static ActiveDiscount? fromJson(Object? value) {
    if (value is! Map) return null;
    final code = value['code'], title = value['title'], offering = value['offering_id'], source = value['source'];
    if (code is! String || !_codeRe.hasMatch(code)) return null;
    if (offering is! String || !_offeringRe.hasMatch(offering)) return null;
    if (title is! String || title.trim().isEmpty) return null;
    final src = source is String && _sourceRe.hasMatch(source) ? source : discountSource(code);
    final pct = value['percent_off'];
    final ends = value['ends_at'];
    return ActiveDiscount(
      code: code,
      title: title.trim(),
      offeringId: offering,
      source: src,
      percentOff: pct is num && pct >= 1 && pct <= 95 ? pct.toInt() : null,
      endsAt: ends is String ? DateTime.tryParse(ends) : null,
    );
  }

  Map<String, Object?> toJson() => {
        'code': code,
        'title': title,
        'offering_id': offeringId,
        'source': source,
        'percent_off': percentOff,
        'ends_at': endsAt?.toUtc().toIso8601String(),
      };

  bool expiredAt(DateTime now) => endsAt != null && !endsAt!.isAfter(now);

  @override
  bool operator ==(Object other) =>
      other is ActiveDiscount &&
      other.code == code &&
      other.title == title &&
      other.offeringId == offeringId &&
      other.source == source &&
      other.percentOff == percentOff &&
      other.endsAt == endsAt;

  @override
  int get hashCode => Object.hash(code, title, offeringId, source, percentOff, endsAt);
}

/// `influencer:<code>`, the server's `_discount_source` (always within the 48-character source limit).
String discountSource(String code) => 'influencer:${code.toLowerCase()}';

/// The signed-in user's discount, or null. Saved per user; another account never sees it.
class DiscountNotifier extends Notifier<ActiveDiscount?> {
  DiscountNotifier({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;

  String? _user;

  @override
  ActiveDiscount? build() {
    // The signed-in user's id (the same one the purchases use), so the paywall needs no other auth dependency.
    _user = ref.watch(purchasesUserIdProvider);
    final user = _user;
    if (user == null) return null;
    final saved = ref.read(localStoreProvider).readJson(kDiscountStoreKey);
    if (saved is! Map || saved['user'] != user) return null;
    final at = saved['at'];
    final now = _clock();
    if (at is! num || now.millisecondsSinceEpoch - at > kDiscountCacheTtl.inMilliseconds) return null;
    final card = ActiveDiscount.fromJson(saved['card']);
    return card == null || card.expiredAt(now) ? null : card;
  }

  /// Store the card from the server (null clears).
  void set(ActiveDiscount? card) {
    final store = ref.read(localStoreProvider);
    final user = _user;
    if (card == null || user == null) {
      try {
        store.removeItem(kDiscountStoreKey);
      } catch (_) {}
      state = null;
      return;
    }
    try {
      store.writeJson(kDiscountStoreKey, {'user': user, 'at': _clock().millisecondsSinceEpoch, 'card': card.toJson()});
    } catch (_) {}
    state = card;
  }
}

final activeDiscountProvider = NotifierProvider<DiscountNotifier, ActiveDiscount?>(DiscountNotifier.new);

/// The packages a paywall offers: the discount's offering when the store returned it, else the regular ones.
List<RcPackage> paywallPackages(InAppPurchaseController iap, ActiveDiscount? discount) {
  if (discount == null) return iap.packages;
  final list = iap.offerings[discount.offeringId];
  return list != null && list.isNotEmpty ? list : iap.packages;
}

/// True when [discount] really changes the prices on screen.
bool discountLive(InAppPurchaseController iap, ActiveDiscount? discount) =>
    discount != null && (iap.offerings[discount.offeringId]?.isNotEmpty ?? false);

/// The line above the plans: the code's title and the code itself.
class DiscountBanner extends StatelessWidget {
  const DiscountBanner({super.key, required this.discount, required this.language});

  final ActiveDiscount discount;
  final String language;

  @override
  Widget build(BuildContext context) {
    final t = context.a;
    final text = copy.promoText(language);
    return Semantics(
      key: const ValueKey('paywall-discount'),
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(color: t.coralSoft, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          AIcon(AIcons.ticket, size: 18, color: t.coralText),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(discount.title, style: AV4.text(14, weight: FontWeight.w600, color: t.ink)),
              const SizedBox(height: 2),
              Text(copy.fill(text('discount_code'), {'code': discount.code}), style: AV4.text(12, color: t.coralText)),
            ]),
          ),
        ]),
      ),
    );
  }
}
