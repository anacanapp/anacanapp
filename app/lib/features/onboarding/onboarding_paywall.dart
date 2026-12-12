// Ported from: src/components/onboarding/OnboardingPaywall.tsx, src/styles/onboarding.css (.onb-paywall, .onb-plan*,
// .onb-offer, .onb-payment-*)
//
// Store prices and eligibility drive the offer: the annual first-year price only when the store reports it
// (iOS eligible, or unknown eligibility shown as "first year X; otherwise Y"; Android the explicit
// `yearly-plan:onboarding-first-year` option), monthly at the store's monthly price. Closing the annual paywall,
// or cancelling the annual store sheet, opens the one-time monthly "coffee" offer (claimed on the server, once
// per account); a selected monthly plan or an already seen offer just continues free.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../design/design.dart';
import '../../native/purchases/purchases.dart';
import '../premium/discount.dart';
import '../premium/effect_tracker.dart';
import '../premium/paywall_extensions.dart';
import 'onboarding_companion.dart';
import 'onboarding_frame.dart';
import 'onboarding_i18n.dart';

typedef OnboardingSuccess = void Function(String outcome, [String? selectedPlan]);

class OnboardingPaywall extends ConsumerStatefulWidget {
  const OnboardingPaywall({
    super.key,
    required this.stage,
    required this.language,
    required this.mode,
    required this.initialPlan,
    required this.onPlanChange,
    required this.offerSeen,
    required this.pending,
    required this.onPending,
    required this.onOffer,
    required this.onSkip,
    required this.onSuccess,
    required this.onLegal,
  });
  final String stage;
  final String language;

  /// 'paywall' | 'offer'
  final String mode;
  final String initialPlan;
  final ValueChanged<String> onPlanChange;
  final bool offerSeen;
  final bool pending;
  final VoidCallback onPending;
  final Future<bool> Function() onOffer;
  final VoidCallback onSkip;
  final OnboardingSuccess onSuccess;

  /// 'privacy_policy' | 'terms_of_service'
  final ValueChanged<String> onLegal;

  @override
  ConsumerState<OnboardingPaywall> createState() => _OnboardingPaywallState();
}

class _OnboardingPaywallState extends ConsumerState<OnboardingPaywall> with InAppPurchaseHost {
  late String _plan = widget.initialPlan;
  bool _working = false;
  String? _message;
  String? _notice;
  bool _finished = false, _actionLock = false, _handledCancellation = false;
  final EffectTracker _fx = EffectTracker();

  String t(String key, [Map<String, Object?> values = const {}]) => onboardingText(widget.language, key, values);

  @override
  void dispose() {
    _fx.disposed = true;
    super.dispose();
  }

  /// Influencer discount (premium/discount.dart): the code's offering replaces the regular packages on the paywall
  /// page (not on the one-time monthly offer) and the purchase is attributed to the code.
  ActiveDiscount? _discount;

  RcPackage? _find(String type, [List<RcPackage>? packages]) {
    for (final pkg in packages ?? paywallPackages(purchases, _discount)) {
      if (pkg.packageType == type && pkg.productIdentifier.split(':')[0] != onboardingOfferProduct) return pkg;
    }
    return null;
  }

  bool get _busy => _working || purchases.isPurchasing;

  Future<void> _run(Future<void> Function() operation) async {
    if (_actionLock || _busy) return;
    _actionLock = true;
    setState(() {
      _working = true;
      _message = null;
      _notice = null;
    });
    try {
      await operation();
    } catch (_) {
      if (mounted) setState(() => _message = 'purchase_failed');
    } finally {
      _actionLock = false;
      if (mounted) setState(() => _working = false);
    }
  }

  String get _source => widget.mode == 'offer' ? 'onboarding_offer' : _discount?.source ?? 'onboarding';

  Future<void> _purchase(StorePlan? choice, bool waiting) => _run(() async {
        if (choice == null || !purchases.isSupported || waiting) return;
        _handledCancellation = false;
        final funnel = ref.read(premiumFunnelProvider);
        funnel.funnelHit('paywall_clicked', _source);
        funnel.purchaseIntent(_source, widget.mode == 'offer' ? 'offer' : choice.kind);
        funnel.funnelHit('purchase_started', _source);
        try {
          final sink = ref.read(analyticsSinkProvider);
          final plan = widget.mode == 'offer' ? 'offer' : choice.kind;
          sink.logPaywallClicked(_source, plan);
          sink.logEvent('purchase_started', {'source': _source, 'plan': plan});
        } catch (_) {}
        final sub = ref.read(subscriptionProvider);
        if (await purchases.purchaseExact(choice.pkg!, choice.request,
            PremiumPurchaseContext(ownPremium: sub.ownPremium, householdPremium: sub.householdPremium))) {
          _finished = true;
          widget.onSuccess('purchased', choice.kind);
        }
      });

  Future<void> _restore() => _run(() async {
        if (!purchases.isSupported) return;
        ref.read(premiumFunnelProvider).funnelHit('restore_clicked', 'onboarding');
        final outcome = await purchases.restorePurchasesDetailed();
        if (outcome.ok) {
          _finished = true;
          widget.onSuccess('restored');
        } else if (outcome.failure == 'network') {
          if (mounted) {
            setState(() => _notice = tr('restore_err_network',
                'Bərpa alınmadı: mağaza ilə əlaqə yoxdur. İnternet bağlantısını yoxlayıb yenidən cəhd edin.'));
          }
        } else if (outcome.failure != 'pending') {
          if (mounted) setState(() => _message = 'restore_none');
        }
      });

  Future<void> _close(StorePlan? monthly, bool waiting) => _run(() async {
        if (widget.mode == 'paywall' && _plan == 'yearly' && monthly != null && !widget.offerSeen && !waiting) {
          await widget.onOffer();
        } else {
          widget.onSkip();
        }
      });

  Future<void> _refresh() => _run(() async {
        if (await purchases.retryActivation()) {
          _finished = true;
          widget.onSuccess('restored');
        }
      });

  String _uncertain(StorePlan value) => tr('pw_intro_uncertain_year', 'İlk il {intro}; bu təklifə uyğun deyilsinizsə {regular}')
      .replaceFirst('{intro}', value.priceString)
      .replaceFirst('{regular}', value.renewalPriceString);

  void _setPlan(String plan) {
    setState(() => _plan = plan);
    widget.onPlanChange(plan);
  }

  @override
  Widget build(BuildContext context) => PurchasesBuilder(controller: purchases, builder: (context, iap) => _build(context, iap));

  Widget _build(BuildContext context, InAppPurchaseController iap) {
    final sub = ref.watch(subscriptionProvider);
    final rc = iap.deps.rc;
    final platform = rc.getPlatform();
    final activeDiscount = ref.watch(activeDiscountProvider);
    _discount = widget.mode == 'paywall' && discountLive(iap, activeDiscount) ? activeDiscount : null;
    final yearPkg = _find('ANNUAL'), monthPkg = _find('MONTHLY');
    // The regular prices, struck through on a plan the code makes cheaper.
    final regularYear = _discount == null ? null : annualStorePlan(_find('ANNUAL', iap.packages)?.js, platform, iap.introEligibility[_find('ANNUAL', iap.packages)?.productIdentifier ?? '']);
    final regularMonth = _discount == null
        ? null
        : standardStorePlan(_find('MONTHLY', iap.packages)?.js, platform, 'monthly', iap.introEligibility[_find('MONTHLY', iap.packages)?.productIdentifier ?? '']);
    final yearly = annualStorePlan(yearPkg?.js, platform, iap.introEligibility[yearPkg?.productIdentifier ?? '']);
    final monthly = standardStorePlan(monthPkg?.js, platform, 'monthly', iap.introEligibility[monthPkg?.productIdentifier ?? '']);
    final choice = widget.mode == 'offer' ? monthly : (_plan == 'yearly' ? yearly : monthly);
    final waiting = widget.pending || iap.purchaseStatus == 'pending';
    final busy = _busy;

    _fx.effect('pending', [iap.purchaseStatus], () {
      if (iap.purchaseStatus == 'pending') widget.onPending();
    });
    _fx.effect('fallback', [iap.isLoading, widget.mode, _plan, yearly != null, monthly != null], () {
      if (iap.isLoading || widget.mode != 'paywall' || !mounted) return;
      final fallback = _plan == 'yearly' ? (yearly == null && monthly != null ? 'monthly' : null) : (monthly == null && yearly != null ? 'yearly' : null);
      if (fallback != null) _setPlan(fallback);
    });
    _fx.effect('existing', [sub.isPremium, sub.loading, waiting], () {
      if (sub.isPremium && !sub.loading && !waiting && !_finished) {
        _finished = true;
        widget.onSuccess('existing');
      }
    });
    _fx.effect('shown', [widget.mode], () {
      ref.read(premiumFunnelProvider).funnelHit('paywall_shown', _source);
      try {
        ref.read(analyticsSinkProvider).logPaywallShown(_source);
      } catch (_) {}
    });
    _fx.effect('cancelled', [iap.purchaseStatus, busy, widget.mode, _plan], () {
      if (iap.purchaseStatus == 'cancelled' && !_busy && !_handledCancellation && widget.mode == 'paywall' && _plan == 'yearly') {
        _handledCancellation = true;
        _close(monthly, waiting);
      }
    });

    final a = context.a;
    final ext = ref.watch(paywallExtensionsProvider);

    Widget prices(StorePlan value) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          OnbNote(value.introUncertain == true ? _uncertain(value) : t('charged_today', {'price': value.priceString}), tight: true),
          OnbNote(t(value.kind == 'yearly' ? 'renewal_year' : 'renewal_month', {'price': value.renewalPriceString}), tight: true),
        ]);

    Widget card(String kind, StorePlan? value) {
      final pressed = _plan == kind;
      final off = busy || value == null || waiting;
      final discount = value != null && value.price < value.renewalPrice;
      final regular = kind == 'yearly' ? regularYear : regularMonth;
      final codeOld = value != null && regular != null && value.price < regular.price ? regular.priceString : null;
      final soft = AV4.soft2(context);
      // v4 plan card (as the Premium modal): white, radius 24, card shadow; selected = 2px coral ring + coral radio.
      Widget body = AnimatedContainer(
        duration: animationsDisabled(context) ? Duration.zero : const Duration(milliseconds: 200),
        curve: ACurves.cssEase,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        decoration: BoxDecoration(
          color: a.surface,
          border: Border.all(color: pressed ? a.coral : const Color(0x00000000), width: 2),
          borderRadius: BorderRadius.circular(24),
          boxShadow: V4.cardShadow,
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(top: 1),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: pressed ? a.coral : null,
              border: pressed ? null : Border.all(color: a.lineStrong, width: 2),
            ),
            child: pressed ? AIcon(AIcons.check, size: 12, strokeWidth: 3.5, color: a.onCoral) : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t(kind), style: AV4.text(15, weight: FontWeight.w600, height: 1.3, color: a.ink)),
              if (discount)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(value.introUncertain == true ? _uncertain(value) : t('first_year', {'price': value.priceString}),
                      style: AV4.text(12, weight: FontWeight.w500, height: 1.4, color: soft)),
                ),
              if (value != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    kind == 'yearly'
                        ? t('equivalent_month', {'price': formatCurrency(widget.language, value.price / 12, value.currency)})
                        : t('flexible_plan'),
                    style: AV4.text(12, weight: FontWeight.w500, height: 1.4, color: soft),
                  ),
                ),
            ]),
          ),
          const SizedBox(width: 10),
          Flexible(
            flex: 2,
            child: Align(
              alignment: AlignmentDirectional.topEnd,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (codeOld != null || discount)
                  Text(t(codeOld != null && kind != 'yearly' ? 'per_month' : 'per_year', {'price': codeOld ?? value!.renewalPriceString}),
                      textAlign: TextAlign.end,
                      style: AV4.text(12, weight: FontWeight.w500, color: a.inkSoft).copyWith(decoration: TextDecoration.lineThrough)),
                Text(
                  value != null ? t(kind == 'yearly' ? 'per_year' : 'per_month', {'price': value.priceString}) : t('price_unavailable'),
                  textAlign: TextAlign.end,
                  style: AV4.text(17, weight: FontWeight.w600, ls: -0.02, height: 1.3, color: a.ink),
                ),
              ]),
            ),
          ),
        ]),
      );
      if (off) body = Opacity(opacity: 0.45, child: body);
      return Semantics(
        key: ValueKey('plan-$kind'),
        button: true,
        toggled: pressed,
        enabled: !off,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: off ? null : () => _setPlan(kind),
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Stack(clipBehavior: Clip.none, children: [
              body,
              if (kind == widget.initialPlan)
                PositionedDirectional(
                  top: -10,
                  end: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: a.coral, borderRadius: BorderRadius.circular(999)),
                    child: Text(t('recommended'), style: AV4.text(11, weight: FontWeight.w600, ls: 0.04, height: 1.4, color: a.onCoral)),
                  ),
                ),
            ]),
          ),
        ),
      );
    }

    Widget status;
    if (waiting) {
      status = OnbFeedback(t('purchase_pending'), compact: true);
    } else if (platform == 'web') {
      status = OnbFeedback(t('mobile_purchase'), compact: true);
    } else if (iap.isLoading) {
      status = OnbNote(t('loading_prices'));
    } else if (widget.mode == 'offer' && monthly != null) {
      // v4 offer card: white radius 28 with a coral ring, a coral tint coffee tile and the big price.
      status = Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(28), border: Border.all(color: a.coral, width: 2), boxShadow: V4.cardShadow),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          V4IconTile(tint: a.coralSoft, ink: a.coralText, size: 52, radius: 16, child: AIcon(AIcons.coffee, size: 26, strokeWidth: 1.8, color: a.coralText)),
          const SizedBox(width: 14),
          Flexible(
            child: Text(
              t('per_month', {'price': monthly.priceString}),
              key: const ValueKey('onb-offer-price'),
              style: AV4.text((MediaQuery.sizeOf(context).width * 0.07).clamp(26.0, 30.0), weight: FontWeight.w700, ls: -0.02, height: 1.25, color: a.ink),
            ),
          ),
        ]),
      );
    } else if (widget.mode == 'paywall') {
      // Stacked full-width plan rows, as in the v4 Premium modal.
      status = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_discount != null) Padding(padding: const EdgeInsets.only(bottom: 4), child: DiscountBanner(discount: _discount!, language: widget.language)),
        card('yearly', yearly),
        const SizedBox(height: 10),
        card('monthly', monthly),
      ]);
    } else {
      status = OnbFeedback(t('store_unavailable'), compact: true);
    }

    final errorText = (_message != null || _notice != null || iap.purchaseStatus == 'failed') && !waiting
        ? (_notice ?? (_message != null ? t(_message!) : (iap.error ?? t('purchase_failed'))))
        : null;

    return Column(
      key: const ValueKey('onboarding-paywall'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Semantics(
              button: true,
              label: t('close'),
              child: GestureDetector(
                onTap: busy ? null : () => _close(monthly, waiting),
                // v4 white round close button (Premium modal).
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: a.surface, shape: BoxShape.circle, boxShadow: V4.cardShadow),
                  child: AIcon(AIcons.x, size: 18, strokeWidth: 1.8, color: a.ink),
                ),
              ),
            ),
            if (platform != 'web')
              OnbLegalLinks(links: [(t('restore'), _restore)], disabled: busy || iap.isLoading || !iap.isSupported),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 14),
          child: Row(children: [
            Expanded(child: OnbTitle(t(widget.mode == 'offer' ? 'coffee_title' : 'premium_title'), subtitle: t(widget.mode == 'offer' ? 'coffee_sub' : 'premium_sub'), summary: true)),
            const SizedBox(width: 12),
            OnboardingCompanion(stage: widget.stage, pose: widget.mode == 'offer' ? 'exit' : 'paywall', language: widget.language, size: CompanionSize.tiny, inSummary: true),
          ]),
        ),
        OnboardingBenefits(stage: widget.stage, page: widget.mode, language: widget.language, margin: const EdgeInsets.symmetric(vertical: 12)),
        status,
        if (widget.mode == 'offer' && !waiting) OnbNote(t('once_only')),
        if (errorText != null) OnbError(errorText),
        const SizedBox(height: 18),
        if (waiting)
          OnboardingButton(label: t('refresh_status'), onPressed: _refresh, busy: busy)
        else if (platform != 'web')
          OnboardingButton(
            label: choice != null ? t(widget.mode == 'offer' ? 'buy_monthly' : 'buy', {'price': choice.priceString}) : t('price_unavailable'),
            onPressed: () => _purchase(choice, waiting),
            busy: busy,
            disabled: iap.isLoading || !iap.isSupported || choice == null,
          ),
        if (platform != 'web' && choice == null && !iap.isLoading && !waiting)
          OnboardingButton(label: t('retry'), secondary: true, busy: busy, onPressed: () => _run(iap.reloadOfferings)),
        OnboardingButton(
          testId: 'onb-skip-premium',
          label: t(widget.mode == 'offer' ? 'decline' : 'continue_free'),
          secondary: true,
          busy: busy,
          onPressed: () => _close(monthly, waiting),
        ),
        if (widget.mode == 'paywall' && !waiting && ext.epointOption != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: ext.epointOption!(context, plan: _plan == 'yearly' ? 'yearly' : 'monthly', source: 'onboarding', onPremium: () {
              _finished = true;
              widget.onSuccess('purchased', _plan == 'yearly' ? 'yearly' : 'monthly');
            }),
          ),
        if (choice != null && !waiting) prices(choice),
        OnbNote(t('manage_store'), tight: true),
        OnbLegalLinks(links: [(t('terms'), () => widget.onLegal('terms_of_service')), (t('privacy'), () => widget.onLegal('privacy_policy'))], disabled: busy),
      ],
    );
  }
}
