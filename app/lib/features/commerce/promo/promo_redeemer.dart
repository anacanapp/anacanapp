// Ported from: src/components/promo/PromoRedeemer.tsx, src/components/promo/PromoCodeDialog.tsx
//
// PromoRedeemer grants a saved QR gift code once a session exists (after signup, login, Google/Apple sign-in or
// on the next start). Final refusals drop the code; network or server failures keep it for the next start.
// The code arrives through app/deep_links.dart (`/h/<CODE>` → savePendingPromo → promoPendingEvents).
// PromoCodeDialog: Profile → "Hədiyyə kodu", typing a QR campaign code by hand.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show showDialog;

import '../../../core/auth/auth.dart';
import '../../../core/cache/cache.dart';
import '../../../core/i18n/i18n.dart';
import '../../../design/design.dart';
import '../../../state/persisted_store.dart' show localStoreProvider;
import '../../premium/discount.dart' show activeDiscountProvider;
import '../../settings/copy/feature_copy.dart' as copy show FeatureText, fill, promoText;
import '../../settings/ui/settings_ui.dart' show ShadButton, ShadDialogFrame, ShadInput, shadDescription, shadTitle, toasts;
import '../commerce_backend.dart';
import 'discount_codes.dart';
import 'promo.dart';
import 'promo_gift_card.dart';

/// A partner's gift opens the coupon card; Anacan's own codes keep the toast.
void _announceGift(BuildContext context, AToastController toast, copy.FeatureText text, PromoResult gift) {
  final duration = promoDurationLabel(text, gift.duration);
  final sponsor = gift.sponsorName;
  if (sponsor == null) {
    toast.success(copy.fill(text('success'), {'duration': duration}));
    return;
  }
  unawaited(showPromoGiftCard(context, sponsor: sponsor, logoUrl: gift.sponsorLogoUrl, duration: duration, text: (key) => text(key)));
}

void _refreshPremium(QueryClient client) =>
    unawaited(client.invalidateQueries(predicate: (q) => q.queryKey.isNotEmpty && promoPremiumRoots.contains('${q.queryKey.first}')));

/// Headless redeemer mounted once inside the signed-in frame (App.tsx `<PromoRedeemer />`).
class PromoRedeemer extends ConsumerStatefulWidget {
  const PromoRedeemer({super.key});

  @override
  ConsumerState<PromoRedeemer> createState() => _PromoRedeemerState();
}

class _PromoRedeemerState extends ConsumerState<PromoRedeemer> {
  bool _busy = false;
  StreamSubscription<String>? _pending;

  Future<void> _run() async {
    final userId = ref.read(authUserProvider)?.id;
    if (userId == null || _busy) return;
    final store = ref.read(localStoreProvider);
    final code = readPendingPromo(store);
    if (code == null) return;
    _busy = true;
    final toast = toasts(context);
    final client = ref.read(queryClientProvider);
    try {
      final result = await redeemCode(ref.read(commerceBackendProvider), code);
      if (!mounted) return;
      final text = copy.promoText(currentLanguage());
      if (!result.ok) {
        if (result.isFinalError) {
          clearPendingPromo(store);
          toast.error(codeErrorText(text, result.error!));
        }
      } else if (result.discount != null) {
        clearPendingPromo(store);
        ref.read(activeDiscountProvider.notifier).set(result.discount);
        toast.success(copy.fill(text('discount_success'), {'title': result.discount!.title}));
      } else {
        clearPendingPromo(store);
        _refreshPremium(client);
        _announceGift(context, toast, text, result.gift!);
      }
    } finally {
      _busy = false;
    }
  }

  /// The paywall discount follows the server (another device, an expired or switched-off code).
  Future<void> _syncDiscount(String userId) async {
    final sync = await fetchMyDiscount(ref.read(commerceBackendProvider));
    if (!mounted || !sync.known || ref.read(authUserProvider)?.id != userId) return;
    if (ref.read(activeDiscountProvider) != sync.card) ref.read(activeDiscountProvider.notifier).set(sync.card);
  }

  @override
  void initState() {
    super.initState();
    _pending = promoPendingEvents.stream.listen((_) => unawaited(_run()));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_run());
      final user = ref.read(authUserProvider)?.id;
      if (user != null) unawaited(_syncDiscount(user));
    });
    ref.listenManual(authUserProvider.select((u) => u?.id), (_, next) {
      if (next != null) {
        unawaited(_run());
        unawaited(_syncDiscount(next));
      }
    });
  }

  @override
  void dispose() {
    unawaited(_pending?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// `<PromoCodeDialog open onClose />`: shows the dialog; completes when it closes.
Future<void> showPromoCodeDialog(BuildContext context) =>
    showDialog<void>(context: context, barrierColor: const Color(0xCC000000), builder: (_) => const PromoCodeDialog());

class PromoCodeDialog extends ConsumerStatefulWidget {
  const PromoCodeDialog({super.key});

  @override
  ConsumerState<PromoCodeDialog> createState() => _PromoCodeDialogState();
}

class _PromoCodeDialogState extends ConsumerState<PromoCodeDialog> {
  final TextEditingController _value = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    final text = copy.promoText(currentLanguage());
    final code = normalizePromoCode(_value.text);
    if (code == null) {
      setState(() => _error = text('err_not_found'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final toast = toasts(context);
    final client = ref.read(queryClientProvider);
    final store = ref.read(localStoreProvider);
    final nav = Navigator.of(context);
    final result = await redeemCode(ref.read(commerceBackendProvider), code);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!result.ok) {
      setState(() => _error = codeErrorText(text, result.error!));
      return;
    }
    clearPendingPromo(store);
    if (result.discount != null) {
      ref.read(activeDiscountProvider.notifier).set(result.discount);
      toast.success(copy.fill(text('discount_success'), {'title': result.discount!.title}));
    } else {
      _refreshPremium(client);
    }
    _value.clear();
    final gift = result.gift;
    final host = nav.context;
    nav.pop();
    if (gift != null && host.mounted) _announceGift(host, toast, text, gift);
  }

  @override
  Widget build(BuildContext context) {
    final text = copy.promoText(currentLanguage());
    final t = _V4S(context);
    return ShadDialogFrame(
      radius: 24,
      maxWidth: 384,
      children: [
        Text(text('profile_title'), style: shadTitle(context)),
        const SizedBox(height: 6),
        Text(text('profile_sub'), style: shadDescription(context)),
        const SizedBox(height: 16),
        Semantics(
          label: text('profile_title'),
          textField: true,
          child: ShadInput(
            fieldKey: const ValueKey('promo-code-input'),
            controller: _value,
            autofocus: true,
            height: 48,
            radius: 12,
            // text-lg + tracking-[0.1em]; keyboard.css makes the input 16px on phones.
            style: TextStyle(fontSize: 18, letterSpacing: 0.1 * phoneInputFontSize(context, 18), fontFamily: 'monospace', color: t.foreground),
            inputFormatters: [
              TextInputFormatter.withFunction((oldValue, newValue) {
                final next = newValue.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9-]'), '');
                final cut = next.length > 32 ? next.substring(0, 32) : next;
                return TextEditingValue(
                  text: cut,
                  selection: TextSelection.collapsed(offset: cut.length),
                );
              }),
            ],
            onChanged: (_) => setState(() => _error = null),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                key: const ValueKey('promo-error'),
                style: TextStyle(fontSize: 14, color: t.destructive),
              ),
            ),
          ),
        const SizedBox(height: 16),
        ShadButton(
          key: const ValueKey('promo-apply'),
          pill: true,
          expand: true,
          height: 48,
          onPressed: _busy || _value.text.isEmpty ? null : () => unawaited(_apply()),
          child: Text(_busy ? text('loading') : text('apply'), style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}


/// v4 colours under the old shadcn token names (light: the v4 hexes; dark: the dark theme tokens).
class _V4S {
  _V4S(this.c);
  final BuildContext c;
  Color get primary => c.a.coral;
  Color get primaryForeground => c.a.onCoral;
  Color get foreground => c.a.ink;
  Color get cardForeground => c.a.ink;
  Color get mutedForeground => AV4.soft2(c);
  Color get muted => AV4.fieldFill(c, inCard: true);
  Color get background => c.a.surface;
  Color get card => c.a.surface;
  Color get border => c.a.line;
  Color get input => c.a.line;
  Color get destructive => c.a.coralText;
  Color get destructiveForeground => c.a.onCoral;
  Color get accent => c.a.coralSoft;
  Color get secondary => c.a.coralSoft;
  Color get secondaryForeground => c.a.coralText;
  Color get partner => c.a.lavInk;
  Color get ring => c.a.coral;
  Color get popover => c.a.surface;
  Color get popoverForeground => c.a.ink;
  Color get accentForeground => c.a.coralText;
}
