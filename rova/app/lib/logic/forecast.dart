// Finance forecasts. Mirrors rova/backend/lambda/forecast.ts; keep the two in step.
import '../data/models.dart';
import 'dates.dart';

int daysInMonth(int y, int m) => DateTime(y, m + 1, 0).day;
int _round10(double v) => (v / 10).round() * 10;
const _fixed = {'subscription', 'bill'};

class Due {
  Due(this.name, this.amount, this.day, {this.used = true, this.item});
  final String name;
  final double amount;
  final int day;
  final bool used;
  final Item? item;
}

class PersonalForecast {
  PersonalForecast({
    required this.spent,
    required this.budget,
    required this.daysLeft,
    required this.upcomingSubs,
    required this.upcomingBills,
    required this.subsRest,
    required this.billsRest,
    required this.avgDaily,
    required this.variableRest,
    required this.need,
    required this.needLow,
    required this.needHigh,
    required this.projected,
    required this.overBudget,
    required this.nextMonth,
    required this.monthlySubs,
    required this.unusedSubs,
    required this.byCategory,
    required this.dailySpend,
  });
  final double spent, budget, subsRest, billsRest, avgDaily, variableRest, need, projected, overBudget, monthlySubs;
  final int daysLeft, needLow, needHigh, nextMonth;
  final List<Due> upcomingSubs, upcomingBills, unusedSubs;
  final Map<String, double> byCategory;

  /// Expected outflow for each remaining day of the month (index 0 = tomorrow).
  final List<double> dailySpend;
}

PersonalForecast personalForecast(DateTime todayDt, double budget, List<Item> txns, List<Item> subs, List<Item> bills) {
  final today = ymd(todayDt);
  final y = todayDt.year, m = todayDt.month, d = todayDt.day;
  final dim = daysInMonth(y, m);
  final monthKey = today.substring(0, 7);
  final personal = txns.where((t) => t['income'] != true && (str(t['scope']).isEmpty || t['scope'] == 'personal')).toList();

  final thisMonth = personal.where((t) {
    final dt = str(t['date']);
    return dt.length >= 10 && dt.substring(0, 7) == monthKey && dt.substring(0, 10).compareTo(today) <= 0;
  }).toList();
  final spent = thisMonth.fold<double>(0, (a, t) => a + numOf(t['amount']));
  final byCategory = <String, double>{};
  for (final t in thisMonth) {
    final c = str(t['category']).isEmpty ? 'other' : str(t['category']);
    byCategory[c] = (byCategory[c] ?? 0) + numOf(t['amount']);
  }

  final from = ymd(todayDt.subtract(const Duration(days: 29)));
  final variable = personal.where((t) {
    final dt = str(t['date']);
    if (dt.length < 10) return false;
    final day = dt.substring(0, 10);
    return day.compareTo(from) >= 0 && day.compareTo(today) <= 0 && !_fixed.contains(str(t['category']));
  });
  final avgDaily = variable.fold<double>(0, (a, t) => a + numOf(t['amount'])) / 30;
  final daysLeft = dim - d;

  int dueDay(Item x) => numOf(x['day']).round().clamp(1, dim);
  final activeSubs = subs.where((x) => x['active'] != false).toList();
  final activeBills = bills.where((x) => x['active'] != false).toList();
  final upcomingSubs = activeSubs
      .where((x) => dueDay(x) > d)
      .map((x) => Due(str(x['name']), numOf(x['amount']), dueDay(x), used: x['used'] != false, item: x))
      .toList()
    ..sort((a, b) => a.day.compareTo(b.day));
  final upcomingBills = activeBills
      .where((x) => dueDay(x) > d)
      .map((x) => Due(str(x['name']), numOf(x['amount']), dueDay(x), item: x))
      .toList()
    ..sort((a, b) => a.day.compareTo(b.day));
  final subsRest = upcomingSubs.fold<double>(0, (a, x) => a + x.amount);
  final billsRest = upcomingBills.fold<double>(0, (a, x) => a + x.amount);
  final variableRest = avgDaily * daysLeft;
  final need = subsRest + billsRest + variableRest;
  final projected = spent + need;

  final nmY = m == 12 ? y + 1 : y, nmM = m == 12 ? 1 : m + 1;
  final monthlySubs = activeSubs.fold<double>(0, (a, x) => a + numOf(x['amount']));
  final monthlyBills = activeBills.fold<double>(0, (a, x) => a + numOf(x['amount']));
  final nextMonth = monthlySubs + monthlyBills + avgDaily * daysInMonth(nmY, nmM);

  final daily = List<double>.generate(daysLeft, (i) {
    final day = d + 1 + i;
    final fixed = [...upcomingSubs, ...upcomingBills].where((x) => x.day == day).fold<double>(0, (a, x) => a + x.amount);
    return avgDaily + fixed;
  });

  return PersonalForecast(
    spent: spent.roundToDouble(),
    budget: budget,
    daysLeft: daysLeft,
    upcomingSubs: upcomingSubs,
    upcomingBills: upcomingBills,
    subsRest: subsRest.roundToDouble(),
    billsRest: billsRest.roundToDouble(),
    avgDaily: (avgDaily * 10).round() / 10,
    variableRest: variableRest.roundToDouble(),
    need: need.roundToDouble(),
    needLow: _round10(subsRest + billsRest + variableRest * .85),
    needHigh: _round10(subsRest + billsRest + variableRest * 1.2),
    projected: projected.roundToDouble(),
    overBudget: budget > 0 ? (projected - budget).roundToDouble() : 0,
    nextMonth: _round10(nextMonth),
    monthlySubs: monthlySubs.roundToDouble(),
    unusedSubs: activeSubs
        .where((x) => x['used'] == false)
        .map((x) => Due(str(x['name']), numOf(x['amount']), dueDay(x), used: false, item: x))
        .toList(),
    byCategory: byCategory,
    dailySpend: daily,
  );
}

enum Scenario { cautious, base, optimistic }

const scenarioShare = {Scenario.cautious: .5, Scenario.base: .85, Scenario.optimistic: 1.0};
const scenarioLabel = {Scenario.cautious: 'Ehtiyatlı', Scenario.base: 'Əsas', Scenario.optimistic: 'Optimist'};

class CashPoint {
  CashPoint(this.date, this.cash);
  final String date;
  final double cash;
}

class BizForecast {
  BizForecast({
    required this.biz,
    required this.cash,
    required this.inflow,
    required this.outflow,
    required this.endCash,
    required this.low,
    required this.runwayMonths,
    required this.risks,
    required this.daily,
    required this.flows,
  });
  final Item? biz;
  final double cash, inflow, outflow, endCash;
  final CashPoint low;
  final double? runwayMonths;
  final List<String> risks;
  final List<CashPoint> daily;
  final List<Item> flows; // this month's remaining flows, date order
}

class BizForecastResult {
  BizForecastResult(this.total, this.items);
  final BizForecast total;
  final List<BizForecast> items;
}

BizForecastResult bizForecast(DateTime todayDt, List<Item> businesses, List<Item> flows, Scenario scenario, {String? only}) {
  final today = ymd(todayDt);
  final monthEnd = ymd(DateTime(todayDt.year, todayDt.month + 1, 0));
  final horizon = ymd(todayDt.add(const Duration(days: 30)));
  final share = scenarioShare[scenario]!;
  double weight(Item f) => f['dir'] == 'in' && f['sure'] == false ? share : 1;
  double signed(Item f) => (f['dir'] == 'in' ? 1 : -1) * numOf(f['amount']) * weight(f);
  final days = <String>[];
  for (var dt = dayOnly(todayDt); ymd(dt).compareTo(monthEnd) <= 0; dt = DateTime(dt.year, dt.month, dt.day + 1)) {
    days.add(ymd(dt));
  }

  final items = <BizForecast>[];
  for (final b in businesses) {
    if (only != null && b['id'] != only) continue;
    final mine = flows.where((f) => f['biz'] == b['id']).toList();
    final inMonth = mine.where((f) {
      final d = str(f['date']);
      return d.compareTo(today) >= 0 && d.compareTo(monthEnd) <= 0;
    }).toList()
      ..sort((a, c) => str(a['date']).compareTo(str(c['date'])));
    final inflow = inMonth.where((f) => f['dir'] == 'in').fold<double>(0, (a, f) => a + numOf(f['amount']) * weight(f));
    final outflow = inMonth.where((f) => f['dir'] == 'out').fold<double>(0, (a, f) => a + numOf(f['amount']));
    final cash = numOf(b['cash']);

    var running = cash;
    var low = CashPoint(today, cash);
    final daily = <CashPoint>[];
    for (final day in days) {
      for (final f in inMonth.where((x) => str(x['date']).startsWith(day))) {
        running += signed(f);
      }
      daily.add(CashPoint(day, running.roundToDouble()));
      if (running < low.cash) low = CashPoint(day, running.roundToDouble());
    }

    final next30 = mine.where((f) {
      final d = str(f['date']);
      return d.compareTo(today) >= 0 && d.compareTo(horizon) <= 0;
    });
    final burn = next30.where((f) => f['dir'] == 'out').fold<double>(0, (a, f) => a + numOf(f['amount'])) -
        next30.where((f) => f['dir'] == 'in').fold<double>(0, (a, f) => a + numOf(f['amount']) * weight(f));
    final runway = burn > 0 ? (cash / burn * 10).round() / 10 : null;

    final risks = <String>[];
    if (low.cash < 0) risks.add('Kassa ${dayMonth(DateTime.parse(low.date))} mənfiyə düşür (${groupNum(low.cash)}).');
    if (runway != null && runway < 6) risks.add('Pul təxminən ${dec(runway)} aya çatır.');
    final unsure = inMonth.where((f) => f['dir'] == 'in' && f['sure'] == false).toList();
    if (unsure.isNotEmpty) {
      risks.add('${unsure.length} təsdiqlənməmiş daxilolma: ${unsure.map((f) => str(f['note']).isEmpty ? groupNum(numOf(f['amount'])) : str(f['note'])).join(', ')}.');
    }

    items.add(BizForecast(
      biz: b,
      cash: cash.roundToDouble(),
      inflow: inflow.roundToDouble(),
      outflow: outflow.roundToDouble(),
      endCash: (cash + inflow - outflow).roundToDouble(),
      low: low,
      runwayMonths: runway,
      risks: risks,
      daily: daily,
      flows: inMonth,
    ));
  }

  double sum(double Function(BizForecast) f) => items.fold<double>(0, (a, x) => a + f(x));
  final totalDaily = [
    for (var i = 0; i < days.length; i++) CashPoint(days[i], items.fold<double>(0, (a, x) => a + x.daily[i].cash)),
  ];
  var totalLow = CashPoint(today, sum((x) => x.cash));
  for (final p in totalDaily) {
    if (p.cash < totalLow.cash) totalLow = p;
  }
  final runways = items.map((x) => x.runwayMonths).whereType<double>().toList();
  final allFlows = items.expand((x) => x.flows).toList()..sort((a, c) => str(a['date']).compareTo(str(c['date'])));
  return BizForecastResult(
    BizForecast(
      biz: null,
      cash: sum((x) => x.cash),
      inflow: sum((x) => x.inflow),
      outflow: sum((x) => x.outflow),
      endCash: sum((x) => x.endCash),
      low: totalLow,
      runwayMonths: runways.isEmpty ? null : runways.reduce((a, b) => a < b ? a : b),
      risks: items.expand((x) => x.risks.map((r) => '${str(x.biz?['name'])}: $r')).toList(),
      daily: totalDaily,
      flows: allFlows,
    ),
    items,
  );
}
