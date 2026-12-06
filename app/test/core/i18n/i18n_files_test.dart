// Ported from: (Flutter-only) lib/core/i18n/i18n_files.dart — bundled vs downloaded language files.
import 'dart:convert';
import 'dart:io';

import 'package:anacan/core/i18n/i18n.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Bundle extends CachingAssetBundle {
  _Bundle(this.files);
  final Map<String, List<int>> files;
  final List<String> loads = [];
  @override
  Future<ByteData> load(String key) async {
    loads.add(key);
    final bytes = files[key];
    if (bytes == null) throw StateError('missing $key');
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

String _sha(List<int> bytes) => sha256.convert(bytes).toString();

/// A remote file + its manifest entry (gzip body served as `<base>.<sha16>.json.gz`).
({String name, List<int> json, List<int> gz, Map<String, Object> entry}) _remote(String name, String text) {
  final json = utf8.encode(text);
  final sha = _sha(json);
  final gz = gzip.encode(json);
  return (
    name: name,
    json: json,
    gz: gz,
    entry: {
      'file': '${name.replaceAll('.json', '')}.${sha.substring(0, 16)}.json.gz',
      'sha256': sha,
      'bytes': json.length,
      'gzBytes': gz.length,
    },
  );
}

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('i18n_remote_test'));
  tearDown(() => temp.deleteSync(recursive: true));

  final de = _remote('de.json', '{"hello":"Hallo"}');
  final parentingDe = _remote('parenting.de.json', '{"tips":[]}');
  _Bundle bundle() => _Bundle({
    'assets/i18n/_remote.json': utf8.encode(jsonEncode({de.name: de.entry, parentingDe.name: parentingDe.entry})),
    'assets/i18n/en.json': utf8.encode('{"hello":"Hello"}'),
  });

  I18nFiles files(_Bundle bundle, Map<Uri, List<int>> server, List<Uri> requests, {bool offline = false}) => I18nFiles(
    bundle: bundle,
    directory: () async => temp,
    retryDelay: Duration.zero,
    download: (url, timeout) async {
      requests.add(url);
      if (offline) throw const SocketException('offline');
      final body = server[url];
      // The host answers 200 with index.html for a missing path.
      return Uint8List.fromList(body ?? utf8.encode('<!doctype html><html></html>'));
    },
  );

  Map<Uri, List<int>> server() => {
    Uri.parse('$kRemoteI18nBaseUrl${de.entry['file']}'): de.gz,
    Uri.parse('$kRemoteI18nBaseUrl${parentingDe.entry['file']}'): parentingDe.gz,
  };

  test('file names map to their language', () {
    expect(i18nFileLanguage('de.json'), 'de');
    expect(i18nFileLanguage('parenting.de.json'), 'de');
    expect(i18nFileLanguage('sleep-next.zh.json'), 'zh');
    expect(i18nFileLanguage('solid-food-guide.uk.json'), 'uk');
    expect(i18nFileLanguage('parenting-sources.json'), isNull);
    expect(i18nFileLanguage('_remote.json'), isNull);
  });

  test('bundled files come from the bundle; remote files are downloaded once, verified and kept on device', () async {
    final requests = <Uri>[];
    final b = bundle();
    final loader = files(b, server(), requests);
    expect(utf8.decode(await loader.load('en.json')), '{"hello":"Hello"}');
    expect(requests, isEmpty);

    expect(await loader.load('de.json'), de.json);
    expect(requests, [Uri.parse('https://app.anacan.az/app-i18n/${de.entry['file']}')]);
    expect(loader.downloads.value, 1);
    final stored = File('${temp.path}/${(de.entry['file']! as String).replaceAll('.gz', '')}');
    expect(stored.readAsBytesSync(), de.json, reason: 'the decompressed JSON is stored');

    // A new process reads the device copy without a request.
    final again = files(bundle(), {}, requests);
    expect(await again.load('de.json'), de.json);
    expect(requests, hasLength(1));
    expect(again.downloads.value, 0);
  });

  test('concurrent loads share one download', () async {
    final requests = <Uri>[];
    final loader = files(bundle(), server(), requests);
    final results = await Future.wait([loader.load('de.json'), loader.load('de.json')]);
    expect(results.first, de.json);
    expect(requests, hasLength(1));
  });

  test('a 200 that is not gzip (index.html fallback) or a wrong checksum is rejected after one retry', () async {
    final requests = <Uri>[];
    final loader = files(bundle(), {}, requests);
    await expectLater(loader.load('de.json'), throwsA(isA<I18nFileUnavailable>()));
    expect(requests, hasLength(2));
    expect(temp.listSync(), isEmpty);

    final wrong = server()
      ..[Uri.parse('$kRemoteI18nBaseUrl${de.entry['file']}')] = gzip.encode(utf8.encode('{"hello":"x"}'));
    final tampered = files(bundle(), wrong, requests);
    await expectLater(tampered.load('de.json'), throwsA(isA<I18nFileUnavailable>()));
    expect(temp.listSync(), isEmpty);
  });

  test('a damaged device copy is replaced by a fresh download', () async {
    final requests = <Uri>[];
    File('${temp.path}/${(de.entry['file']! as String).replaceAll('.gz', '')}').writeAsStringSync('garbage');
    final loader = files(bundle(), server(), requests);
    expect(await loader.load('de.json'), de.json);
    expect(requests, hasLength(1));
  });

  test('offline: an older verified copy of the same file is used; otherwise the load fails', () async {
    final requests = <Uri>[];
    await expectLater(
      files(bundle(), server(), requests, offline: true).load('de.json'),
      throwsA(isA<I18nFileUnavailable>()),
    );

    final old = utf8.encode('{"hello":"Hallo (alt)"}');
    File('${temp.path}/de.${_sha(old).substring(0, 16)}.json').writeAsBytesSync(old);
    expect(await files(bundle(), server(), requests, offline: true).load('de.json'), old);

    // Online again: the current version replaces the old copy.
    expect(await files(bundle(), server(), requests).load('de.json'), de.json);
    expect(temp.listSync().map((f) => f.uri.pathSegments.last), [(de.entry['file']! as String).replaceAll('.gz', '')]);
  });

  test('prefetchLanguage downloads every remote file of the language, main dictionary first; never throws', () async {
    final requests = <Uri>[];
    final loader = files(bundle(), server(), requests);
    await loader.prefetchLanguage('de');
    expect(requests.map((u) => u.pathSegments.last), [de.entry['file'], parentingDe.entry['file']]);
    await loader.prefetchLanguage('de'); // already on device: nothing to do
    await loader.prefetchLanguage('en'); // bundled
    expect(requests, hasLength(2));
    await files(bundle(), {}, [], offline: true).prefetchLanguage('fr');
  });

  test('I18nFilesAssetSource decodes main dictionaries through the loader', () async {
    final source = I18nFilesAssetSource(files(bundle(), server(), []));
    expect(await source.load('de'), {'hello': 'Hallo'});
  });
}
