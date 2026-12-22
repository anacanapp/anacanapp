// Flutter-only (no React counterpart): the "Ailə maliyyəsi" (family finance) section from the approved v4 prototype.
//
// Opened as the Tools hub page `family-finance` (tile in tools/hub/hub_model.dart for the pregnancy and mommy
// stages). Device-only data (data/family_finance_store.dart); sponsor slots off (familyFinanceSponsorSlotsProvider).
import '../../shell/shell.dart';
import 'ui/family_finance_tool.dart';

export 'data/family_finance_store.dart'
    show familyFinanceDemoDataProvider, familyFinanceSponsorNameProvider, familyFinanceSponsorSlotsProvider, familyFinanceStoreProvider;
export 'ff_copy.dart' show familyFinanceTileText;
export 'ui/family_finance_tool.dart' show FamilyFinanceTool;

void registerFamilyFinanceFeature(FeatureRegistry r) {
  r.registerTool(ToolId.familyFinance, (context, a) => FamilyFinanceTool(onBack: a.onBack));
}
