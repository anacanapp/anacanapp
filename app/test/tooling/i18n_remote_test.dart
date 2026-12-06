// Ported from: (Flutter-only guard, no vitest file) app/tool/i18n/remote_packs.mjs + lib/core/i18n/i18n_files.dart.
//
// Only the core languages (az, en, ru, tr) and the shared files the app reads are bundled; every other language
// file is downloaded from https://app.anacan.az/app-i18n/ through assets/i18n/_remote.json. This test fails when
// _remote.json no longer matches the files on disk, or when pubspec.yaml bundles a different set.
// Paths are relative to app/ (flutter test runs there).
import 'dart:convert';
import 'dart:io';

import 'package:anacan/core/i18n/i18n_files.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

const _fix = 'run `node app/tool/i18n/remote_packs.mjs` (from the repository root) and upload app/build/app-i18n/';
const _sharedBundled = {'followup36-content.json', 'parenting-sources.json'};
const _tooling = {'_inline_index.json', '_manifest.json', '_remote.json'};

List<String> _i18nFiles() =>
    Directory(kI18nAssetDirectory)
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n.endsWith('.json'))
        .toList()
      ..sort();

bool _bundledName(String name) {
  if (_sharedBundled.contains(name)) return true;
  final lang = i18nFileLanguage(name);
  return lang != null && kBundledI18nLanguages.contains(lang);
}

void main() {
  test('every language file is classified (bundled, remote or tooling)', () {
    final unknown = [
      for (final name in _i18nFiles())
        if (!_tooling.contains(name) && !_sharedBundled.contains(name) && i18nFileLanguage(name) == null) name,
    ];
    expect(unknown, isEmpty, reason: 'classify these in app/tool/i18n/remote_packs.mjs and this test');
  });

  test('_remote.json matches the language files on disk', () {
    final manifest = parseRemoteI18nManifest(File(kRemoteI18nManifestAsset).readAsStringSync());
    final expected = [
      for (final name in _i18nFiles())
        if (!_tooling.contains(name) && !_bundledName(name)) name,
    ];
    final problems = <String>[];
    if (jsonEncode(manifest.keys.toList()..sort()) != jsonEncode(expected)) {
      problems.add(
        'files: ${manifest.keys.toSet().difference(expected.toSet())} extra, '
        '${expected.toSet().difference(manifest.keys.toSet())} missing',
      );
    }
    for (final name in expected) {
      final entry = manifest[name];
      if (entry == null) continue;
      final bytes = File('$kI18nAssetDirectory/$name').readAsBytesSync();
      final sha = sha256.convert(bytes).toString();
      final file = '${name.substring(0, name.length - 5)}.${sha.substring(0, 16)}.json.gz';
      if (entry.sha256 != sha || entry.bytes != bytes.length || entry.file != file) problems.add('$name changed');
    }
    expect(problems, isEmpty, reason: '_remote.json is stale: $_fix\n${problems.join('\n')}');
  });

  test('pubspec.yaml bundles exactly the core language files, the shared files and _remote.json', () {
    final pubspec = File('pubspec.yaml').readAsLinesSync();
    final listed = [
      for (final line in pubspec)
        if (RegExp(r'^\s+- assets/i18n/').hasMatch(line)) line.trim().substring(2).trim(),
    ];
    expect(listed, isNot(contains('assets/i18n/')), reason: 'the whole directory must not be bundled');
    final expected = {
      for (final name in _i18nFiles())
        if (_bundledName(name)) '$kI18nAssetDirectory/$name',
      kRemoteI18nManifestAsset,
    };
    expect(listed.toSet(), expected);
    expect(listed, hasLength(expected.length));
  });

  test('lib/ never loads the tooling files', () {
    final offenders = [
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')))
        if (RegExp(r'_inline_index\.json|_manifest\.json').hasMatch(file.readAsStringSync())) file.path,
    ];
    expect(offenders, isEmpty);
  });
}
