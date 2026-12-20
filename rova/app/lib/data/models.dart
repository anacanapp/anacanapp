import 'dart:math';

/// Every stored record is a plain JSON map; field names match the backend
/// (rova/backend/lambda/collections.ts).
typedef Item = Map<String, dynamic>;

const collections = [
  'tasks',
  'events',
  'people',
  'txns',
  'subs',
  'bills',
  'bizflows',
  'businesses',
  'childlogs',
  'inbox',
  'approvals',
  'workouts',
];

final _rand = Random.secure();
const _alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
String newId() => List.generate(20, (_) => _alphabet[_rand.nextInt(_alphabet.length)]).join();

String str(Object? v) => v is String ? v : (v == null ? '' : '$v');
double numOf(Object? v) => v is num ? v.toDouble() : (double.tryParse(str(v)) ?? 0);
bool flag(Object? v, [bool fallback = false]) => v is bool ? v : fallback;

class Profile {
  Profile(this.data);
  final Map<String, dynamic> data;

  static Map<String, dynamic> defaults() => {
        'name': '',
        'address': '',
        'tone': 'siz',
        'briefTime': '07:30',
        'recapTime': '21:30',
        'quietFrom': '18:00',
        'quietTo': '20:30',
        'sleepFrom': '23:00',
        'sleepTo': '07:00',
        'budget': 0,
        'currency': 'AZN',
        'timezone': 'Asia/Baku',
        'onboarded': false,
      };

  factory Profile.fromJson(Map<String, dynamic>? j) => Profile({...defaults(), ...?j});

  String get name => str(data['name']);
  String get address {
    final a = str(data['address']);
    return a.isNotEmpty ? a : name;
  }

  bool get formal => str(data['tone']) != 'sən';
  String? get childName => str(data['childName']).isEmpty ? null : str(data['childName']);
  DateTime? get childBirth => DateTime.tryParse(str(data['childBirth']));
  String get briefTime => str(data['briefTime']);
  String get recapTime => str(data['recapTime']);
  String get quietFrom => str(data['quietFrom']);
  String get quietTo => str(data['quietTo']);
  String get sleepFrom => str(data['sleepFrom']);
  String get sleepTo => str(data['sleepTo']);
  double get budget => numOf(data['budget']);
  String get currency => str(data['currency']).isEmpty ? 'AZN' : str(data['currency']);
  String get timezone => str(data['timezone']);
  bool get onboarded => flag(data['onboarded']);

  Profile copyWith(Map<String, dynamic> patch) => Profile({...data, ...patch});
  Map<String, dynamic> toJson() => Map.of(data);
}

/// Months of age, e.g. 14.
int ageMonths(DateTime birth, DateTime now) {
  var m = (now.year - birth.year) * 12 + now.month - birth.month;
  if (now.day < birth.day) m--;
  return max(0, m);
}

const expenseCategories = <String, String>{
  'child': 'Uşaq',
  'groceries': 'Ərzaq',
  'restaurant': 'Restoran',
  'transport': 'Nəqliyyat',
  'gifts': 'Hədiyyələr',
  'health': 'Sağlamlıq',
  'home': 'Ev',
  'beauty': 'Gözəllik',
  'subscription': 'Abunəlik',
  'bill': 'Ödəniş',
  'other': 'Digər',
};

const childKinds = <String, String>{
  'sleep': 'Yuxu',
  'meal': 'Yemək',
  'diaper': 'Bez',
  'health': 'Sağlamlıq',
  'milestone': 'İnkişaf',
  'note': 'Qeyd',
};

const eventKinds = <String, String>{
  'work': 'İş',
  'family': 'Ailə',
  'sport': 'İdman',
  'personal': 'Şəxsi',
};

const peopleGroups = <String, String>{
  'investor': 'İnvestor və şəbəkə',
  'partner': 'Tərəfdaşlar',
  'team': 'Komanda',
  'family': 'Ailə',
  'friend': 'Dostlar',
  'other': 'Digər',
};

const channels = <String, String>{
  'whatsapp': 'WhatsApp',
  'email': 'E-poçt',
  'sms': 'SMS',
  'instagram': 'Instagram',
  'linkedin': 'LinkedIn',
  'call': 'Zəng',
  'other': 'Digər',
};
