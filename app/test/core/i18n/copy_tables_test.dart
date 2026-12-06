// Flutter-only (no React counterpart): the generated copy tables read from the dictionaries
// (lib/core/i18n/copy_tables.dart, app/tool/i18n/copy_tables.mjs).
import 'package:anacan/core/i18n/copy_tables.dart';
import 'package:anacan/core/i18n/i18n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('buildCopyPack rebuilds maps and lists in entry order with literal-like types', () {
    final pack = buildCopyPack({
      'other': 'x',
      '@copy.p.b': 'B',
      '@copy.p.a.z': 'Z',
      '@copy.p.a.y': 'Y',
      '@copy.p.list[1]': 'second',
      '@copy.p.list[0]': 'first',
      '@copy.p.rows[0][0]': 'r00',
      '@copy.p.rows[0][1]': 'r01',
      '@copy.p.items[0].t': 'T0',
      '@copy.p.items[1].t': 'T1',
      '@copy.p.items[1].tags[0]': 'tag',
      '@copy.px.not': 'other pack',
    }, '@copy.p.')!;
    expect(pack.keys, ['b', 'a', 'list', 'rows', 'items']);
    expect((pack['a']! as Map).keys, ['z', 'y']);
    expect(pack['a'], isA<Map<String, String>>());
    expect(pack['list'], ['first', 'second']);
    expect(pack['list'], isA<List<String>>());
    expect(pack['rows'], isA<List<List<String>>>());
    expect(pack['items'], [
      {'t': 'T0'},
      {
        't': 'T1',
        'tags': ['tag'],
      },
    ]);
    expect(() => (pack['list']! as List<String>).add('x'), throwsUnsupportedError);
    expect(buildCopyPack({'other': 'x'}, '@copy.p.'), isNull);
    expect(() => buildCopyPack({'@copy.p.list[1]': 'hole'}, '@copy.p.'), throwsFormatException);
  });

  group('lookups through the store', () {
    late I18nRuntime previous;
    late Map<String, String>? Function(String)? previousSource;
    setUp(() {
      previous = I18nRuntime.instance;
      previousSource = debugCopyDictionarySource;
      debugCopyDictionarySource = null;
      I18nRuntime.instance = I18nRuntime(store: TranslationStore(assets: FileI18nAssetSource('assets/i18n')), prefetchFiles: (_) {});
    });
    tearDown(() {
      I18nRuntime.instance = previous;
      debugCopyDictionarySource = previousSource;
    });

    test('own language, else English, else Azerbaijani; null when no dictionary has the key', () {
      const table = CopyTable('t');
      final store = I18nRuntime.instance.store;
      store.debugMerge('az', {'@copy.t.a': 'az-a', '@copy.t.b': 'az-b', '@copy.t.c': 'az-c'});
      store.debugMerge('en', {'@copy.t.a': 'en-a', '@copy.t.b': 'en-b'});
      store.debugMerge('ru', {'@copy.t.a': 'ru-a', '@copy.t.b': ''});
      expect(table.lookup('a', 'ru'), 'ru-a');
      expect(table.lookup('b', 'ru'), 'en-b'); // empty own value
      expect(table.lookup('c', 'ru'), 'az-c');
      expect(table.lookup('missing', 'ru'), isNull);
    });

    test('packs come from the first loaded language and follow dictionary changes', () async {
      const pack = CopyPack('community.distance.strict');
      expect(pack.resolve('de'), isNull);
      expect(pack.of('de'), isEmpty);
      await I18nRuntime.instance.store.loadLocalSeed('en');
      expect(pack.resolve('de')!.language, 'en'); // de not loaded
      await I18nRuntime.instance.store.loadLocalSeed('de');
      final de = pack.resolve('de')!;
      expect(de.language, 'de');
      expect((de.data['xMinutes']! as List<String>)[5], '5 Minuten');
      expect(identical(pack.of('de'), de.data), isTrue); // cached until the dictionary changes
      I18nRuntime.instance.store.debugMerge('de', {'@copy.community.distance.strict.xMinutes[5]': 'fünf'});
      expect((pack.of('de')['xMinutes']! as List<String>)[5], 'fünf');
    });
  });
}
