// Flutter-only (no React counterpart): ranking of the global search (v4 prototype sheet `search`).
//
// Pure logic: diacritic-insensitive matching with the Tools hub folding (tools/hub/fold_text.dart, so "sanci"
// finds "Sancı sayğacı" and "aglama" finds "Ağlama"), title matches before description / tag matches, items of the
// current stage before the rest. The widget (global_search_sheet.dart) feeds it the hub tiles and blog posts.
import 'package:flutter/foundation.dart';

import '../home/dashboard/recent_blog_posts.dart' show blogMatchesStage;
import '../tools/hub/fold_text.dart';
import '../tools/hub/hub_model.dart';
import 'search_copy.g.dart';
import '../../core/i18n/tr.dart' show currentLanguage;

/// Most tools listed under "Alətlər" (the prototype shows 6).
const int kSearchToolLimit = 6;

/// Most articles listed under "Məqalələr".
const int kSearchArticleLimit = 8;

/// Text of the search sheet: the active language's `@copy.search.<key>`, else English, else the Azerbaijani [az].
String searchText(String key, String az, {Map<String, Object?> vars = const {}}) {
  var text = kSearchCopy.lookup(key, currentLanguage()) ?? az;
  vars.forEach((name, value) => text = text.split('{$name}').join('$value'));
  return text;
}

/// The "Tez-tez axtarılır" pills: (copy key, Azerbaijani default).
const List<(String, String)> kSearchSuggestionKeys = [
  ('term_kick', 'təpik'),
  ('term_coffee', 'qəhvə'),
  ('term_contraction', 'sancı'),
  ('term_sleep', 'yuxu'),
  ('term_vaccine', 'peyvənd'),
  ('term_name', 'ad'),
  ('term_pressure', 'təzyiq'),
];

/// The suggestion pills in the active language.
List<String> searchSuggestions() => [for (final (key, az) in kSearchSuggestionKeys) searchText(key, az)];

/// Match rank of [title] / [extra] for [query]: 0 title starts with the query, 1 a title word starts with it,
/// 2 the title contains it, 3 every query word is in the title, 4 every query word is in title + extra; null = no
/// match. Text is folded with [foldText] (case, diacritics, Azerbaijani letters, punctuation).
@visibleForTesting
int? matchRank(String query, String title, [Iterable<String> extra = const []]) {
  final q = foldText(query);
  if (q.isEmpty) return null;
  final t = foldText(title);
  if (t.startsWith(q)) return 0;
  if (t.contains(' $q')) return 1;
  if (t.contains(q)) return 2;
  final words = q.split(' ');
  if (words.every(t.contains)) return 3;
  final all = '$t ${foldText(extra.join(' '))}';
  if (words.every(all.contains)) return 4;
  return null;
}

List<T> _ranked<T>(Iterable<T> items, int? Function(T item) rank, bool Function(T item) inStage, int limit) {
  final scored = <(int, int, int, T)>[];
  var i = 0;
  for (final item in items) {
    final r = rank(item);
    if (r != null) scored.add((inStage(item) ? 0 : 1, r, i, item));
    i++;
  }
  scored.sort((a, b) {
    if (a.$1 != b.$1) return a.$1 - b.$1;
    if (a.$2 != b.$2) return a.$2 - b.$2;
    return a.$3 - b.$3;
  });
  return [for (final s in scored.take(limit)) s.$4];
}

/// Whether [tool] is meant for [lifeStage] (no stage list = every stage).
bool toolInStage(HubTool tool, String? lifeStage) => tool.stages == null || tool.stages!.contains(lifeStage ?? '');

/// The tools of the stage that match [query] by localized name or description; tools of [lifeStage] first (admins
/// see every stage's tools), then by match quality, then hub order.
List<HubTool> searchTools(List<HubTool> tools, String query, {String? lifeStage, int limit = kSearchToolLimit}) =>
    _ranked(tools, (t) => matchRank(query, t.name, [t.description]), (t) => toolInStage(t, lifeStage), limit);

/// The blog posts whose localized title (or tags) match [query]; posts of [lifeStage] first.
List<Map<String, dynamic>> searchArticles(List<Map<String, dynamic>> posts, String query,
        {String? lifeStage, int limit = kSearchArticleLimit}) =>
    _ranked(
      posts.where((p) => '${p['slug'] ?? ''}'.isNotEmpty),
      (p) => matchRank(query, '${p['title'] ?? ''}', [
        for (final tag in (p['tags'] is List ? p['tags'] as List : const [])) '$tag',
      ]),
      (p) => lifeStage == null || blogMatchesStage(p, lifeStage),
      limit,
    );
