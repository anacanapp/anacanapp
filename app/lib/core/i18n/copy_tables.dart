// Flutter-only (no React counterpart): generated copy tables whose text lives in the per-language dictionaries
// (assets/i18n/<lang>.json) instead of compiled-in Dart maps, so only the languages in use are loaded (or
// downloaded). The feature generators write them through app/tool/i18n/copy_tables.mjs:
//
//   flat table  `@copy.<section>.<key>`  -> string                      ([CopyTable])
//   pack        `@copy.<section>.<path>` -> string per string leaf      ([CopyPack])
//               of a nested JSON value: map keys joined by `.`, list indexes as `[i]` (`weeks[2].tips[0]`).
//
// Lookups are synchronous: the active language's dictionary is ready before the first frame (bootstrap /
// ensureLanguageReady). A language whose dictionary is not loaded falls back to English, then Azerbaijani, as the
// generated tables did for missing languages.
import 'package:flutter/foundation.dart';

import 'tr.dart' show I18nRuntime, kCopyKeyPrefix;

/// Reads a language's whole dictionary when the [I18nRuntime] store has not loaded it. Null in the app; tests
/// install a reader of assets/i18n (test/flutter_test_config.dart), so code that renders copy without preparing a
/// language sees the same text the compiled-in tables gave.
@visibleForTesting
Map<String, String>? Function(String lang)? debugCopyDictionarySource;

const List<String> _fallbackLanguages = ['en', 'az'];

String? _entry(String key, String lang) {
  final store = I18nRuntime.instance.store;
  final value = store.lookup(key, lang);
  if (value != null || store.isSeeded(lang)) return value;
  return debugCopyDictionarySource?.call(lang)?[key];
}

/// A flat generated table (`@copy.<section>.<key>`).
@immutable
class CopyTable {
  const CopyTable(this.section);

  /// `community.moderation`, `moderator`, ...
  final String section;

  /// The non-empty text of [key] in [lang], else in English, else in Azerbaijani; null when no available dictionary
  /// has it. [lang] must be normalized.
  String? lookup(String key, String lang) {
    final full = '$kCopyKeyPrefix$section.$key';
    final own = _entry(full, lang);
    if (own != null && own.isNotEmpty) return own;
    for (final fallback in _fallbackLanguages) {
      if (fallback == lang) continue;
      final value = _entry(full, fallback);
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }
}

/// A generated nested pack (`@copy.<section>.<leaf path>`), rebuilt per language into unmodifiable maps and lists
/// (`Map<String, String>` / `List<String>` where every value is a string, like the const literals they replace).
@immutable
class CopyPack {
  const CopyPack(this.section);

  /// `pregnancyloss`, `recovery`, ...
  final String section;

  /// The pack of [lang], else of English, else of Azerbaijani (the first whose dictionary is available and has it),
  /// with the language it came from; null when none has it.
  ({String language, Map<String, Object?> data})? resolve(String lang) {
    for (final candidate in [lang, ..._fallbackLanguages]) {
      final data = _pack(section, candidate);
      if (data != null) return (language: candidate, data: data);
    }
    return null;
  }

  /// [resolve]'s data; an empty map when no dictionary has the pack.
  Map<String, Object?> of(String lang) => resolve(lang)?.data ?? const <String, Object?>{};
}

Object? _cacheStore;
int _cacheRevision = -1;
final Map<String, Map<String, String>?> _dictionaries = {};
final Map<String, Map<String, Object?>?> _packs = {};

Map<String, Object?>? _pack(String section, String lang) {
  final store = I18nRuntime.instance.store;
  if (!identical(_cacheStore, store) || _cacheRevision != store.revision.value) {
    _cacheStore = store;
    _cacheRevision = store.revision.value;
    _dictionaries.clear();
    _packs.clear();
  }
  final id = '$lang\u0000$section';
  if (_packs.containsKey(id)) return _packs[id];
  final dictionary = _dictionaries.putIfAbsent(
      lang, () => store.isSeeded(lang) ? store.dictionary(lang) : debugCopyDictionarySource?.call(lang));
  return _packs[id] = dictionary == null ? null : buildCopyPack(dictionary, '$kCopyKeyPrefix$section.');
}

final RegExp _segment = RegExp(r'^([^\[\]]+)((?:\[\d+\])*)$');
final RegExp _index = RegExp(r'\[(\d+)\]');

/// Rebuilds the nested value from the entries of [dictionary] under [prefix] (null when there are none). Map order is
/// the entry order.
@visibleForTesting
Map<String, Object?>? buildCopyPack(Map<String, String> dictionary, String prefix) {
  final root = <String, Object?>{};
  var found = false;
  dictionary.forEach((key, value) {
    if (!key.startsWith(prefix)) return;
    found = true;
    final segments = key.substring(prefix.length).split('.');
    Object container = root;
    for (var s = 0; s < segments.length; s++) {
      final match = _segment.firstMatch(segments[s]);
      if (match == null) throw FormatException('COPY_PACK_PATH', key);
      final steps = <Object>[match[1]!, for (final m in _index.allMatches(match[2]!)) int.parse(m[1]!)];
      for (var i = 0; i < steps.length; i++) {
        final last = s == segments.length - 1 && i == steps.length - 1;
        final next = i + 1 < steps.length ? steps[i + 1] : null;
        Object? create() => last ? value : (next is int ? <Object?>[] : <String, Object?>{});
        final step = steps[i];
        if (step is String) {
          final map = container as Map<String, Object?>;
          container = (map[step] ??= create())!;
        } else {
          final list = container as List<Object?>;
          final index = step as int;
          while (list.length <= index) {
            list.add(null);
          }
          container = (list[index] ??= create())!;
        }
      }
    }
  });
  if (!found) return null;
  return Map<String, Object?>.unmodifiable({for (final e in root.entries) e.key: _freeze(e.value)});
}

/// Unmodifiable copy with the element types a const literal of the same values would have.
Object _freeze(Object? node) {
  if (node is String) return node;
  if (node is List<Object?>) {
    final items = [for (final item in node) _freeze(item)];
    if (items.every((v) => v is String)) return List<String>.unmodifiable(items);
    if (items.every((v) => v is List<String>)) return List<List<String>>.unmodifiable(items);
    if (items.every((v) => v is Map<String, String>)) return List<Map<String, String>>.unmodifiable(items);
    if (items.every((v) => v is Map)) return List<Map<String, Object>>.unmodifiable(items.map((v) => (v as Map).cast<String, Object>()));
    return List<Object>.unmodifiable(items);
  }
  if (node is Map<String, Object?>) {
    final entries = {for (final e in node.entries) e.key: _freeze(e.value)};
    if (entries.values.every((v) => v is String)) return Map<String, String>.unmodifiable(entries);
    return Map<String, Object>.unmodifiable(entries);
  }
  throw FormatException('COPY_PACK_HOLE', '$node');
}
