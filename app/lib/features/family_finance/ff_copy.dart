// Flutter-only (no React counterpart): copy of the "Ailə maliyyəsi" (family finance) section.
//
// Every UI string is written as `ffText(key, azDefault)`: the Azerbaijani text lives in the code (the approved
// prototype is Azerbaijani only) and other languages are read from the per-language dictionaries under
// `@copy.familyfinance.<key>` (core/i18n/copy_tables.dart) once translations are added. Until then every language
// shows the Azerbaijani default, exactly like `tr` does for a key without a translation.
import '../../core/i18n/copy_tables.dart';
import '../../core/i18n/tr.dart' show I18nRuntime;

/// `@copy.familyfinance.*` in `assets/i18n/<lang>.json` (no entries yet).
const CopyTable kFamilyFinanceCopy = CopyTable('familyfinance');

/// The text of [key] in the active language, else [az]. `{name}` placeholders are filled from [vars].
String ffText(String key, String az, [Map<String, Object?> vars = const {}]) {
  String text;
  try {
    text = kFamilyFinanceCopy.lookup(key, I18nRuntime.instance.language) ?? az;
  } catch (_) {
    text = az;
  }
  if (vars.isEmpty) return text;
  return text.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => vars.containsKey(m[1]) ? '${vars[m[1]]}' : m[0]!);
}

/// The Tools hub tile (`family-finance`).
({String name, String description}) familyFinanceTileText() => (
      name: ffText('ff_title', 'Ailə maliyyəsi'),
      description: ffText('ff_tile_desc', 'Büdcə, xərc qeydi, yığım hədəfləri və maliyyə dərsləri'),
    );
