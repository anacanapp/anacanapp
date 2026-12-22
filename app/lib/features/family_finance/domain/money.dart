// Ported from: the "Ailə maliyyəsi" v4 prototype (index.v4.html / money.js, "Mənim pulum": expense log, category
//              limits, savings goals, monthly payment reminders and the monthly report)
//
// Pure logic and the stored JSON shape. The data lives only on this device (data/family_finance_store.dart); the
// JSON keys are the prototype's (`v`, `sample`, `inc`, `lim`, `tx`, `goals`, `bills`). All dates are local
// `YYYY-MM-DD` strings and months `YYYY-MM`, computed from an injected clock.
import 'dart:math' as math;

import 'package:flutter/painting.dart' show Color;

import '../ff_copy.dart';

// ── numbers and dates ──

/// `parseFloat(String(v).replace(',', '.'))`: the leading number of [raw], else 0 (NaN / Infinity read as 0).
double ffNum(Object? raw) {
  final s = '${raw ?? ''}'.trim().replaceFirst(',', '.');
  final m = RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?').firstMatch(s);
  if (m == null) return 0;
  final v = double.tryParse(m[0]!) ?? 0;
  return v.isFinite ? v : 0;
}

/// `Math.round` (halves toward +Infinity).
int ffRound(double x) => x.isFinite ? (x + 0.5).floor() : 0;

/// Digits grouped like `toLocaleString('az-AZ')` (`1.500`, `-1.234.567`).
String ffGroup(int n) {
  final neg = n < 0;
  final s = n.abs().toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write('.');
    out.write(s[i]);
  }
  return neg ? '-$out' : '$out';
}

/// `fm(x)`: rounded AZN amount, `1.500 ₼`.
String ffMoney(double x) => '${ffGroup(x.isFinite ? ffRound(x) : 0)} ₼';

String _pad(int x) => x.toString().padLeft(2, '0');

/// `iso(d)`: `YYYY-MM-DD`.
String ffIso(DateTime d) => '${d.year}-${_pad(d.month)}-${_pad(d.day)}';

/// `YM(d)`: `YYYY-MM`.
String ffYm(DateTime d) => '${d.year}-${_pad(d.month)}';

/// `addM(k)`: the month [k] months from [now].
String ffAddMonths(DateTime now, int k) => ffYm(DateTime(now.year, now.month + k, 1));

/// `monthsTo(ym)`: whole months from this month to [ym] (0 = this month, negative = past).
int ffMonthsTo(String ym, DateTime now) {
  final parts = ym.split('-');
  if (parts.length < 2) return 0;
  final y = int.tryParse(parts[0]) ?? now.year, m = int.tryParse(parts[1]) ?? now.month;
  return (y * 12 + m) - (now.year * 12 + now.month);
}

/// `dim()`: days in the month of [now].
int ffDaysInMonth(DateTime now) => DateTime(now.year, now.month + 1, 0).day;

/// `daysLeft()`: days left in this month, today included.
int ffDaysLeft(DateTime now) => ffDaysInMonth(now) - now.day + 1;

/// `dAgo(n)`.
String ffDaysAgo(DateTime now, int n) => ffIso(DateTime(now.year, now.month, now.day - n));

/// Lower-case Azerbaijani month names (`AY`).
List<String> ffMonthNames() => [
      ffText('ff_month_1', 'yanvar'), ffText('ff_month_2', 'fevral'), ffText('ff_month_3', 'mart'),
      ffText('ff_month_4', 'aprel'), ffText('ff_month_5', 'may'), ffText('ff_month_6', 'iyun'),
      ffText('ff_month_7', 'iyul'), ffText('ff_month_8', 'avqust'), ffText('ff_month_9', 'sentyabr'),
      ffText('ff_month_10', 'oktyabr'), ffText('ff_month_11', 'noyabr'), ffText('ff_month_12', 'dekabr'),
    ];

/// `Cap(s)` (Azerbaijani upper case: i → İ).
String ffCap(String s) {
  if (s.isEmpty) return s;
  final first = s[0] == 'i' ? 'İ' : s[0].toUpperCase();
  return first + s.substring(1);
}

/// `Cap(AY[month - 1])`.
String ffMonthName(int month) => ffCap(ffMonthNames()[(month - 1) % 12]);

/// `ymName(ym)`: `Mart 2027`.
String ffYmName(String ym) {
  final parts = ym.split('-');
  final y = parts.isNotEmpty ? parts[0] : '';
  final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 1 : 1;
  return '${ffMonthName(m)} $y';
}

/// `fd(s)`: `5 mart`.
String ffDayMonth(String date) {
  if (date.length < 10) return date;
  final d = int.tryParse(date.substring(8)) ?? 1, m = int.tryParse(date.substring(5, 7)) ?? 1;
  return '$d ${ffMonthNames()[(m - 1) % 12]}';
}

final math.Random _rnd = math.Random();

/// `uid()`: 7 random base-36 characters.
String ffUid() => List.generate(7, (_) => '0123456789abcdefghijklmnopqrstuvwxyz'[_rnd.nextInt(36)]).join();

// ── categories ──

class FfCategory {
  const FfCategory(this.key, this.color);
  final String key;
  final Color color;

  String get name => switch (key) {
        'erzaq' => ffText('ff_cat_erzaq', 'Ərzaq'),
        'korpe' => ffText('ff_cat_korpe', 'Körpə'),
        'ev' => ffText('ff_cat_ev', 'Ev və kommunal'),
        'neqliyyat' => ffText('ff_cat_neqliyyat', 'Nəqliyyat'),
        'geyim' => ffText('ff_cat_geyim', 'Geyim'),
        _ => ffText('ff_cat_diger', 'Digər'),
      };
}

/// `CATS` in display order.
const List<FfCategory> kFfCategories = [
  FfCategory('erzaq', Color(0xFFD93A40)),
  FfCategory('korpe', Color(0xFFF08A6C)),
  FfCategory('ev', Color(0xFFE0A030)),
  FfCategory('neqliyyat', Color(0xFF4FA36B)),
  FfCategory('geyim', Color(0xFF5B8FD6)),
  FfCategory('diger', Color(0xFF9B7FE0)),
];

/// `CN[k] || CN.diger`.
FfCategory ffCategory(String key) => kFfCategories.firstWhere((c) => c.key == key, orElse: () => kFfCategories.last);

// ── stored data ──

class FfTx {
  FfTx({required this.id, required this.amount, required this.cat, this.note = '', required this.date});
  final String id;
  final double amount;
  final String cat;
  final String note;
  final String date;

  Map<String, Object?> toJson() => {'id': id, 'a': amount, 'c': cat, 'n': note, 'd': date};
  static FfTx? fromJson(Object? j) {
    if (j is! Map) return null;
    final d = '${j['d'] ?? ''}';
    if (d.length < 10) return null;
    return FfTx(id: '${j['id'] ?? ffUid()}', amount: ffNum(j['a']), cat: '${j['c'] ?? 'diger'}', note: '${j['n'] ?? ''}', date: d);
  }
}

class FfDeposit {
  FfDeposit(this.amount, this.date);
  final double amount;
  final String date;
  Map<String, Object?> toJson() => {'a': amount, 'd': date};
}

class FfGoal {
  FfGoal({required this.id, required this.name, required this.target, required this.saved, required this.due, List<FfDeposit>? history})
      : history = history ?? [];
  final String id;
  final String name;
  final double target;
  double saved;
  final String due;
  final List<FfDeposit> history;

  bool get done => saved >= target;

  Map<String, Object?> toJson() => {'id': id, 'n': name, 't': target, 's': saved, 'due': due, 'h': [for (final h in history) h.toJson()]};
  static FfGoal? fromJson(Object? j) {
    if (j is! Map) return null;
    final h = j['h'];
    return FfGoal(
      id: '${j['id'] ?? ffUid()}',
      name: '${j['n'] ?? ''}',
      target: ffNum(j['t']),
      saved: ffNum(j['s']),
      due: '${j['due'] ?? ''}',
      history: [
        if (h is List)
          for (final e in h)
            if (e is Map) FfDeposit(ffNum(e['a']), '${e['d'] ?? ''}'),
      ],
    );
  }
}

class FfBill {
  FfBill({required this.id, required this.name, required this.amount, required this.day, required this.cat, this.kind = 'bill', this.end, Map<String, String>? paid})
      : paid = paid ?? {};
  final String id;
  final String name;
  final double amount;
  final int day;
  final String cat;

  /// `bill` (every month) or `inst` (instalment, ends at [end]).
  final String kind;
  final String? end;

  /// Month (`YYYY-MM`) → id of the expense the "Ödədim" button added.
  final Map<String, String> paid;

  bool get isInstalment => kind == 'inst';

  Map<String, Object?> toJson() =>
      {'id': id, 'n': name, 'a': amount, 'day': day, 'c': cat, 'k': kind, if (end != null) 'end': end, 'paid': paid};
  static FfBill? fromJson(Object? j) {
    if (j is! Map) return null;
    final p = j['paid'];
    return FfBill(
      id: '${j['id'] ?? ffUid()}',
      name: '${j['n'] ?? ''}',
      amount: ffNum(j['a']),
      day: ffNum(j['day']).round().clamp(1, 31).toInt(),
      cat: '${j['c'] ?? 'diger'}',
      kind: j['k'] == 'inst' ? 'inst' : 'bill',
      end: j['end'] is String ? j['end'] as String : null,
      paid: {if (p is Map) for (final e in p.entries) '${e.key}': '${e.value}'},
    );
  }
}

/// The whole "Mənim pulum" record (`D`).
class FfMoneyData {
  FfMoneyData({this.sample = false, this.income = 0, Map<String, double>? limits, List<FfTx>? tx, List<FfGoal>? goals, List<FfBill>? bills})
      : limits = limits ?? {for (final c in kFfCategories) c.key: 0},
        tx = tx ?? [],
        goals = goals ?? [],
        bills = bills ?? [];

  /// Schema version (`v`).
  static const int version = 1;

  bool sample;
  double income;
  final Map<String, double> limits;
  final List<FfTx> tx;
  final List<FfGoal> goals;
  final List<FfBill> bills;

  /// `EMPTY()`.
  factory FfMoneyData.empty() => FfMoneyData();

  double limit(String cat) => limits[cat] ?? 0;

  Map<String, Object?> toJson() => {
        'v': version,
        'sample': sample,
        'inc': income,
        'lim': limits,
        'tx': [for (final t in tx) t.toJson()],
        'goals': [for (final g in goals) g.toJson()],
        'bills': [for (final b in bills) b.toJson()],
      };

  /// Null when [j] is not a v1 record (the caller starts empty).
  static FfMoneyData? fromJson(Object? j) {
    if (j is! Map || j['v'] != version) return null;
    final lim = j['lim'];
    List<T> list<T>(Object? raw, T? Function(Object?) f) => [if (raw is List) for (final e in raw) ?f(e)];
    return FfMoneyData(
      sample: j['sample'] == true,
      income: ffNum(j['inc']),
      limits: {for (final c in kFfCategories) c.key: lim is Map ? ffNum(lim[c.key]) : 0},
      tx: list(j['tx'], FfTx.fromJson),
      goals: list(j['goals'], FfGoal.fromJson),
      bills: list(j['bills'], FfBill.fromJson),
    );
  }

  /// A deep copy (the store replaces its state with a changed copy).
  FfMoneyData copy() => FfMoneyData.fromJson(toJson())!;
}

/// `seed()`: the prototype's illustrative household. Only reachable behind `familyFinanceDemoDataProvider` (off by
/// default): the amounts are sample values, not real prices.
FfMoneyData ffSampleData(DateTime now) {
  final day = now.day;
  FfTx t(double a, String c, String n, int ago) => FfTx(id: ffUid(), amount: a, cat: c, note: n, date: ffDaysAgo(now, math.min(ago, day - 1)));
  FfTx p(double a, String c, String n, int x) => FfTx(id: ffUid(), amount: a, cat: c, note: n, date: ffDaysAgo(now, day - 1 + x));
  final rent = FfTx(id: ffUid(), amount: 400, cat: 'ev', note: ffText('ff_s_rent', 'Kirayə'), date: ffDaysAgo(now, day - 1));
  return FfMoneyData(
    sample: true,
    income: 1500,
    limits: {'erzaq': 350, 'korpe': 200, 'ev': 560, 'neqliyyat': 120, 'geyim': 100, 'diger': 80},
    tx: [
      rent,
      t(62, 'erzaq', ffText('ff_s_tx1', 'Həftəlik bazarlıq'), 1),
      t(18, 'korpe', ffText('ff_s_tx2', 'Bez'), 2),
      t(45, 'erzaq', ffText('ff_s_tx3', 'Market'), 5),
      t(96, 'ev', ffText('ff_s_tx4', 'Kommunal ödənişlər'), 7),
      t(25, 'neqliyyat', ffText('ff_s_tx5', 'Taksi'), 8),
      t(54, 'korpe', ffText('ff_s_tx6', 'Körpə qidası'), 10),
      t(38, 'geyim', ffText('ff_s_tx7', 'Uşaq paltarı'), 12),
      t(70, 'erzaq', ffText('ff_s_tx8', 'Bazarlıq'), 14),
      t(15, 'diger', ffText('ff_s_tx9', 'Hədiyyə qablaşdırması'), 16),
      t(30, 'neqliyyat', ffText('ff_s_tx10', 'Yanacaq'), 17),
      t(42, 'korpe', ffText('ff_s_tx11', 'Gigiyena məhsulları'), 3),
      p(400, 'ev', ffText('ff_s_rent', 'Kirayə'), 30),
      p(240, 'erzaq', ffText('ff_s_tx8', 'Bazarlıq'), 22),
      p(160, 'korpe', ffText('ff_s_tx12', 'Bez və qida'), 18),
      p(104, 'ev', ffText('ff_s_tx4', 'Kommunal ödənişlər'), 20),
      p(70, 'neqliyyat', ffText('ff_cat_neqliyyat', 'Nəqliyyat'), 15),
      p(45, 'geyim', ffText('ff_cat_geyim', 'Geyim'), 10),
      p(60, 'diger', ffText('ff_cat_diger', 'Digər'), 5),
    ],
    goals: [
      FfGoal(id: ffUid(), name: ffText('ff_gname_bagca', 'Bağça'), target: 1200, saved: 300, due: ffAddMonths(now, 18), history: [FfDeposit(300, ffDaysAgo(now, 40))]),
      FfGoal(id: ffUid(), name: ffText('ff_gname_emerg', 'Ehtiyat fondu'), target: 2700, saved: 450, due: ffAddMonths(now, 24), history: [FfDeposit(450, ffDaysAgo(now, 20))]),
    ],
    bills: [
      FfBill(id: ffUid(), name: ffText('ff_s_rent', 'Kirayə'), amount: 400, day: 1, cat: 'ev', paid: {ffYm(now): rent.id}),
      FfBill(id: ffUid(), name: ffText('ff_s_bill2', 'İnternet'), amount: 25, day: 10, cat: 'ev'),
      FfBill(id: ffUid(), name: ffText('ff_s_bill3', 'Mobil rabitə'), amount: 15, day: math.min(now.day + 3, 28), cat: 'diger'),
      FfBill(
          id: ffUid(),
          name: ffText('ff_s_bill4', 'Paltaryuyan maşın (taksit)'),
          amount: 55,
          day: math.min(now.day + 6, 28),
          cat: 'ev',
          kind: 'inst',
          end: ffAddMonths(now, 6)),
    ],
  );
}

// ── derived values ──

double ffSum(Iterable<double> xs) => xs.fold(0.0, (s, x) => s + x);

/// `txM(ym)`.
List<FfTx> ffTxInMonth(FfMoneyData d, String ym) => [for (final t in d.tx) if (t.date.startsWith(ym)) t];

/// `sumBy(L)`: per category (every category present).
Map<String, double> ffSumByCategory(Iterable<FfTx> list) {
  final o = {for (final c in kFfCategories) c.key: 0.0};
  for (final t in list) {
    o[t.cat] = (o[t.cat] ?? 0) + t.amount;
  }
  return o;
}

/// `stats()`.
class FfStats {
  const FfStats({required this.month, required this.spent, required this.left, required this.byCategory, required this.projection});
  final List<FfTx> month;
  final double spent;
  final double left;
  final Map<String, double> byCategory;

  /// Month-end spending at the current pace (after the 3rd day; before that, what was spent).
  final double projection;
}

FfStats ffStats(FfMoneyData d, DateTime now) {
  final list = ffTxInMonth(d, ffYm(now));
  final sp = ffSum(list.map((t) => t.amount));
  final day = now.day;
  return FfStats(
    month: list,
    spent: sp,
    left: d.income - sp,
    byCategory: ffSumByCategory(list),
    projection: day > 3 ? sp / day * ffDaysInMonth(now) : sp,
  );
}

/// What can be spent per day for the rest of the month.
double ffPerDay(FfMoneyData d, DateTime now) => math.max(ffStats(d, now).left, 0) / ffDaysLeft(now);

bool ffBillPaid(FfBill b, DateTime now) => b.paid.containsKey(ffYm(now));

/// Unpaid bills due within 7 days (overdue ones included).
List<FfBill> ffUpcomingBills(FfMoneyData d, DateTime now) => [for (final b in d.bills) if (!ffBillPaid(b, now) && b.day - now.day <= 7) b];

/// Unpaid bills of this month by day.
List<FfBill> ffUnpaidBills(FfMoneyData d, DateTime now) => [for (final b in d.bills) if (!ffBillPaid(b, now)) b]..sort((a, b) => a.day - b.day);

/// The bills screen order: unpaid first, then by day.
List<FfBill> ffBillsOrdered(FfMoneyData d, DateTime now) {
  final indexed = [for (final (i, b) in d.bills.indexed) (i, b)];
  indexed.sort((x, y) {
    final p = (ffBillPaid(x.$2, now) ? 1 : 0) - (ffBillPaid(y.$2, now) ? 1 : 0);
    if (p != 0) return p;
    final dd = x.$2.day - y.$2.day;
    return dd != 0 ? dd : x.$1 - y.$1;
  });
  return [for (final e in indexed) e.$2];
}

/// `instLeft(b)`: instalment months still to pay (this month counts until it is paid).
int ffInstalmentsLeft(FfBill b, DateTime now) =>
    b.isInstalment && b.end != null ? math.max(ffMonthsTo(b.end!, now) + 1 - (ffBillPaid(b, now) ? 1 : 0), 0) : 0;

/// `dueTxt(dd)` parts: the text and whether it is shown as urgent.
({String text, bool urgent}) ffDueText(int daysUntil) => daysUntil < 0
    ? (text: ffText('ff_due_late', '{n} gün gecikir', {'n': -daysUntil}), urgent: true)
    : daysUntil == 0
        ? (text: ffText('ff_due_today', 'Bu gün'), urgent: true)
        : daysUntil == 1
            ? (text: ffText('ff_due_tomorrow', 'Sabah'), urgent: false)
            : (text: ffText('ff_due_in', '{n} gün sonra', {'n': daysUntil}), urgent: false);

double ffLimitsTotal(FfMoneyData d) => ffSum(kFfCategories.map((c) => d.limit(c.key)));

/// `limRes()` values.
({double total, double rest, int? savingsShare}) ffLimitSummary(FfMoneyData d) {
  final tl = ffLimitsTotal(d), r = d.income - tl;
  return (total: tl, rest: r, savingsShare: d.income > 0 ? math.max(ffRound(r / d.income * 100), 0) : null);
}

/// Monthly amount a goal still needs to be reached by its date.
double ffGoalNeed(FfGoal g, DateTime now) => math.max(g.target - g.saved, 0) / math.max(ffMonthsTo(g.due, now), 1);

/// Sum of [ffGoalNeed] over every goal (`needAll`).
double ffGoalsNeed(FfMoneyData d, DateTime now) => ffSum(d.goals.map((g) => ffGoalNeed(g, now)));

/// One report observation; `**bold**` marks the emphasised part.
class FfInsight {
  const FfInsight(this.icon, this.text);

  /// `chart`, `info`, `bulb`, `check` or `clock`.
  final String icon;
  final String text;
}

/// `insights()`: at most 6 observations of this month.
List<FfInsight> ffInsights(FfMoneyData d, DateTime now) {
  final st = ffStats(d, now);
  final sp = st.spent, by = st.byCategory, proj = st.projection;
  final pb = ffSumByCategory(ffTxInMonth(d, ffAddMonths(now, -1)));
  final out = <FfInsight>[];
  // The first category with the largest amount (the prototype's stable sort).
  var top = kFfCategories.first;
  for (final c in kFfCategories) {
    if (by[c.key]! > by[top.key]!) top = c;
  }
  if (sp != 0) {
    out.add(FfInsight('chart', ffText('ff_ins_top', 'Ən çox xərc: **{cat}**, {amount} ({pct}%).',
        {'cat': top.name, 'amount': ffMoney(by[top.key]!), 'pct': ffRound(by[top.key]! / sp * 100)})));
  }
  for (final c in kFfCategories) {
    final l = d.limit(c.key);
    if (l > 0 && by[c.key]! > l) {
      out.add(FfInsight('info', ffText('ff_ins_over', '**{cat}** limiti {amount} keçilib.', {'cat': c.name, 'amount': ffMoney(by[c.key]! - l)})));
    }
  }
  final fr = now.day / ffDaysInMonth(now);
  for (final c in kFfCategories) {
    final prev = pb[c.key]!, cur = by[c.key]!;
    if (prev > 20 && cur > prev * fr * 1.25 && cur > prev * .5) {
      out.add(FfInsight('bulb', ffText('ff_ins_fast', '**{cat}** xərci keçən aya görə daha sürətli artır.', {'cat': c.name})));
    }
  }
  if (d.income != 0) {
    out.add(proj > d.income
        ? FfInsight('info', ffText('ff_ins_proj_over', 'Bu templə ay sonunda gəlirdən {amount} çox xərclənəcək. Gözləyə bilən alışları təxirə salmağı düşünün.',
            {'amount': ffMoney(proj - d.income)}))
        : FfInsight('check', ffText('ff_ins_proj_ok', 'Bu templə ay sonunda təxminən {amount} qalacaq. Bir hissəsini hədəflərinizə köçürə bilərsiniz.',
            {'amount': ffMoney(d.income - proj)})));
  }
  final un = [for (final b in d.bills) if (!ffBillPaid(b, now)) b];
  if (un.isNotEmpty) {
    out.add(FfInsight('clock', ffText('ff_ins_bills', 'Bu ay hələ {n} ödəniş qalıb: {amount}.', {'n': un.length, 'amount': ffMoney(ffSum(un.map((b) => b.amount)))})));
  }
  if (out.isEmpty) {
    out.add(FfInsight('info', ffText('ff_ins_empty', 'Hələ kifayət qədər qeyd yoxdur. Xərcləri bir neçə gün yazın, burada müşahidələr görünəcək.')));
  }
  return out.take(6).toList();
}

/// `reportText()`: the plain-text report the "Hesabatı kopyala" button copies.
String ffReportText(FfMoneyData d, DateTime now) {
  final st = ffStats(d, now);
  return [
    ffText('ff_rt_title', 'Ailə büdcəsi: {month} {year}', {'month': ffMonthName(now.month), 'year': now.year}),
    ffText('ff_rt_income', 'Gəlir: {amount}', {'amount': ffMoney(d.income)}),
    ffText('ff_rt_spent', 'Xərc (bu günə qədər): {amount}', {'amount': ffMoney(st.spent)}),
    ffText('ff_rt_proj', 'Ay sonu proqnozu: {amount}', {'amount': ffMoney(st.projection)}),
    '',
    for (final c in kFfCategories)
      '${c.name}: ${ffMoney(st.byCategory[c.key]!)}${d.limit(c.key) != 0 ? ffText('ff_rt_limit', ' / limit {amount}', {'amount': ffMoney(d.limit(c.key))}) : ''}',
    '',
    for (final g in d.goals) ffText('ff_rt_goal', 'Hədəf "{name}": {saved} / {target}', {'name': g.name, 'saved': ffMoney(g.saved), 'target': ffMoney(g.target)}),
    '',
    ffText('ff_rt_footer', 'Anacan · Ailə maliyyəsi'),
  ].join('\n');
}

// ── changes (each returns an error text for the toast, or null) ──

/// `addtx`: a new expense; [amount] must be positive.
String? ffAddExpense(FfMoneyData d, {required double amount, required String cat, String note = '', String? date, required DateTime now}) {
  if (!(amount > 0)) return ffText('ff_err_amount', 'Məbləği yazın');
  d.tx.add(FfTx(id: ffUid(), amount: double.parse(amount.toStringAsFixed(2)), cat: cat, note: note.trim(), date: (date == null || date.isEmpty) ? ffIso(now) : date));
  return null;
}

/// `del`: removes an expense and un-marks the bill it paid this month.
void ffDeleteExpense(FfMoneyData d, String id, DateTime now) {
  d.tx.removeWhere((t) => t.id == id);
  final ym = ffYm(now);
  for (final b in d.bills) {
    if (b.paid[ym] == id) b.paid.remove(ym);
  }
}

/// `pay`: "Ödədim" adds the bill as an expense of today; pressing it again ("Ləğv") removes that expense. Returns
/// true when the bill is now paid.
bool ffToggleBillPaid(FfMoneyData d, String billId, DateTime now) {
  final b = d.bills.where((x) => x.id == billId).firstOrNull;
  if (b == null) return false;
  final ym = ffYm(now);
  final txId = b.paid[ym];
  if (txId != null) {
    d.tx.removeWhere((t) => t.id == txId);
    b.paid.remove(ym);
    return false;
  }
  final t = FfTx(id: ffUid(), amount: b.amount, cat: b.cat, note: b.name, date: ffIso(now));
  d.tx.add(t);
  b.paid[ym] = t.id;
  return true;
}

/// `newbill`.
String? ffAddBill(FfMoneyData d,
    {required String name, required double amount, required int day, required String cat, required String kind, int months = 0, required DateTime now}) {
  final n = name.trim();
  if (n.isEmpty || !(amount > 0) || day < 1 || day > 31) return ffText('ff_err_bill', 'Ad, məbləğ və günü yazın');
  if (kind == 'inst' && !(months > 0)) return ffText('ff_err_inst', 'Neçə ay qaldığını yazın');
  d.bills.add(FfBill(
      id: ffUid(), name: n, amount: amount, day: math.min(day, 28), cat: cat, kind: kind, end: kind == 'inst' ? ffAddMonths(now, months - 1) : null));
  return null;
}

/// `newgoal`: [months] 0 means 12.
String? ffAddGoal(FfMoneyData d, {required String name, required double target, double saved = 0, int months = 0, required DateTime now}) {
  final n = name.trim();
  if (n.isEmpty || !(target > 0)) return ffText('ff_err_goal', 'Ad və məbləği yazın');
  d.goals.add(FfGoal(
      id: ffUid(),
      name: n,
      target: target,
      saved: saved,
      due: ffAddMonths(now, months == 0 ? 12 : months),
      history: saved > 0 ? [FfDeposit(saved, ffIso(now))] : []));
  return null;
}

/// `gadd`: adds [amount] to a goal.
String? ffDepositToGoal(FfMoneyData d, String goalId, double amount, DateTime now) {
  final g = d.goals.where((x) => x.id == goalId).firstOrNull;
  if (g == null || !(amount > 0)) return ffText('ff_err_amount', 'Məbləği yazın');
  g.saved += amount;
  g.history.add(FfDeposit(amount, ffIso(now)));
  return null;
}
