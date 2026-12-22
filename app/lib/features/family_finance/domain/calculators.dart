// Ported from: the "Ailə maliyyəsi" v4 prototype (index.v4.html `T`: the 8 calculators and `SEC` / `SECR`)
//
// Pure calculator maths. Inputs are the raw field texts keyed like the prototype's `V` (`inc`, `fix`, ... `pF`);
// [ffNum] reads them. Nothing here is a rate or price of a real product: every amount and percentage is typed by the
// user. The fields start empty (see [kFfCalcDefaults]); only durations and choices keep the prototype's values.
import 'dart:math' as math;

import 'money.dart' show ffNum, ffRound;

/// Calculator ids in hub order (`TOOLS`).
const List<String> kFfCalcIds = ['budget', 'baby', 'emerg', 'goal', 'grow', 'inst', 'price', 'sec'];

/// Starting field values. The prototype filled every field with sample amounts and rates (income 1500, 5 % interest,
/// 660 instalment total, ...); those are not sourced, so money and percentage fields start empty here and the user
/// types their own numbers. Durations and the selected chips keep the prototype's values.
const Map<String, String> kFfCalcDefaults = {
  'inc': '', 'fix': '', 'bab': '', 'flex': '',
  'b1': '', 'b2': '', 'b3': '', 'b4': '', 'b5': '', 'b6': '',
  'eE': '', 'eM': '3', 'eS': '', 'eC': '',
  'gN': 'Bağça', 'gT': '', 'gM': '24', 'gS': '', 'gR': '',
  'wD': '', 'wY': '10', 'wR': '',
  'iP': '', 'iN': '12', 'iT': '',
  'pM': '', 'pH': '', 'pW': '', 'pO': '', 'pG': '', 'pF': '',
};

double _n(Map<String, String> v, String k) => ffNum(v[k]);

/// `budget`: income minus the three spending groups.
({double remaining, List<double> parts, List<double> widths, List<int> percents, double suggestion}) ffBudget(Map<String, String> v) {
  final inc = _n(v, 'inc');
  final p = [_n(v, 'fix'), _n(v, 'bab'), _n(v, 'flex')];
  final spent = p.fold(0.0, (s, x) => s + x);
  final r = inc - spent;
  final base = math.max(inc, spent) == 0 ? 1.0 : math.max(inc, spent);
  final vals = [...p, math.max(r, 0.0)];
  return (
    remaining: r,
    parts: vals,
    widths: [for (final x in vals) x / base],
    percents: [for (final x in vals) inc != 0 ? ffRound(x / inc * 100) : 0],
    suggestion: r * 0.3,
  );
}

/// `baby`: monthly baby costs by group. (The prototype showed 1 ₼ when every field was empty: its total fell back to
/// 1 for the division; the shown total here is the real sum.)
({double total, double yearly, List<double> values, List<int> percents, List<double> widths}) ffBabyCosts(Map<String, String> v) {
  final values = [for (final k in const ['b1', 'b2', 'b3', 'b4', 'b5', 'b6']) _n(v, k)];
  final total = values.fold(0.0, (s, x) => s + x);
  final t = total == 0 ? 1.0 : total;
  final mx = values.reduce(math.max) == 0 ? 1.0 : values.reduce(math.max);
  return (
    total: total,
    yearly: total * 12,
    values: values,
    percents: [for (final x in values) ffRound(x / t * 100)],
    widths: [for (final x in values) x / mx],
  );
}

/// `emerg`: target = monthly basics × months.
({double target, double gap, int months, double progress}) ffEmergency(Map<String, String> v) {
  final tg = _n(v, 'eE') * _n(v, 'eM');
  final gap = math.max(tg - _n(v, 'eS'), 0.0);
  final per = _n(v, 'eC');
  return (
    target: tg,
    gap: gap,
    months: per > 0 ? (gap / per).ceil() : 0,
    progress: tg != 0 ? math.min(_n(v, 'eS') / tg, 1.0) : 0,
  );
}

/// `goal`: monthly saving needed for a target, with an optional yearly rate the user types.
({double perMonth, double savedShare, double depositShare, double interestShare, bool withRate}) ffSavingsGoal(Map<String, String> v) {
  final g = _n(v, 'gT'), m = math.max(_n(v, 'gM'), 1.0), s0 = _n(v, 'gS'), r = _n(v, 'gR') / 1200;
  double pm;
  if (r > 0) {
    final grow = math.pow(1 + r, m).toDouble();
    pm = (g - s0 * grow) * r / (grow - 1);
  } else {
    pm = (g - s0) / m;
  }
  pm = math.max(pm, 0);
  final dep = s0 + pm * m, interest = math.max(g - dep, 0.0);
  double share(double x) => g > 0 ? (x / g).clamp(0.0, 1.0) : 0;
  return (perMonth: pm, savedShare: share(s0), depositShare: share(pm * m), interestShare: share(interest), withRate: r > 0);
}

/// One year of [ffGrowth]: what was put in and the balance.
typedef FfGrowthYear = ({int year, double invested, double balance});

/// `grow`: a monthly amount compounded monthly at the yearly rate the user types (1–25 years).
({double invested, double balance, int years, List<FfGrowthYear> shown}) ffGrowth(Map<String, String> v) {
  final d = _n(v, 'wD');
  final y = math.min(math.max(ffRound(_n(v, 'wY')), 1), 25);
  final r = _n(v, 'wR') / 1200;
  var b = 0.0;
  final ys = <FfGrowthYear>[];
  for (var i = 1; i <= y * 12; i++) {
    b = b * (1 + r) + d;
    if (i % 12 == 0) ys.add((year: i ~/ 12, invested: i * d, balance: b));
  }
  final st = (ys.length / 10).ceil();
  final shown = [for (final (i, e) in ys.indexed) if ((i + 1) % st == 0 || i == ys.length - 1) e];
  return (invested: d * y * 12, balance: b, years: y, shown: shown);
}

/// `inst`: instalment vs cash price.
({double monthly, double overpay, String overpayPct, double months}) ffInstalment(Map<String, String> v) {
  final p = _n(v, 'iP'), n = math.max(_n(v, 'iN'), 1.0), total = _n(v, 'iT');
  final ov = total - p;
  return (monthly: total / n, overpay: ov, overpayPct: p != 0 ? (ov / p * 100).toStringAsFixed(1) : '0', months: n);
}

/// `price`: home-business price = (material + labour + extras) × (1 + margin) / (1 − payment fee).
({double price, double material, double labour, double extras, double profit, double fee}) ffPrice(Map<String, String> v) {
  final material = _n(v, 'pM'), labour = _n(v, 'pH') * _n(v, 'pW'), extras = _n(v, 'pO');
  final cost = material + labour + extras;
  final pre = cost * (1 + _n(v, 'pG') / 100);
  final pr = pre / (1 - math.min(_n(v, 'pF'), 90) / 100);
  return (price: pr, material: material, labour: labour, extras: extras, profit: pre - cost, fee: pr - pre);
}

/// `sec`: [answers] true = "Bəli"; null (not answered) counts as not yet.
({int score, int total, int? firstMissing}) ffSecurity(List<bool?> answers) {
  final score = answers.where((a) => a == true).length;
  final miss = answers.indexWhere((a) => a != true);
  return (score: score, total: answers.length, firstMissing: miss < 0 ? null : miss);
}

/// `data-savegoal="emerg"`: the emergency-fund calculator as a goal (`months` 12 when no monthly amount is typed).
({double target, double saved, int months}) ffEmergencyAsGoal(Map<String, String> v) {
  final t = _n(v, 'eE') * _n(v, 'eM'), s = _n(v, 'eS'), c = _n(v, 'eC');
  return (target: t, saved: s, months: c > 0 ? math.max((math.max(t - s, 0) / c).ceil(), 1) : 12);
}

/// `data-savegoal="goal"`.
({double target, double saved, int months}) ffSavingsAsGoal(Map<String, String> v) =>
    (target: _n(v, 'gT'), saved: _n(v, 'gS'), months: math.max(ffRound(_n(v, 'gM')), 1));
