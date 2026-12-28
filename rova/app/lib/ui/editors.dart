import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../theme.dart';
import 'widgets.dart';

enum FK { text, multiline, number, date, datetime, choice, toggle, biz, color, lines }

class F {
  const F(this.key, this.label, this.kind, {this.options, this.required = false, this.hint});
  final String key;
  final String label;
  final FK kind;
  final Map<String, String>? options;
  final bool required;
  final String? hint;
}

/// Bottom-sheet form for any record. Returns the saved values, or null.
Future<Item?> editSheet(
  BuildContext context, {
  required String title,
  required List<F> fields,
  Item? initial,
  Future<void> Function()? onDelete,
}) {
  return showModalBottomSheet<Item>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: RC.sheet,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => _EditForm(title: title, fields: fields, initial: initial ?? {}, onDelete: onDelete),
  );
}

class _EditForm extends StatefulWidget {
  const _EditForm({required this.title, required this.fields, required this.initial, this.onDelete});
  final String title;
  final List<F> fields;
  final Item initial;
  final Future<void> Function()? onDelete;
  @override
  State<_EditForm> createState() => _EditFormState();
}

class _EditFormState extends State<_EditForm> {
  late final Item v = Map.of(widget.initial);
  final _text = <String, TextEditingController>{};
  String? _error;

  TextEditingController _ctrl(F f) => _text.putIfAbsent(f.key, () {
        final raw = v[f.key];
        final s = switch (f.kind) {
          FK.lines => raw is List ? raw.join('\n') : str(raw),
          FK.number => raw == null ? '' : (numOf(raw) == numOf(raw).roundToDouble() ? numOf(raw).round().toString() : numOf(raw).toString()),
          _ => str(raw),
        };
        return TextEditingController(text: s);
      });

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate(F f) async {
    final cur = parseLocal(str(v[f.key])) ?? DateTime.now();
    final d = await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d == null) return;
    setState(() => v[f.key] = f.kind == FK.date ? ymd(d) : ymdhm(DateTime(d.year, d.month, d.day, cur.hour, cur.minute)));
  }

  Future<void> _pickTime(F f) async {
    final cur = parseLocal(str(v[f.key])) ?? DateTime.now();
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: cur.hour, minute: cur.minute),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t == null) return;
    setState(() => v[f.key] = ymdhm(DateTime(cur.year, cur.month, cur.day, t.hour, t.minute)));
  }

  void _save() {
    for (final f in widget.fields) {
      final c = _text[f.key];
      if (c != null) {
        final t = c.text.trim();
        if (f.kind == FK.number) {
          v[f.key] = t.isEmpty ? null : double.tryParse(t.replaceAll(',', '.').replaceAll(' ', ''));
        } else if (f.kind == FK.lines) {
          v[f.key] = t.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        } else {
          v[f.key] = t.isEmpty ? null : t;
        }
      }
      if (f.required && (v[f.key] == null || str(v[f.key]).isEmpty)) {
        setState(() => _error = '«${f.label}» boş ola bilməz.');
        return;
      }
    }
    Navigator.pop(context, v);
  }

  Widget _field(F f) {
    final label = Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 4),
      child: Text(f.label, style: const TextStyle(fontSize: 13, color: RC.muted, fontWeight: FontWeight.w600)),
    );
    Widget body;
    switch (f.kind) {
      case FK.text:
      case FK.multiline:
      case FK.lines:
      case FK.number:
        body = TextField(
          controller: _ctrl(f),
          minLines: f.kind == FK.text || f.kind == FK.number ? 1 : 3,
          maxLines: f.kind == FK.text || f.kind == FK.number ? 1 : 6,
          keyboardType: f.kind == FK.number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: f.hint),
        );
      case FK.date:
        final d = parseLocal(str(v[f.key]));
        body = Wrap(spacing: 8, children: [
          Pill(d == null ? 'Tarix seç' : '${dayMonth(d)} ${d.year}', icon: Icons.event, onTap: () => _pickDate(f)),
          if (d != null && !f.required) Pill('Sil', onTap: () => setState(() => v[f.key] = null)),
        ]);
      case FK.datetime:
        final d = parseLocal(str(v[f.key]));
        body = Wrap(spacing: 8, children: [
          Pill(d == null ? 'Tarix' : '${dayMonth(d)} ${d.year}', icon: Icons.event, onTap: () => _pickDate(f)),
          Pill(d == null ? 'Saat' : hm(d), icon: Icons.schedule, onTap: () => _pickTime(f)),
        ]);
      case FK.choice:
        body = Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in f.options!.entries)
            Pill(e.value, selected: str(v[f.key]) == e.key, onTap: () => setState(() => v[f.key] = e.key)),
        ]);
      case FK.toggle:
        body = SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: Text(f.hint ?? f.label),
          value: v[f.key] == true,
          onChanged: (x) => setState(() => v[f.key] = x),
        );
        return body;
      case FK.biz:
        final bizs = context.read<AppState>().list('businesses');
        body = Wrap(spacing: 8, runSpacing: 8, children: [
          Pill('Yoxdur', selected: str(v[f.key]).isEmpty, onTap: () => setState(() => v[f.key] = null)),
          for (final b in bizs)
            Pill(str(b['name']), selected: v[f.key] == b['id'], color: RC.tint(bizColor(b), .3), onTap: () => setState(() => v[f.key] = b['id'])),
        ]);
      case FK.color:
        body = Wrap(spacing: 10, children: [
          for (final c in RC.palette)
            GestureDetector(
              onTap: () => setState(() => v[f.key] = RC.hex(c)),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(color: str(v[f.key]) == RC.hex(c) ? RC.ink : Colors.transparent, width: 3),
                ),
              ),
            ),
        ]);
    }
    return Padding(padding: const EdgeInsets.only(bottom: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [label, body]));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: RC.line, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Text(widget.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700))),
            if (widget.onDelete != null)
              IconButton(
                tooltip: 'Sil',
                icon: const Icon(Icons.delete_outline, color: RC.danger),
                onPressed: () async {
                  if (await confirm(context, 'Silinsin?', 'Bu qeyd silinəcək.', ok: 'Sil', danger: true)) {
                    await widget.onDelete!();
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
          ]),
          const SizedBox(height: 16),
          ...widget.fields.map(_field),
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_error!, style: const TextStyle(color: RC.danger))),
          FilledButton(onPressed: _save, child: const Text('Yadda saxla')),
        ]),
      ),
    );
  }
}

// ---------- per-record editors ----------

Future<void> _edit(BuildContext context, String col, String title, List<F> fields, Item? item, {Item defaults = const {}}) async {
  final s = context.read<AppState>();
  final r = await editSheet(
    context,
    title: title,
    fields: fields,
    initial: {...defaults, ...?item},
    onDelete: item == null ? null : () => s.remove(col, str(item['id'])),
  );
  if (r != null) await s.upsert(col, r);
}

Future<void> editEvent(BuildContext context, [Item? item, DateTime? day]) {
  final base = day ?? DateTime.now();
  final start = DateTime(base.year, base.month, base.day, day == null ? (DateTime.now().hour + 1).clamp(0, 23) : 10, 0);
  return _edit(
    context,
    'events',
    item == null ? 'Yeni hadisə' : 'Hadisə',
    [
      const F('title', 'Başlıq', FK.text, required: true),
      const F('start', 'Başlayır', FK.datetime, required: true),
      const F('end', 'Bitir', FK.datetime),
      const F('kind', 'Növ', FK.choice, options: eventKinds),
      const F('biz', 'Biznes', FK.biz),
      const F('location', 'Yer və ya link', FK.text),
      const F('note', 'Qeyd', FK.multiline),
    ],
    item,
    defaults: {'start': ymdhm(start), 'end': ymdhm(start.add(const Duration(minutes: 30))), 'kind': 'work', 'status': 'active'},
  );
}

Future<void> editTask(BuildContext context, [Item? item]) => _edit(
      context,
      'tasks',
      item == null ? 'Yeni tapşırıq' : 'Tapşırıq',
      const [
        F('title', 'Tapşırıq', FK.text, required: true),
        F('due', 'Son tarix', FK.date),
        F('priority', 'Vaciblik', FK.choice, options: {'1': 'Vacib', '2': 'Normal', '3': 'Sonra'}),
        F('biz', 'Biznes', FK.biz),
        F('note', 'Qeyd', FK.multiline),
      ],
      item == null ? null : {...item, 'priority': str(item['priority'] ?? 2).split('.').first},
      defaults: {'done': false, 'priority': '2', 'due': ymd(DateTime.now())},
    );

Future<void> editPerson(BuildContext context, [Item? item]) => _edit(
      context,
      'people',
      item == null ? 'Yeni insan' : str(item['name']),
      const [
        F('name', 'Ad', FK.text, required: true),
        F('role', 'Kimdir', FK.text, hint: 'məsələn: investor, dayə, müştəri'),
        F('group', 'Qrup', FK.choice, options: peopleGroups),
        F('phone', 'Telefon', FK.text, hint: '+994...'),
        F('email', 'E-poçt', FK.text),
        F('birthday', 'Ad günü (AA-GG)', FK.text, hint: '12-24'),
        F('lastContact', 'Son əlaqə', FK.date),
        F('nextStep', 'Növbəti addım', FK.text),
        F('notes', 'Yadda saxla (hər sətir bir qeyd)', FK.lines),
      ],
      item,
      defaults: {'group': 'other'},
    );

Future<void> editExpense(BuildContext context, [Item? item]) => _edit(
      context,
      'txns',
      item == null ? 'Yeni xərc' : 'Xərc',
      [
        const F('amount', 'Məbləğ', FK.number, required: true),
        F('category', 'Kateqoriya', FK.choice, options: Map.of(expenseCategories)..remove('subscription')..remove('bill')),
        const F('date', 'Tarix', FK.date, required: true),
        const F('note', 'Qeyd', FK.text),
      ],
      item,
      defaults: {'category': 'groceries', 'date': ymd(DateTime.now()), 'scope': 'personal'},
    );

Future<void> editRecurring(BuildContext context, String col, [Item? item]) => _edit(
      context,
      col,
      col == 'subs' ? (item == null ? 'Yeni abunəlik' : 'Abunəlik') : (item == null ? 'Yeni aylıq ödəniş' : 'Aylıq ödəniş'),
      [
        const F('name', 'Ad', FK.text, required: true),
        const F('amount', 'Aylıq məbləğ', FK.number, required: true),
        const F('day', 'Ayın neçəsində', FK.number, required: true, hint: '1–31'),
        const F('active', 'Aktiv', FK.toggle, hint: 'Aktivdir'),
        if (col == 'subs') const F('used', 'İstifadə', FK.toggle, hint: 'İstifadə edirəm'),
      ],
      item,
      defaults: {'active': true, 'used': true},
    );

Future<void> editFlow(BuildContext context, [Item? item, String? biz]) => _edit(
      context,
      'bizflows',
      item == null ? 'Pul axını' : 'Pul axını',
      const [
        F('dir', 'Növ', FK.choice, options: {'in': 'Daxil olacaq', 'out': 'Çıxacaq'}),
        F('amount', 'Məbləğ', FK.number, required: true),
        F('date', 'Tarix', FK.date, required: true),
        F('biz', 'Biznes', FK.biz, required: true),
        F('sure', 'Dəqiqlik', FK.toggle, hint: 'Təsdiqlənib (dəqiq gələcək)'),
        F('note', 'Qeyd', FK.text, hint: 'məsələn: maaşlar, müştəri ödənişi'),
      ],
      item,
      defaults: {'dir': 'out', 'sure': true, 'date': ymd(DateTime.now()), 'biz': biz},
    );

Future<void> editBusiness(BuildContext context, [Item? item]) {
  final n = context.read<AppState>().list('businesses').length;
  return _edit(
    context,
    'businesses',
    item == null ? 'Yeni biznes' : str(item['name']),
    const [
      F('name', 'Ad', FK.text, required: true),
      F('color', 'Rəng', FK.color),
      F('cash', 'Kassada indi', FK.number),
      F('focus', 'Bu ayın fokusu', FK.text),
    ],
    item,
    defaults: {'color': RC.hex(RC.palette[n % RC.palette.length]), 'cash': 0},
  );
}

Future<void> editChildLog(BuildContext context, [Item? item, String kind = 'note']) => _edit(
      context,
      'childlogs',
      item == null ? 'Yeni qeyd' : 'Qeyd',
      const [
        F('kind', 'Növ', FK.choice, options: childKinds),
        F('at', 'Vaxt', FK.datetime, required: true),
        F('note', 'Qeyd', FK.text, required: true),
        F('durationMin', 'Müddət (dəqiqə)', FK.number),
      ],
      item,
      defaults: {'kind': kind, 'at': ymdhm(DateTime.now())},
    );

Future<void> editInbox(BuildContext context, [Item? item]) => _edit(
      context,
      'inbox',
      item == null ? 'Yeni müraciət' : 'Müraciət',
      const [
        F('from', 'Kimdən', FK.text, required: true),
        F('channel', 'Kanal', FK.choice, options: channels),
        F('subject', 'Mövzu', FK.text, required: true),
        F('body', 'Məzmun', FK.multiline),
        F('biz', 'Biznes', FK.biz),
        F('dueReply', 'Cavab son tarixi', FK.date),
      ],
      item,
      defaults: {'channel': 'email', 'status': 'new', 'receivedAt': ymdhm(DateTime.now())},
    );

Future<void> editWorkout(BuildContext context, [Item? item]) => _edit(
      context,
      'workouts',
      item == null ? 'Məşq' : 'Məşq',
      const [
        F('kind', 'Növ', FK.text, required: true, hint: 'Pilates, qaçış, yoga...'),
        F('date', 'Tarix', FK.date, required: true),
        F('minutes', 'Dəqiqə', FK.number, required: true),
        F('done', 'Edildi', FK.toggle, hint: 'Edildi'),
      ],
      item,
      defaults: {'date': ymd(DateTime.now()), 'minutes': 30, 'done': true},
    );

Future<void> editApproval(BuildContext context, [Item? item]) => _edit(
      context,
      'approvals',
      item == null ? 'Yeni mesaj' : 'Mesaj',
      const [
        F('to', 'Kimə', FK.text, required: true),
        F('channel', 'Kanal', FK.choice, options: {'whatsapp': 'WhatsApp', 'email': 'E-poçt', 'sms': 'SMS', 'instagram': 'Instagram'}),
        F('address', 'Telefon və ya e-poçt', FK.text),
        F('subject', 'Mövzu (e-poçt)', FK.text),
        F('text', 'Mətn', FK.multiline, required: true),
      ],
      item,
      defaults: {'channel': 'whatsapp', 'status': 'pending', 'createdAt': DateTime.now().toIso8601String()},
    );
