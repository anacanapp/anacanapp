// Sample data so a new account can try every screen. Dates are relative to now.
import '../logic/dates.dart';
import '../theme.dart';
import 'models.dart';

List<Item> defaultBusinesses() => [
      {'id': 'b1', 'name': 'Əsas şirkət', 'color': RC.hex(RC.anacan), 'cash': 120000, 'focus': 'Məhsul və böyümə'},
      {'id': 'b2', 'name': 'Yeni startap', 'color': RC.hex(RC.parla), 'cash': 40000, 'focus': 'İnvestisiya raundu'},
    ];

Map<String, List<Item>> sampleData(DateTime now, List<Item> businesses, {String? childName}) {
  final biz = businesses.isEmpty ? defaultBusinesses() : businesses;
  String b(int i) => str(biz[i % biz.length]['id']);
  String at(int dayOffset, int h, int m) => ymdhm(DateTime(now.year, now.month, now.day + dayOffset, h, m));
  String day(int offset) => ymd(DateTime(now.year, now.month, now.day + offset));
  final child = childName ?? 'oğlum';
  final stamp = DateTime.now().toIso8601String();
  Item s(Item x) => {'id': newId(), 'updatedAt': stamp, ...x};

  final events = [
    s({'title': 'Pilates', 'start': at(0, 7, 0), 'end': at(0, 7, 30), 'kind': 'sport', 'location': 'evdə'}),
    s({'title': 'Səhər yeməyi $child ilə', 'start': at(0, 8, 0), 'end': at(0, 8, 40), 'kind': 'family'}),
    s({'title': 'İnvestor zəngi', 'start': at(0, 10, 0), 'end': at(0, 10, 30), 'kind': 'work', 'biz': b(1), 'location': 'Google Meet', 'note': 'Raundun ölçüsü, istifadə planı'}),
    s({'title': 'Məhsul planı', 'start': at(0, 11, 30), 'end': at(0, 12, 30), 'kind': 'work', 'biz': b(0), 'location': 'ofis'}),
    s({'title': 'Komanda görüşü', 'start': at(0, 15, 0), 'end': at(0, 15, 45), 'kind': 'work', 'biz': b(2)}),
    s({'title': 'Həkim · peyvənd', 'start': at(1, 10, 0), 'end': at(1, 10, 45), 'kind': 'family', 'note': 'Peyvənd kartını götür'}),
    s({'title': 'Tərəfdaş görüşü', 'start': at(2, 15, 0), 'end': at(2, 16, 0), 'kind': 'work', 'biz': b(3), 'location': 'ofis'}),
    s({'title': 'Qaçış', 'start': at(2, 7, 0), 'end': at(2, 7, 40), 'kind': 'sport'}),
  ];

  final tasks = [
    s({'title': 'Rüblük büdcəni təsdiqlə', 'biz': b(0), 'due': day(0), 'priority': 1, 'done': false}),
    s({'title': 'Spiker siyahısına bax', 'biz': b(5), 'due': day(0), 'priority': 2, 'done': false}),
    s({'title': 'Data-room linkini göndər', 'biz': b(1), 'due': day(1), 'priority': 1, 'done': false}),
    s({'title': 'Kolleksiya çəkilişinin büdcəsi', 'biz': b(4), 'due': day(2), 'priority': 2, 'done': false}),
    s({'title': 'Uşaq bezi sifarişi', 'due': day(1), 'priority': 3, 'done': false}),
  ];

  final people = [
    s({'name': 'Fond partnyoru', 'role': 'İnvestor', 'group': 'investor', 'lastContact': day(-1), 'nextStep': 'Data-room və metrikalar', 'notes': ['Sual birbaşa: "niyə indi?"', 'Səhər zənglərini sevir, 10:00-dan əvvəl'], 'phone': '', 'email': ''}),
    s({'name': 'Həmtəsisçi', 'role': 'Həmtəsisçi', 'group': 'partner', 'lastContact': day(-3), 'birthday': ymd(DateTime(now.year, now.month, now.day + 2)).substring(5), 'notes': ['Kitab sevir'], 'nextStep': 'Ad günü təbriki'}),
    s({'name': 'Dayə', 'role': 'Dayə', 'group': 'family', 'lastContact': day(0), 'phone': '', 'notes': ['Səhər 08:30-da gəlir']}),
    s({'name': 'Mentor', 'role': 'Mentor', 'group': 'investor', 'lastContact': day(-40), 'nextStep': 'Qəhvəyə dəvət et', 'notes': ['Ayda bir görüşmək istəyir']}),
    s({'name': 'Anam', 'role': 'Ana', 'group': 'family', 'lastContact': day(-2), 'birthday': ymd(DateTime(now.year, now.month, now.day + 5)).substring(5), 'notes': ['Bağ bitkiləri sevir']}),
  ];

  final txns = <Item>[];
  final pattern = [
    ['groceries', 38.0], ['child', 22.0], ['restaurant', 45.0], ['transport', 9.0], ['groceries', 26.0],
    ['beauty', 30.0], ['gifts', 60.0], ['health', 18.0], ['home', 24.0],
  ];
  for (var i = 1; i <= 34; i++) {
    final p = pattern[i % pattern.length];
    txns.add(s({'date': day(-i + 1), 'amount': p[1], 'category': p[0], 'scope': 'personal'}));
  }

  final subs = [
    s({'name': 'iCloud+', 'amount': 17, 'day': (now.day + 1).clamp(1, 28), 'active': true, 'used': true}),
    s({'name': 'YouTube Premium', 'amount': 12, 'day': (now.day + 3).clamp(1, 28), 'active': true, 'used': true}),
    s({'name': 'Netflix', 'amount': 26, 'day': (now.day + 4).clamp(1, 28), 'active': true, 'used': true}),
    s({'name': 'Canva Pro', 'amount': 22, 'day': (now.day + 7).clamp(1, 28), 'active': true, 'used': false}),
    s({'name': 'Fitness tətbiqi', 'amount': 18, 'day': 28, 'active': true, 'used': false}),
  ];
  final bills = [
    s({'name': 'Dayə', 'amount': 400, 'day': (now.day + 5).clamp(1, 28), 'active': true}),
    s({'name': 'Mobil', 'amount': 25, 'day': (now.day + 6).clamp(1, 28), 'active': true}),
    s({'name': 'Kommunal', 'amount': 85, 'day': 28, 'active': true}),
  ];

  final bizflows = <Item>[];
  for (var i = 0; i < biz.length; i++) {
    final id = b(i);
    final scale = numOf(biz[i]['cash']) / 100000;
    bizflows.addAll([
      s({'biz': id, 'date': day(3), 'amount': (18000 * scale).round(), 'dir': 'out', 'note': 'Maaşlar'}),
      s({'biz': id, 'date': day(5), 'amount': (4000 * scale).round(), 'dir': 'out', 'note': 'Server və alətlər'}),
      s({'biz': id, 'date': day(6), 'amount': (12000 * scale).round(), 'dir': 'in', 'sure': true, 'note': 'Müştəri ödənişi'}),
      s({'biz': id, 'date': day(9), 'amount': (9000 * scale).round(), 'dir': 'in', 'sure': false, 'note': 'Gözlənilən müqavilə'}),
    ]);
  }

  final inbox = [
    s({'from': 'Startap konfransı', 'channel': 'linkedin', 'subject': 'Panel spikeri dəvəti', 'body': 'Mövzu: qadın təsisçilər və fandreyzinq. Gələn ay.', 'biz': b(5), 'status': 'new', 'receivedAt': at(0, 8, 10)}),
    s({'from': 'Fond partnyoru', 'channel': 'email', 'subject': 'Data-room və aylıq metrikalar', 'body': 'Sualları birbaşa sizə ünvanlayıb.', 'biz': b(1), 'status': 'waiting', 'receivedAt': at(-3, 11, 0), 'dueReply': day(0)}),
    s({'from': 'Mətbuat', 'channel': 'email', 'subject': 'CEO müsahibəsi', 'body': 'Mövzu: ana tətbiqləri.', 'biz': b(0), 'status': 'new', 'receivedAt': at(-1, 16, 20)}),
    s({'from': 'Müştəri', 'channel': 'whatsapp', 'subject': 'Cümə 15:00 görüşək?', 'body': 'Ofisdə görüşmək istəyir.', 'biz': b(3), 'status': 'new', 'receivedAt': at(0, 9, 5)}),
  ];

  final approvals = [
    s({'to': 'Dayə', 'channel': 'whatsapp', 'text': 'Salam! Sabah 08:30-da çıxıram. Saat 10:00-da yuxusu, 12:00-da tərəvəz püresi. Peyvənd kartını çantaya qoyun, zəhmət olmasa.', 'context': 'Sabahkı həkim vizitinə hazırlıq', 'status': 'pending', 'createdAt': stamp}),
  ];

  final childlogs = [
    s({'at': at(0, 6, 40), 'kind': 'meal', 'note': 'Süd, 180 ml'}),
    s({'at': at(-1, 13, 0), 'kind': 'sleep', 'note': 'Gündüz yuxusu', 'durationMin': 90}),
    s({'at': at(-2, 18, 30), 'kind': 'milestone', 'note': 'İlk dəfə "ana" dedi'}),
  ];

  final workouts = [
    s({'date': day(-1), 'kind': 'Pilates', 'minutes': 30, 'done': true}),
    s({'date': day(-3), 'kind': 'Qaçış', 'minutes': 35, 'done': true}),
    s({'date': day(-5), 'kind': 'Yoga', 'minutes': 25, 'done': true}),
  ];

  return {
    'events': events,
    'tasks': tasks,
    'people': people,
    'txns': txns,
    'subs': subs,
    'bills': bills,
    'bizflows': bizflows,
    'inbox': inbox,
    'approvals': approvals,
    'childlogs': childlogs,
    'workouts': workouts,
  };
}
