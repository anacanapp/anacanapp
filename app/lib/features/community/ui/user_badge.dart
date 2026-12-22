// Ported from: src/components/community/UserBadge.tsx, src/styles/anacan-design.css (.a-post-badge(.admin|.moderator),
//              .a-verified-tick)
//
// Flutter addition: professional badges for `profiles.badge_type` 'expert' (Ekspert), 'gynecologist' (Ginekoloq) and
// 'pediatrician' (Pediatr). badge_type is free text set by admins only (a trigger keeps users from changing it); the
// labels are in @copy.community.badges.* (app/tool/community/gen_community_badges.mjs).
import 'package:flutter/widgets.dart';

import '../../../core/i18n/i18n.dart';
import '../../../design/design.dart';
import '../../chat/copy/chat_copy.dart' show groupTr;
import '../../settings/ui/settings_ui.dart' show cssUpper;
import '../copy/community_badges.g.dart';
import 'community_widgets.dart';

/// `badge_type` values shown as a professional badge (admin-assigned).
const Set<String> kProfessionalBadgeTypes = {'expert', 'gynecologist', 'pediatrician'};

/// The label of a professional badge in [language] (English, then Azerbaijani when the language has none).
String professionalBadgeLabel(String type, [String? language]) =>
    kCommunityBadgesCopy.lookup(type, normalizeAppLanguage(language ?? currentLanguage())) ?? type;

/// `UserBadge type premium`: staff badge (admin / moderator), the Anacan AI bot badge (`ai`), a professional badge
/// (expert / gynecologist / pediatrician) and the Premium badge (an explicit `premium: false` hides it even for a stale
/// `premium` badge type; the bot never shows Premium).
class UserBadge extends StatelessWidget {
  const UserBadge({super.key, required this.type, this.premium});
  final String? type;
  final bool? premium;

  static List<String> kinds(String? type, bool? premium) => [
        if (type == 'admin' || type == 'moderator' || type == 'ai' || kProfessionalBadgeTypes.contains(type)) type!,
        if (type != 'ai' && (premium == true || (premium == null && type == 'premium'))) 'premium',
      ];

  @override
  Widget build(BuildContext context) {
    final list = kinds(type, premium);
    if (list.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 6, runSpacing: 4, children: [for (final kind in list) _Badge(kind: kind)]);
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.kind});
  final String kind;
  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final (Gradient bg, Color ink, AIconData icon) = switch (kind) {
      'admin' => (a.gradPink, a.alertInk, AIcons.shield),
      'moderator' => (a.gradBlue, a.blueInk, AIcons.shield),
      'ai' => (a.gradLav, a.lavInk, AIcons.bot),
      // Professionals: one green family, told apart by label and icon.
      'expert' => (a.gradGreen, a.greenInk, AIcons.award),
      'gynecologist' => (a.gradGreen, a.greenInk, AIcons.stethoscope),
      'pediatrician' => (a.gradGreen, a.greenInk, AIcons.baby),
      _ => (a.gradYellow, a.warnInk, AIcons.sparkles),
    };
    final label = kind == 'admin'
        ? groupTr('group_administrator')
        : kind == 'moderator'
            ? groupTr('community_moderator_label')
            : kind == 'ai'
                ? tr('community_ai_badge', 'Süni Zəka - AI Bələdçi')
                : kProfessionalBadgeTypes.contains(kind)
                    ? professionalBadgeLabel(kind)
                    : 'Premium';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(gradient: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        AIcon(icon, size: 9, color: ink),
        const SizedBox(width: 3),
        Text(cssUpperLabel(label), style: px(9.5, weight: FontWeight.w800, color: ink, ls: 0.03, height: 1.3)),
      ]),
    );
  }
}

/// `text-transform: uppercase` in the document language.
String cssUpperLabel(String text) => cssUpper(text);

/// `VerifiedTick`: lucide BadgeCheck with `fill=#0095F6` and a white check.
class VerifiedTick extends StatelessWidget {
  const VerifiedTick({super.key, this.size = 14});
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
        label: groupTr('userbadge_tesdiqlenmis_hesab', 'Təsdiqlənmiş hesab'),
        child: Padding(
          padding: const EdgeInsets.only(top: 0.5),
          // UserBadge.tsx fill / color literals
          child: LucideFilled('badge-check', size: size, fill: const V4Auto(0xFF0095F6), stroke: const Color(0xFFFFFFFF), strokeWidth: 2.25),
        ),
      );
}

/// `isVerifiedActive(isVerified, verifiedUntil)`: permanent without an end date, else until it passes.
bool isVerifiedActive(Object? isVerified, Object? verifiedUntil, {DateTime? now}) {
  if (isVerified != true) return false;
  if (verifiedUntil is! String || verifiedUntil.isEmpty) return true;
  final until = DateTime.tryParse(verifiedUntil);
  return until != null && until.isAfter(now ?? DateTime.now());
}
