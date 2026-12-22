// Ported from: (Flutter-only, no React counterpart): copy of the prototype's `dayPlan` / `celebrate` / `upcoming`
//              (anacanapp/prototype/anacan-prototype.html).
//
// The text lives in assets/i18n/<lang>.json under @copy.home.plan.* (written by app/tool/home/gen_home_plan_copy.mjs,
// az / en / ru). Every call carries its Azerbaijani default, so a language without an entry (or a dictionary that is
// not loaded) still shows Azerbaijani text: own language, else English, else the default.
import '../../../core/i18n/app_languages.dart' show normalizeAppLanguage;
import '../../../core/i18n/copy_tables.dart';
import '../../../core/i18n/tr.dart' show currentLanguage;

const CopyTable _homePlanCopy = CopyTable('home.plan');

/// The `home.plan` text of [key] in the app language; [az] is the Azerbaijani default. `{name}` placeholders are
/// filled from [vars].
String homePlanText(String key, String az, [Map<String, Object?> vars = const {}]) {
  var text = _homePlanCopy.lookup(key, normalizeAppLanguage(currentLanguage())) ?? az;
  vars.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
  return text;
}
