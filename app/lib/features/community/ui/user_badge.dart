// Ported from: src/components/community/UserBadge.tsx, src/styles/anacan-design.css (.a-post-badge(.admin|.moderator),
//              .a-verified-tick)
//
// Flutter addition: professional badges for `profiles.badge_type` 'expert' (Ekspert), 'gynecologist' (Ginekoloq) and
// 'pediatrician' (Pediatr). badge_type is free text set by admins only (a trigger keeps users from changing it); the
// labels are in @copy.community.badges.* (app/tool/community/gen_community_badges.mjs).
//
// [AuthorNameLine]: name, verified tick, professional badge with the author label (Supermama mark, through
// `communityAuthorLabelProvider`) directly beside it, then Premium. The name ellipsizes first; the badges keep their
// size and wrap inside their own box, so nothing overflows on a narrow phone.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/i18n.dart';
import '../../../design/design.dart';
import '../../chat/copy/chat_copy.dart' show groupTr;
import '../../settings/ui/settings_ui.dart' show cssUpper;
import '../community_slots.dart' show communityAuthorLabelProvider;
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
  const UserBadge({super.key, required this.type, this.premium, this.scale = 1});
  final String? type;
  final bool? premium;

  /// Size factor of the pills (comments use 0.85).
  final double scale;

  static List<String> kinds(String? type, bool? premium) => [
        if (type == 'admin' || type == 'moderator' || type == 'ai' || kProfessionalBadgeTypes.contains(type)) type!,
        if (type != 'ai' && (premium == true || (premium == null && type == 'premium'))) 'premium',
      ];

  @override
  Widget build(BuildContext context) {
    final list = kinds(type, premium);
    if (list.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 6, runSpacing: 4, children: [for (final kind in list) _Badge(kind: kind, scale: scale)]);
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.kind, this.scale = 1});
  final String kind;
  final double scale;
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
      key: ValueKey('user-badge-$kind'),
      padding: EdgeInsets.symmetric(horizontal: 7 * scale, vertical: 2 * scale),
      decoration: BoxDecoration(gradient: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        AIcon(icon, size: 9 * scale, color: ink),
        SizedBox(width: 3 * scale),
        Text(cssUpperLabel(label),
            maxLines: 1, softWrap: false, style: px(9.5 * scale, weight: FontWeight.w800, color: ink, ls: 0.03, height: 1.3)),
      ]),
    );
  }
}

/// The author line of a post, a comment or a profile header: [name], [VerifiedTick], the professional / staff badge
/// with the author label (`communityAuthorLabelProvider`, the Supermama mark) right beside it as one group, then
/// Premium. With a professional badge the label is asked for in its compact form (`compact: true`).
///
/// [name] should be a one-line (or [nameMaxLines]) ellipsizing text: it shrinks first. The badges take at most
/// [maxBadgeFraction] of the line and wrap inside that box when even that is not enough.
class AuthorNameLine extends ConsumerWidget {
  const AuthorNameLine({
    super.key,
    required this.name,
    required this.userId,
    this.badgeType,
    this.premium,
    this.verified = false,
    this.tickSize = 14,
    this.badgeScale = 1,
    this.gap = 6,
    this.maxBadgeFraction = 0.68,
    this.crossAxisAlignment = CrossAxisAlignment.center,
  });

  final Widget name;
  final String? userId;
  final String? badgeType;
  final bool? premium;
  final bool verified;
  final double tickSize;
  final double badgeScale;
  final double gap;
  final double maxBadgeFraction;
  final CrossAxisAlignment crossAxisAlignment;

  /// Whether the author shows a professional badge (the Supermama label then goes compact beside it).
  static bool isProfessional(String? badgeType) => kProfessionalBadgeTypes.contains(badgeType);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kinds = UserBadge.kinds(badgeType, premium);
    final role = kinds.where((k) => k != 'premium').firstOrNull;
    final hasPremium = kinds.contains('premium');
    final professional = role != null && isProfessional(role);
    final label = ref.watch(communityAuthorLabelProvider)(context, userId, compact: professional, scale: badgeScale);
    final trailing = <Widget>[
      if (verified) VerifiedTick(size: tickSize),
      if (role != null)
        // One group: the badge and the compact mark (which carries its own small leading gap). A Wrap, so an
        // unexpectedly wide label moves below instead of overflowing.
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 3, children: [
          _Badge(kind: role, scale: badgeScale),
          // Staff roles (admin / moderator / ai) keep the full pill after Premium; professionals get the mark.
          if (professional) label,
        ]),
      if (hasPremium) _Badge(kind: 'premium', scale: badgeScale),
      if (!professional) label,
    ];
    return LayoutBuilder(builder: (context, c) {
      final maxBadges = c.maxWidth.isFinite ? c.maxWidth * maxBadgeFraction : double.infinity;
      return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: crossAxisAlignment, children: [
        Flexible(child: name),
        SizedBox(width: gap),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxBadges),
          child: Wrap(spacing: gap, runSpacing: 3, crossAxisAlignment: WrapCrossAlignment.center, children: trailing),
        ),
      ]);
    });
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
