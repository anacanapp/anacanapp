// Ported from: src/components/ToolsHub.tsx (`case 'supermama': <SupermamaTool onBack />`), src/components/Dashboard.tsx
//              (SupermamaHomeCard → onNavigateToTool('supermama'))
//
// Supermama partner integration in the app: the Tools page `supermama` (tile in hub_model.dart behind the flags) and
// the home card slot. Data: data/*.dart (RPCs and functions of supabase/migrations/20261212150000_supermama.sql),
// copy: @copy.supermama.* (app/tool/supermama/gen_supermama_copy.mjs), photos: assets/supermama/.
import 'package:material_ui/material_ui.dart';

import '../../shell/shell.dart';
import 'ui/home_card.dart';
import 'ui/supermama_tool.dart';

export 'data/flags.dart' show SupermamaFlags, supermamaHomeCardVisible, supermamaHubVisible, supermamaTileVisible;
export 'supermama_providers.dart' show supermamaFlagsProvider;
export 'ui/home_card.dart' show SupermamaHomeCard;

void registerSupermamaFeature(FeatureRegistry r) {
  r.registerTool(ToolId.supermama, (context, a) => SupermamaTool(onBack: a.onBack));
}

/// `HomeSlots.supermamaHomeCard`: `<SupermamaHomeCard onOpen={() => onNavigateToTool('supermama')} />`.
Widget supermamaHomeCardSlot(BuildContext context, VoidCallback onOpen) => SupermamaHomeCard(onOpen: onOpen);
