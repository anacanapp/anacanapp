// Flutter-only (no React counterpart): ranking of the global search.
import 'package:anacan/design/design.dart';
import 'package:anacan/features/search/search_logic.dart';
import 'package:anacan/features/tools/hub/hub_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/i18n_fakes.dart';

HubTool tool(String id, String name, {String description = '', List<String>? stages}) =>
    HubTool(id: id, name: name, description: description, icon: AIcons.wrench, stages: stages);

Map<String, dynamic> post(String slug, String title, {List<String> tags = const [], String? stage}) => {
      'slug': slug,
      'title': title,
      'tags': tags,
      'reading_time': 4,
      'life_stage': ?stage,
    };

void main() {
  setUp(installTestI18n);

  group('matchRank', () {
    test('is case, diacritic and Azerbaijani-letter insensitive', () {
      expect(matchRank('sanci', 'Sancı sayğacı'), 0);
      expect(matchRank('AĞLAMA', 'ağlama tərcüməçisi'), 0);
      expect(matchRank('tepik', 'Təpik sayğacı'), 0);
      expect(matchRank('qehve', 'Hamiləlikdə qəhvə'), 1);
    });

    test('orders title prefix, word start, substring, all words, then description / tags', () {
      expect(matchRank('yuxu', 'Yuxu izləyici'), 0);
      expect(matchRank('yuxu', 'Körpə yuxusu'), 1);
      expect(matchRank('uxu', 'Körpə yuxusu'), 2);
      expect(matchRank('izləyici yuxu', 'Yuxu izləyici'), 3);
      expect(matchRank('peyvənd', 'Təqvim', ['Peyvənd cədvəli']), 4);
      expect(matchRank('zzz', 'Yuxu', ['Körpə']), isNull);
      expect(matchRank('   ', 'Yuxu'), isNull);
    });
  });

  group('searchTools', () {
    final tools = [
      tool('mood-diary', 'Əhval gündəliyi', description: 'Yuxu və əhval qeydləri', stages: ['bump', 'mommy']),
      tool('white-noise', 'Ağ küy', description: 'Körpə yuxusu üçün səslər', stages: ['mommy']),
      tool('sleep-training', 'Yuxu təlimi', stages: ['mommy']),
      tool('kick-counter', 'Təpik sayğacı', stages: ['bump']),
    ];

    test('matches localized names and descriptions, name matches first', () {
      expect(searchTools(tools, 'yuxu', lifeStage: 'mommy').map((t) => t.id), ['sleep-training', 'mood-diary', 'white-noise']);
      expect(searchTools(tools, 'tepik', lifeStage: 'bump').map((t) => t.id), ['kick-counter']);
      expect(searchTools(tools, '', lifeStage: 'bump'), isEmpty);
    });

    test('ranks tools of the current stage first (admins see every stage)', () {
      expect(searchTools(tools, 'yuxu', lifeStage: 'bump').map((t) => t.id), ['mood-diary', 'sleep-training', 'white-noise']);
    });

    test('keeps at most the limit', () {
      final many = [for (var i = 0; i < 10; i++) tool('t$i', 'Yuxu $i')];
      expect(searchTools(many, 'yuxu'), hasLength(kSearchToolLimit));
    });
  });

  group('searchArticles', () {
    test('matches titles and tags, skips posts without a slug, stage posts first', () {
      final posts = [
        post('coffee-mommy', 'Əmizdirmə və qəhvə', stage: 'mommy'),
        post('coffee-bump', 'Hamiləlikdə qəhvə: nə qədər olar?', stage: 'bump'),
        post('tagged', 'Səhər içkiləri', tags: ['Qəhvə'], stage: 'bump'),
        post('', 'Qəhvə (draft)'),
        post('other', 'Peyvənd təqvimi', stage: 'mommy'),
      ];
      expect(searchArticles(posts, 'qehve', lifeStage: 'bump').map((p) => p['slug']), ['coffee-bump', 'tagged', 'coffee-mommy']);
      expect(searchArticles(posts, 'qəhvə').map((p) => p['slug']), ['coffee-mommy', 'coffee-bump', 'tagged']);
    });
  });

  test('suggestions are the prototype terms in Azerbaijani', () {
    expect(searchSuggestions(), ['təpik', 'qəhvə', 'sancı', 'yuxu', 'peyvənd', 'ad', 'təzyiq']);
    expect(searchText('ask_about', '«{query}» haqqında soruş', vars: {'query': 'qəhvə'}), '«qəhvə» haqqında soruş');
  });
}
