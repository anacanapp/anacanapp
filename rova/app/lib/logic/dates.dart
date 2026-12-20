// Azerbaijani date and money formatting, without locale data files.

const monthsAz = [
  'yanvar', 'fevral', 'mart', 'aprel', 'may', 'iyun',
  'iyul', 'avqust', 'sentyabr', 'oktyabr', 'noyabr', 'dekabr',
];
const monthsAzShort = ['yan', 'fev', 'mar', 'apr', 'may', 'iyn', 'iyl', 'avq', 'sen', 'okt', 'noy', 'dek'];
const weekdaysAz = ['Bazar ertəsi', 'Çərşənbə axşamı', 'Çərşənbə', 'Cümə axşamı', 'Cümə', 'Şənbə', 'Bazar'];
const weekdaysAzShort = ['B.e', 'Ç.a', 'Ç', 'C.a', 'C', 'Ş', 'B'];

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Local date-time as stored: YYYY-MM-DDTHH:MM.
String ymdhm(DateTime d) => '${ymd(d)}T${hm(d)}';

DateTime? parseLocal(String? s) {
  if (s == null || s.isEmpty) return null;
  return DateTime.tryParse(s.length == 10 ? '${s}T00:00' : s);
}

String dayMonth(DateTime d) => '${d.day} ${monthsAz[d.month - 1]}';
String dayMonthShort(DateTime d) => '${d.day} ${monthsAzShort[d.month - 1]}';
String weekday(DateTime d) => weekdaysAz[d.weekday - 1];

String relativeDay(DateTime d, DateTime now) {
  final diff = dayOnly(d).difference(dayOnly(now)).inDays;
  if (diff == 0) return 'Bu gün';
  if (diff == 1) return 'Sabah';
  if (diff == -1) return 'Dünən';
  if (diff > 1 && diff < 7) return weekday(d);
  return dayMonth(d);
}

/// "35 dəq sonra", "2 saat sonra".
String inTime(DateTime target, DateTime now) {
  final m = target.difference(now).inMinutes;
  if (m < 0) return 'başlayıb';
  if (m < 1) return 'indi';
  if (m < 60) return '$m dəq sonra';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 || h >= 4 ? '$h saat sonra' : '$h saat $r dəq sonra';
}

String greeting(DateTime now) {
  final h = now.hour;
  if (h >= 5 && h < 12) return 'Sabahınız xeyir';
  if (h >= 12 && h < 18) return 'Günortanız xeyir';
  if (h >= 18 && h < 23) return 'Axşamınız xeyir';
  return 'Gecəniz xeyrə';
}

/// Minutes since midnight for "HH:MM".
int minutesOf(String hhmm) {
  final p = hhmm.split(':');
  if (p.length != 2) return 0;
  return (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0);
}

/// Whether time-of-day [t] lies in [from, to), handling ranges past midnight.
bool inRange(DateTime t, String from, String to) {
  final m = t.hour * 60 + t.minute;
  final a = minutesOf(from), b = minutesOf(to);
  return a <= b ? (m >= a && m < b) : (m >= a || m < b);
}

/// 2130 → "2 130", 1234567.5 → "1 234 568".
String groupNum(num v) {
  final neg = v < 0;
  final s = v.abs().round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('\u00A0');
    b.write(s[i]);
  }
  return '${neg ? '−' : ''}$b';
}

String currencySign(String code) => switch (code) {
      'AZN' => '₼',
      'USD' => r'$',
      'EUR' => '€',
      'TRY' => '₺',
      'GBP' => '£',
      _ => code,
    };

String money(num v, [String currency = 'AZN']) => '${groupNum(v)}\u00A0${currencySign(currency)}';

/// 1.5 → "1,5"
String dec(num v, [int digits = 1]) => v.toStringAsFixed(digits).replaceAll('.', ',');
