import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/notifier.dart';
import '../theme.dart';
import 'widgets.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int step = 0;
  static const steps = 6;
  final name = TextEditingController();
  final childName = TextEditingController();
  final budget = TextEditingController();
  final bizName = TextEditingController();
  String addressForm = 'xanım'; // xanım | bəy | ad
  String tone = 'siz';
  DateTime? childBirth;
  String briefTime = '07:30';
  String quietFrom = '18:00';
  String quietTo = '20:30';
  final businesses = <Item>[];
  bool samples = true;
  bool busy = false;

  @override
  void dispose() {
    for (final c in [name, childName, budget, bizName]) {
      c.dispose();
    }
    super.dispose();
  }

  String get address {
    final n = name.text.trim();
    if (n.isEmpty) return '';
    return switch (addressForm) { 'xanım' => '$n xanım', 'bəy' => '$n bəy', _ => n };
  }

  void _addBiz() {
    final n = bizName.text.trim();
    if (n.isEmpty) return;
    setState(() {
      businesses.add({'id': newId(), 'name': n, 'color': RC.hex(RC.palette[businesses.length % RC.palette.length]), 'cash': 0});
      bizName.clear();
    });
  }

  Future<void> _finish() async {
    setState(() => busy = true);
    final s = context.read<AppState>();
    _addBiz();
    for (final b in businesses) {
      await s.upsert('businesses', b);
    }
    final p = s.profile.copyWith({
      'name': name.text.trim(),
      'address': address,
      'tone': tone,
      'childName': childName.text.trim().isEmpty ? null : childName.text.trim(),
      'childBirth': childBirth == null ? null : ymd(childBirth!),
      'briefTime': briefTime,
      'quietFrom': quietFrom,
      'quietTo': quietTo,
      'budget': double.tryParse(budget.text.replaceAll(' ', '').replaceAll(',', '.')) ?? 0,
    });
    p.data.removeWhere((_, v) => v == null);
    await s.saveProfile(p);
    if (samples) await s.loadSamples();
    await s.saveProfile(s.profile.copyWith({'onboarded': true}));
  }

  Future<String?> _time(String cur) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutesOf(cur) ~/ 60, minute: minutesOf(cur) % 60),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    return t == null ? null : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  bool get canNext => switch (step) { 1 => name.text.trim().isNotEmpty, _ => true };

  @override
  Widget build(BuildContext context) {
    final pages = [_welcome(), _who(), _biz(), _family(), _rhythm(), _ready()];
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: RC.gradient),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    for (var i = 0; i < steps; i++)
                      Expanded(
                        child: Container(
                          height: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(color: i <= step ? RC.ink : Colors.white70, borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 18),
                  Expanded(child: SingleChildScrollView(child: pages[step])),
                  const SizedBox(height: 12),
                  Row(children: [
                    if (step > 0)
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(backgroundColor: Colors.white70),
                        onPressed: busy ? null : () => setState(() => step--),
                        child: const Text('Geri'),
                      ),
                    if (step > 0) const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: busy || !canNext
                            ? null
                            : () async {
                                if (step < steps - 1) {
                                  if (step == 2) _addBiz();
                                  setState(() => step++);
                                } else {
                                  await _finish();
                                }
                              },
                        child: Text(step == 0 ? 'Başlayaq' : (step == steps - 1 ? 'Rova-nı başlat' : 'Davam')),
                      ),
                    ),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _h(String title, String sub) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -.6, height: 1.2)),
        const SizedBox(height: 8),
        Text(sub, style: const TextStyle(color: RC.muted, fontSize: 15, height: 1.4)),
        const SizedBox(height: 22),
      ]);

  Widget _welcome() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 30),
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .85), shape: BoxShape.circle),
          child: const Center(child: RovaMark(size: 36)),
        ),
        const SizedBox(height: 22),
        _h('Salam. Mən Rova-yam.', 'Görüşlərinizi, işlərinizi, ailə vaxtınızı və pulunuzu bir yerdə izləyirəm. Vaxtında xatırladıram, qaralamaları hazırlayıram, siz yalnız təsdiqləyirsiniz.'),
        for (final t in const [
          (Icons.notifications_active_outlined, 'Görüşdən əvvəl, ödənişdən bir gün qabaq xəbər verirəm'),
          (Icons.shield_outlined, 'Ailə vaxtınızı və yuxunuzu qoruyuram'),
          (Icons.mark_chat_read_outlined, 'Heç kimə sizin təsdiqiniz olmadan yazmıram'),
          (Icons.insights_outlined, 'Ay sonuna nə qədər pul lazım olduğunu hesablayıram'),
        ])
          RCard(
            color: Colors.white.withValues(alpha: .75),
            padding: const EdgeInsets.all(14),
            child: Row(children: [Icon(t.$1, size: 20), const SizedBox(width: 12), Expanded(child: Text(t.$2))]),
          ),
      ]);

  Widget _who() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h('Sizə necə müraciət edim?', 'Bildirişlərdə və səsli mesajlarda belə deyəcəyəm.'),
        TextField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: 'Adınız'),
        ),
        const SizedBox(height: 14),
        ChoiceRow(options: const {'xanım': '… xanım', 'bəy': '… bəy', 'ad': 'Yalnız ad'}, value: addressForm, onChanged: (v) => setState(() => addressForm = v)),
        const SizedBox(height: 10),
        ChoiceRow(options: const {'siz': 'Rəsmi · “siz”', 'sən': 'Səmimi · “sən”'}, value: tone, onChanged: (v) => setState(() => tone = v)),
        const SizedBox(height: 18),
        if (address.isNotEmpty)
          RCard(
            color: Colors.white.withValues(alpha: .85),
            child: Text(
              tone == 'siz'
                  ? '“$address, 35 dəqiqə sonra investor zənginiz var. Brifi hazırlamışam.”'
                  : '“$address, 35 dəqiqə sonra investor zəngin var. Brifi hazırlamışam.”',
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
          ),
      ]);

  Widget _biz() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h('Hansı işləri idarə edirsiniz?', 'Şirkətlər, layihələr, brendlər. Hər birinə rəng verirəm ki, təqvimdə və maliyyədə ayrılsın.'),
        Row(children: [
          Expanded(
            child: TextField(
              controller: bizName,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => _addBiz(),
              decoration: const InputDecoration(hintText: 'Məsələn: Parla'),
            ),
          ),
          const SizedBox(width: 8),
          CircleIconButton(icon: Icons.add, dark: true, onTap: _addBiz, tooltip: 'Əlavə et'),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final b in businesses)
            InputChip(
              label: Text(str(b['name'])),
              avatar: Dot(bizColor(b), size: 10),
              backgroundColor: Colors.white,
              onDeleted: () => setState(() => businesses.remove(b)),
            ),
        ]),
        if (businesses.isEmpty)
          const Text('Sonra da əlavə edə bilərsiniz.', style: TextStyle(color: RC.muted)),
      ]);

  Widget _family() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h('Ailə', 'Uşağınız varsa, yuxu, yemək və həkim vaxtlarını da izləyim. Bu addımı keçə bilərsiniz.'),
        TextField(controller: childName, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(hintText: 'Uşağın adı')),
        const SizedBox(height: 12),
        Pill(
          childBirth == null ? 'Doğum tarixi' : '${dayMonth(childBirth!)} ${childBirth!.year}',
          icon: Icons.cake_outlined,
          onTap: () async {
            final now = DateTime.now();
            final d = await showDatePicker(context: context, initialDate: childBirth ?? DateTime(now.year - 1, now.month), firstDate: DateTime(now.year - 18), lastDate: now);
            if (d != null) setState(() => childBirth = d);
          },
        ),
        if (childBirth != null) ...[
          const SizedBox(height: 10),
          Text('${ageMonths(childBirth!, DateTime.now())} aylıq', style: const TextStyle(color: RC.muted)),
        ],
      ]);

  Widget _rhythm() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h('Gün ritmi', 'Səhər brifini nə vaxt göndərim, hansı saatları heç kimə verməyim?'),
        RCard(
          child: Column(children: [
            _timeRow('Səhər brifi', briefTime, (v) => briefTime = v),
            const Divider(height: 22),
            _timeRow('Ailə vaxtı başlayır', quietFrom, (v) => quietFrom = v),
            const Divider(height: 22),
            _timeRow('Ailə vaxtı bitir', quietTo, (v) => quietTo = v),
          ]),
        ),
        const SizedBox(height: 6),
        const Text('Aylıq şəxsi büdcə', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        TextField(
          controller: budget,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(hintText: 'məsələn 3800', suffixText: '₼'),
        ),
        const SizedBox(height: 6),
        const Text('Proqnoz bu rəqəmə görə xəbərdarlıq edir.', style: TextStyle(color: RC.muted, fontSize: 13)),
      ]);

  Widget _timeRow(String label, String value, void Function(String) set) => Row(children: [
        Expanded(child: Text(label)),
        Pill(value, icon: Icons.schedule, onTap: () async {
          final v = await _time(value);
          if (v != null) setState(() => set(v));
        }),
      ]);

  Widget _ready() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _h('Hazırdır, $address', 'Son iki seçim.'),
        RCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Bildirişlər', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const Text('Görüşdən 30 dəqiqə əvvəl, ödənişdən bir gün qabaq, səhər brifi və axşam yekunu.', style: TextStyle(color: RC.muted)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.notifications_outlined, size: 18),
              label: const Text('Bildirişlərə icazə ver'),
              onPressed: () async {
                final ok = await Notifier.instance.requestPermission();
                if (mounted) toast(context, ok ? 'Bildirişlər açıqdır.' : 'İcazə verilmədi. Ayarlardan aça bilərsiniz.');
              },
            ),
          ]),
        ),
        RCard(
          child: SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: samples,
            onChanged: (v) => setState(() => samples = v),
            title: const Text('Nümunə məlumatla başla', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Hər ekranı sınamaq üçün nümunə görüşlər, xərclər və insanlar. İstədiyiniz vaxt silə bilərsiniz.'),
          ),
        ),
      ]);
}
