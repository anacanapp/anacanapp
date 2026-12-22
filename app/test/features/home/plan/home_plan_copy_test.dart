// Ported from: (Flutter-only) the @copy.home.plan.* dictionary entries written by
// app/tool/home/gen_home_plan_copy.mjs: the az entries match the Dart defaults, English has no em dash, lookups fall
// back to English, then to the Azerbaijani default.
import 'dart:convert';
import 'dart:io';

import 'package:anacan/features/home/bump/pregnancy_milestones.dart';
import 'package:anacan/features/home/plan/home_plan_copy.dart';
import 'package:flutter_test/flutter_test.dart';

import '../home_test_support.dart';

Map<String, String> _dict(String lang) => {
  for (final e in (jsonDecode(File('assets/i18n/$lang.json').readAsStringSync()) as Map).entries)
    if ((e.key as String).startsWith('@copy.home.plan.')) (e.key as String).substring('@copy.home.plan.'.length): e.value as String,
};

void main() {
  test('az, en and ru carry the same keys', () {
    final az = _dict('az');
    expect(az, isNotEmpty, reason: 'run node app/tool/home/gen_home_plan_copy.mjs');
    expect(_dict('en').keys.toSet(), az.keys.toSet());
    expect(_dict('ru').keys.toSet(), az.keys.toSet());
  });

  test('the az dictionary text of every milestone equals its Dart default ([VERIFY] list)', () {
    final az = _dict('az');
    for (final m in kPregnancyMilestones) {
      expect(az['ms_${m.id}_title'], m.titleAz, reason: m.id);
      expect(az['ms_${m.id}_sub'], m.subAz, reason: m.id);
    }
  });

  test('no em dash in the English copy', () {
    for (final e in _dict('en').entries) {
      expect(e.value.contains('\u2014'), isFalse, reason: e.key);
    }
  });

  test('lookups: own language, else English, else the Azerbaijani default; placeholders filled', () async {
    await installRealI18n(languages: ['az', 'en', 'ru', 'de']);
    expect(homePlanText('plan_left', '{n} addım qalıb', {'n': 2}), '2 addım qalıb');
    await installRealI18n(active: 'ru', languages: ['en', 'ru']);
    expect(homePlanText('plan_title', 'Bu günün planı'), 'План на сегодня');
    await installRealI18n(active: 'en', languages: ['en']);
    expect(homePlanText('plan_left', '{n} addım qalıb', {'n': 3}), '3 steps left');
    expect(homePlanText('no_such_key', 'Defolt'), 'Defolt');
    await installRealI18n(active: 'de', languages: ['en', 'de']);
    expect(homePlanText('cheer_title', 'Möhtəşəm!'), 'Amazing!');
  });
}
