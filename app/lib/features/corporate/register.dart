// Ported from: src/App.tsx (`<CorporateRedeemer />`), src/components/ProfileScreen.tsx (the `company-programme` row and
//              `<CorporateJoinDialog />`), src/lib/deeplink.ts (company QR link → savePendingCorp)
//
// Company programme (Şirkət proqramı). Data: data/corporate.dart (edge function corporate-join, RPC
// corporate_my_membership_v1 of supabase/migrations/20261202120000_corporate_program.sql); copy: @copy.corporate.*
// (app/tool/corporate/gen_corporate_copy.mjs). The /sirket/<CODE> link is routed by app/deep_links.dart.
// The web pages (/sirket landing, HR panel, admin) are not part of the app.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../core/i18n/i18n.dart' show appLanguageProvider;
import '../../shell/shell.dart';
import '../baby/locale_format.dart' show localeDate;
import '../profile/profile_interfaces.dart' show ProfileRowData, corporateProfileRowProvider;
import 'data/corporate.dart';
import 'ui/corporate_join_dialog.dart';
import 'ui/corporate_redeemer.dart';

export 'data/corporate.dart' show corpCodeFromUrl, savePendingCorp;

void registerCorporateFeature(FeatureRegistry r) {
  // <CorporateRedeemer /> (App.tsx): joins with a saved /sirket/<CODE> code once signed in.
  r.registerFrameOverlay('corporate-redeemer', (context) => const CorporateRedeemer());
}

/// `ProfileSlots.corporateDialog`: `<CorporateJoinDialog open onClose />`.
Future<void> corporateJoinDialogSlot(BuildContext context) => showCorporateJoinDialog(context);

/// The profile row `company-programme`: title, and for a member whose programme is live `Premium · <until date>`.
ProfileRowData corporateProfileRow(CorpMembership? membership, String language) {
  final live = membership != null && membership.premiumActive;
  final ends = live && membership.endsAt != null ? DateTime.tryParse(membership.endsAt!) : null;
  return ProfileRowData(
    id: 'company-programme',
    label: corpText('profile_title', language),
    sub: live ? (ends == null ? 'Premium' : 'Premium · ${localeDate(ends, language: language)}') : null,
  );
}

/// Overrides that connect the programme to the profile.
List<Override> corporateWiringOverrides() => [
      corporateProfileRowProvider.overrideWith((ref) => corporateProfileRow(ref.watch(corporateMembershipQuery).data, ref.watch(appLanguageProvider))),
    ];
