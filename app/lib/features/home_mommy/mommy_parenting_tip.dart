// Ported from: src/components/tools/parenting/ParentingHomeCard.tsx (visibility + today's tip), shown as the
//              "Tərbiyə" tab of the v4 `Main` artboard's "Körpənin inkişafı" reading tabs.
//
// Today's Tərbiyə tip for the home's selected child: the same tip the tool's home and the old home card show (age
// band of the child, or the band the parent picked in the tool). Same rules as that card: Ana module, content for
// the app language, app_settings.parenting_tool = 'on', a child under 13 and the tool not disabled for the language.
// Shown to every user, free and Premium (owner, 2026-12-27; it was Premium only from 2026-11-09): the tab is part of
// the design's reading tabs, and the tool behind "Davamını oxu" keeps its own free/Premium limits. Null while
// anything is unknown or no tip fits: the home then hides the tab.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/parenting/parenting.dart' show homeTipFor, isParentingHomeCardVisible;
import '../../state/persisted_store.dart' show localStoreProvider;
import '../tools/parenting/parenting_content.dart' show Tip, parentingTipsProvider;
import '../tools/parenting/parenting_copy.dart' show bandKey, pt;
import '../tools/parenting/parenting_store.dart' show readParenting, readSlot;
import '../tools/parenting/programme_ports.dart' show programmeInputsProvider;

/// One Tərbiyə tip for the home tab.
class MommyParentingTip {
  const MommyParentingTip({required this.title, required this.text, required this.band, required this.bandLabel});
  final String title;
  final String text;

  /// '0-1' | '1-3' | '3-6' | '6-12'
  final String band;

  /// Translated band label ("1–3 yaş").
  final String bandLabel;
}

final mommyParentingTipProvider = Provider.autoDispose<MommyParentingTip?>((ref) {
  final inputs = ref.watch(programmeInputsProvider);
  final child = inputs.selectedChild ?? (inputs.children.isEmpty ? null : inputs.children.first);
  if (child == null) return null;
  final visible = isParentingHomeCardVisible(
    lifeStage: inputs.lifeStage,
    language: inputs.language,
    setting: inputs.parentingSetting,
    birthDate: child.birthDate,
    toolDisabled: inputs.isToolDisabled('parenting'),
  );
  if (!visible) return null;
  final content = ref.watch(parentingTipsProvider(inputs.language)).value;
  if (content == null) return null;
  final slot = readSlot(readParenting(ref.read(localStoreProvider), inputs.userId), child.id);
  final today = homeTipFor<Tip>(content.tips, birthDate: child.birthDate, slot: slot.choice);
  if (today == null || today.tip.title.trim().isEmpty || today.tip.text.trim().isEmpty) return null;
  return MommyParentingTip(title: today.tip.title, text: today.tip.text, band: today.band, bandLabel: pt(bandKey(today.band)));
}, name: 'mommyParentingTipProvider');
