// Spoken/written summaries Rova builds on the device, so they work offline.
import '../data/models.dart';
import '../data/repo.dart';
import 'dates.dart';

List<Item> eventsOn(AppState s, DateTime day) {
  final key = ymd(day);
  return s.list('events').where((e) => str(e['start']).startsWith(key) && e['status'] != 'cancelled').toList()
    ..sort((a, b) => str(a['start']).compareTo(str(b['start'])));
}

List<Item> openTasks(AppState s, {DateTime? upTo}) {
  final limit = upTo == null ? null : ymd(upTo);
  return s.list('tasks').where((t) {
    if (t['done'] == true) return false;
    if (limit == null) return true;
    final due = str(t['due']);
    return due.isEmpty || due.compareTo(limit) <= 0;
  }).toList()
    ..sort((a, b) {
      final p = numOf(a['priority'] ?? 2).compareTo(numOf(b['priority'] ?? 2));
      return p != 0 ? p : str(a['due']).compareTo(str(b['due']));
    });
}

String _countWord(int n, String word) => '$n $word';

String morningBrief(AppState s, DateTime now) {
  final p = s.profile;
  final you = p.formal ? 'sizin' : 'sənin';
  final events = eventsOn(s, now).where((e) => (parseLocal(str(e['start'])) ?? now).isAfter(now.subtract(const Duration(minutes: 5)))).toList();
  final work = events.where((e) => e['kind'] == 'work').toList();
  final tasks = openTasks(s, upTo: now).where((t) => numOf(t['priority'] ?? 2) <= 1).toList();
  final approvals = s.list('approvals').where((a) => a['status'] == 'pending').length;
  final newReq = s.list('inbox').where((i) => i['status'] == 'new').length;

  final b = StringBuffer('${greeting(now)}, ${p.address}. ');
  if (events.isEmpty) {
    b.write('Bu gün təqviminiz boşdur. ');
  } else {
    final first = events.first;
    final t = parseLocal(str(first['start']));
    b.write('Bu gün $you ${_countWord(events.length, 'hadisə')}${work.isNotEmpty ? ', o cümlədən ${_countWord(work.length, 'görüş')}' : ''} var. ');
    if (t != null) b.write('İlki ${hm(t)}-da: ${str(first['title'])}. ');
  }
  if (tasks.isNotEmpty) {
    b.write('Vacib iş: ${tasks.take(2).map((t) => str(t['title'])).join(' və ')}. ');
  }
  if (approvals > 0) b.write('$approvals mesaj qaralaması təsdiqinizi gözləyir. ');
  if (newReq > 0) b.write('$newReq yeni müraciət var. ');
  b.write('${p.quietFrom}–${p.quietTo} ailə vaxtınızı qoruyuram.');
  return b.toString();
}

String eveningRecap(AppState s, DateTime now) {
  final p = s.profile;
  final today = ymd(now);
  final done = s.list('tasks').where((t) => t['done'] == true && str(t['doneAt']).startsWith(today)).length;
  final left = openTasks(s, upTo: now).length;
  final events = eventsOn(s, now).length;
  final tomorrow = eventsOn(s, now.add(const Duration(days: 1)));
  final b = StringBuffer('${p.address}, günün yekunu: ');
  b.write('$events hadisə, $done iş bitdi');
  b.write(left > 0 ? ', $left iş sabaha qaldı. ' : '. ');
  if (tomorrow.isNotEmpty) {
    final t = parseLocal(str(tomorrow.first['start']));
    b.write('Sabah ilk hadisə ${t == null ? '' : '${hm(t)}-da '}${str(tomorrow.first['title'])}. ');
  } else {
    b.write('Sabah təqvim boşdur. ');
  }
  b.write(p.formal ? 'Yaxşı istirahət edin.' : 'Yaxşı istirahət et.');
  return b.toString();
}
