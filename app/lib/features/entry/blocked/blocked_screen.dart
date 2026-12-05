// Ported from: src/components/BlockedScreen.tsx
//
// Full block (`block_type = 'full'`): nothing but the reason, the expiry (or "permanent") and sign-out.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth.dart';
import '../../../core/i18n/date_utils.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../entry_services.dart';
import '../widgets/entry_widgets.dart';

/// `new Date(expires_at).toLocaleDateString(getLocaleTag(), {day, month: 'long', year, hour, minute})`.
String? blockExpiryText(String? expiresAt) {
  if (expiresAt == null || expiresAt.isEmpty) return null;
  final at = DateTime.tryParse(expiresAt);
  if (at == null) return null;
  return formatDateTimeAz(at.toLocal(), includeYear: true);
}

class BlockedScreen extends ConsumerWidget {
  const BlockedScreen({super.key, required this.block});
  final ActiveBlock block;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = context.a;
    final expiry = blockExpiryText(block.expiresAt);
    final sm = AV4.text(13.5, height: 1.45, color: AV4.soft2(context));
    BoxDecoration card() => BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(24), boxShadow: a.cardShadow);
    return EntryPage(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: EntryIconTile(icon: AIcons.ban, tint: a.coralSoft, ink: a.coral, size: 80, iconSize: 38, radius: 28),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Semantics(
                  header: true,
                  child: Text(tr('blocked_title', 'Hesabınız bloklanıb'),
                      textAlign: TextAlign.center,
                      style: AV4.text(22, weight: FontWeight.w600, ls: -0.01, height: 1.25, color: a.onBg)),
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 384),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 22),
                  child: Text(
                    tr('blocked_subtitle',
                        'Anacan qaydalarının pozulmasına görə hesabınız tətbiqdən müvəqqəti və ya daimi olaraq kənarlaşdırılıb.'),
                    textAlign: TextAlign.center,
                    style: AV4.text(14, height: 1.5, color: a.onBgSoft),
                  ),
                ),
              ),
              Container(
                constraints: const BoxConstraints(maxWidth: 384),
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
                decoration: card(),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      AIcon(AIcons.shieldAlert, size: 16, color: a.coral),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(cssUppercase(tr('blocked_reason_label', 'Bloklanma səbəbi'), currentLanguage()),
                            style: AV4.text(12, weight: FontWeight.w600, ls: 0.04, color: a.coralText)),
                      ),
                    ]),
                  ),
                  Text(
                    (block.reason != null && block.reason!.isNotEmpty) ? block.reason! : tr('blocked_reason_default', 'Qaydaların pozulması'),
                    style: AV4.text(14.5, weight: FontWeight.w500, height: 1.5, color: a.ink),
                  ),
                ]),
              ),
              Container(
                constraints: const BoxConstraints(maxWidth: 384),
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 28),
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
                decoration: card(),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(padding: const EdgeInsets.only(top: 2), child: AIcon(AIcons.clock, size: 16, color: a.inkSoft)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text.rich(
                        expiry != null
                            ? TextSpan(children: [
                                TextSpan(text: '${tr('blocked_until', 'Blokun bitmə tarixi:')} '),
                                TextSpan(text: expiry, style: TextStyle(fontWeight: FontWeight.w600, color: a.ink)),
                              ])
                            : TextSpan(text: tr('blocked_permanent', 'Bu blok daimidir.')),
                        style: sm,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Text(tr('blocked_appeal', 'Bunun səhv olduğunu düşünürsünüzsə, support@anacan.az ünvanına yazın.'),
                      style: AV4.text(12, height: 1.45, color: AV4.soft2(context))),
                ]),
              ),
              GestureDetector(
                key: const ValueKey('blocked-signout'),
                onTap: () => ref.read(entryAuthActionsProvider).signOut(),
                child: Semantics(
                  button: true,
                  child: Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 26),
                    decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(26), boxShadow: a.cardShadow),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      AIcon(AIcons.logOut, size: 18, color: a.coralText),
                      const SizedBox(width: 8),
                      Text(tr('blocked_signout', 'Hesabdan çıx'),
                          style: AV4.text(15, weight: FontWeight.w600, height: 1.25, color: a.coralText)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
