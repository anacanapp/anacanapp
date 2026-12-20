import 'package:flutter_test/flutter_test.dart';
import 'package:rova/data/repo.dart';
import 'package:rova/data/seed.dart';
import 'package:rova/logic/brief.dart';
import 'package:rova/logic/dates.dart';
import 'package:rova/logic/forecast.dart';
import 'package:rova/logic/notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Same fixture as rova/backend/test/api.check.ts: both forecasts must agree.
  test('personal forecast matches the backend', () {
    final txns = [
      {'id': '1', 'date': '2026-12-05', 'amount': 300, 'category': 'groceries'},
      {'id': '2', 'date': '2026-12-10', 'amount': 600, 'category': 'child'},
      {'id': '3', 'date': '2026-11-25', 'amount': 300, 'category': 'restaurant'},
      {'id': '4', 'date': '2026-12-12', 'amount': 17, 'category': 'subscription'},
      {'id': '5', 'date': '2026-12-12', 'amount': 5000, 'income': true},
    ];
    final subs = [
      {'id': 's1', 'name': 'Netflix', 'amount': 26, 'day': 23, 'active': true},
      {'id': 's2', 'name': 'Canva', 'amount': 22, 'day': 27, 'active': true, 'used': false},
      {'id': 's3', 'name': 'Old', 'amount': 99, 'day': 25, 'active': false},
      {'id': 's4', 'name': 'Past', 'amount': 10, 'day': 3, 'active': true},
    ];
    final bills = [
      {'id': 'b1', 'name': 'Dayə', 'amount': 400, 'day': 25, 'active': true},
    ];
    final f = personalForecast(DateTime(2026, 12, 20), 3800, txns, subs, bills);
    expect(f.spent, 917);
    expect(f.daysLeft, 11);
    expect(f.subsRest, 48);
    expect(f.billsRest, 400);
    expect(f.avgDaily, 40);
    expect(f.need, 888);
    expect(f.projected, 917 + 888);
    expect(f.overBudget, 917 + 888 - 3800);
    expect(f.unusedSubs.map((x) => x.name), ['Canva']);
    expect(f.nextMonth, ((58 + 400 + 40 * 31) / 10).round() * 10);
    expect(f.dailySpend.length, 11);
    expect(f.dailySpend[2], 40 + 26); // the 23rd
  });

  test('business forecast matches the backend', () {
    final biz = [
      {'id': 'parla', 'name': 'Parla', 'cash': 10000},
    ];
    final flows = [
      {'id': '1', 'biz': 'parla', 'date': '2026-12-22', 'amount': 12000, 'dir': 'out'},
      {'id': '2', 'biz': 'parla', 'date': '2026-12-28', 'amount': 8000, 'dir': 'in', 'sure': false, 'note': 'Grant'},
    ];
    final base = bizForecast(DateTime(2026, 12, 20), biz, flows, Scenario.base);
    expect(base.items.first.endCash, 10000 - 12000 + 6800);
    expect(base.items.first.low.date, '2026-12-22');
    expect(base.items.first.low.cash, -2000);
    expect(base.items.first.risks.any((r) => r.contains('mənfiyə')), isTrue);
    final cautious = bizForecast(DateTime(2026, 12, 20), biz, flows, Scenario.cautious);
    expect(cautious.items.first.endCash, 10000 - 12000 + 4000);
    expect(base.total.daily.length, 12);
  });

  test('formatting', () {
    expect(groupNum(2130), '2\u00A0130');
    expect(groupNum(-48480), '−48\u00A0480');
    expect(money(272520), '272\u00A0520\u00A0₼');
    expect(dec(5.8), '5,8');
    expect(inRange(DateTime(2026, 1, 1, 19), '18:00', '20:30'), isTrue);
    expect(inRange(DateTime(2026, 1, 1, 2), '23:00', '07:00'), isTrue);
    expect(inRange(DateTime(2026, 1, 1, 12), '23:00', '07:00'), isFalse);
    expect(inTime(DateTime(2026, 1, 1, 10), DateTime(2026, 1, 1, 9, 25)), '35 dəq sonra');
  });

  test('sample data, brief and reminders', () async {
    SharedPreferences.setMockInitialValues({});
    final s = AppState();
    await s.init();
    await s.startLocal();
    await s.saveProfile(s.profile.copyWith({'name': 'Türkan', 'address': 'Türkan xanım', 'budget': 3800, 'onboarded': true, 'childName': 'Oğlum'}));
    for (final b in defaultBusinesses()) {
      await s.upsert('businesses', b);
    }
    await s.loadSamples();
    expect(s.list('events'), isNotEmpty);
    final now = DateTime.now();
    final brief = morningBrief(s, DateTime(now.year, now.month, now.day, 6, 0));
    expect(brief, contains('Türkan xanım'));
    expect(brief, contains('İlki 07:00-da'));
    final plan = Notifier.instance.plan(s, DateTime(now.year, now.month, now.day, 6, 0));
    expect(plan.length, lessThanOrEqualTo(60));
    expect(plan.any((p) => p.body.contains('İnvestor zəngi')), isTrue);
    expect(plan.map((p) => p.id).toSet().length, plan.length, reason: 'ids must be unique');
    // writes persist across restarts
    final again = AppState();
    await again.init();
    expect(again.mode, AppMode.local);
    expect(again.list('events').length, s.list('events').length);
  });
}
