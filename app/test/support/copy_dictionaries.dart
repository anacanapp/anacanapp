// Flutter-only test helper: reads the generated copy tables (lib/core/i18n/copy_tables.dart) straight from
// assets/i18n/<lang>.json, so tests can compare them with their React sources.
import 'dart:convert';
import 'dart:io';

import 'package:anacan/core/i18n/app_languages.dart';
import 'package:anacan/core/i18n/copy_tables.dart';

final Map<String, Map<String, String>> _dictionaries = {};

/// The whole dictionary file of [lang].
Map<String, String> dictionaryFile(String lang) =>
    _dictionaries[lang] ??= (jsonDecode(File('assets/i18n/$lang.json').readAsStringSync()) as Map).cast<String, String>();

/// The flat table `@copy.<section>.*` of [lang], keys without the prefix (entry order).
Map<String, String> dictionarySection(String lang, String section) {
  final prefix = '@copy.$section.';
  return {
    for (final e in dictionaryFile(lang).entries)
      if (e.key.startsWith(prefix)) e.key.substring(prefix.length): e.value,
  };
}

/// The pack `@copy.<section>.*` of [lang] as the app rebuilds it (null when the file has none).
Map<String, Object?>? dictionaryPack(String lang, String section) => buildCopyPack(dictionaryFile(lang), '@copy.$section.');

/// The pack `@copy.<section>.*` of every app language whose dictionary has it, by language (registry order): the
/// shape the compiled-in `Map<String, Map<String, Object?>>` tables had.
Map<String, Map<String, Object?>> dictionaryPacks(String section) => {
      for (final lang in kAppLanguageCodes) lang: ?dictionaryPack(lang, section),
    };
