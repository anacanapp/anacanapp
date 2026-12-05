// Ported from: src/components/BirthOnboardingModal.tsx
//
// Pregnancy → motherhood transition: birth date, baby name(s) + gender, delivery type, optional birth weight /
// height, then profiles (legacy single-baby fields from the first baby) and one user_children row per baby
// (idempotent by name + birth date; the original due date is copied for corrected age). Multiples
// (profiles.baby_count) collect every baby separately; single-baby families see the original layout.

import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth.dart';
import '../../core/data/data.dart' show dbProvider;
import '../../core/i18n/i18n.dart' hide rtlX;
import '../../design/design.dart';
import '../../state/user_store.dart';

/// Opens the modal (`isOpen` + `onClose` + `onComplete`).
Future<void> showBirthOnboardingModal(BuildContext context, {required VoidCallback onComplete}) => showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'birth-onboarding',
      // `bg-black/60 backdrop-blur-sm`
      barrierColor: const Color(0x99000000),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, _, _) => BirthOnboardingModal(onClose: () => Navigator.of(context).pop(), onComplete: () {
        Navigator.of(context).pop();
        onComplete();
      }),
      transitionBuilder: (context, animation, _, child) => FadeTransition(opacity: animation, child: child),
    );

class _Baby {
  _Baby({this.name = ''});
  String name;
  String gender = 'boy';
  String weight = '';
  String height = '';
}

class BirthOnboardingModal extends ConsumerStatefulWidget {
  const BirthOnboardingModal({super.key, required this.onClose, required this.onComplete});
  final VoidCallback onClose;
  final VoidCallback onComplete;
  @override
  ConsumerState<BirthOnboardingModal> createState() => _BirthOnboardingModalState();
}

class _BirthOnboardingModalState extends ConsumerState<BirthOnboardingModal> with SingleTickerProviderStateMixin {
  static const int totalSteps = 4;
  int _step = 1;
  bool _loading = false;
  DateTime? _birthDate = DateTime.now();
  late final List<_Baby> _babies;
  String _delivery = 'natural';
  late final AnimationController _enter = AnimationController.unbounded(vsync: this, value: 0);

  int get _babyCount => ((ref.read(authProfileProvider)?.babyCount ?? 1).clamp(1, 4));
  bool get _multiple => _babies.length > 1;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(authProfileProvider);
    _babies = [for (var i = 0; i < _babyCount; i++) _Baby(name: i == 0 ? (profile?.babyName ?? '') : '')];
    // `initial={{scale: .9, opacity: 0, y: 20}} animate={{scale: 1, opacity: 1, y: 0}}` (framer default spring).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (AnacanTokens.of(context).lite || animationsDisabled(context)) {
        _enter.value = 1;
      } else {
        _enter.animateWith(SpringSimulation(ASprings.transform, 0, 1, 0));
      }
    });
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  List<({String value, String label, String emoji, String description})> get _deliveryOptions => [
        (value: 'natural', label: tr('birthonboardingmodal_tebii_dogus_d7dea2', 'Təbii doğuş'), emoji: '🌸', description: tr('birthonboardingmodal_vaginal_dogus_e137c8', 'Vaginal doğuş')),
        (value: 'cesarean', label: tr('birthonboardingmodal_qeyseriyye_d8c1b4', 'Qeysəriyyə'), emoji: '🏥', description: tr('birthonboardingmodal_sezaryen_emeliyyati_120bc4', 'Sezaryen əməliyyatı')),
        (value: 'assisted', label: tr('birthonboardingmodal_komekli_dogus_9ccc60', 'Köməkli doğuş'), emoji: '🩺', description: 'Vakuum/forseps'),
      ];

  String _nth(int i) => tr('birthonboardingmodal_n_ci_korpe', '{n}-ci körpə').replaceFirst('{n}', '${i + 1}');

  String _ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _toast(String title, String? description, {bool destructive = false}) {
    try {
      AToastHost.of(context).show(title: title, description: description, destructive: destructive);
    } catch (_) {}
  }

  Future<void> _complete() async {
    final user = ref.read(authUserProvider);
    final profile = ref.read(authProfileProvider);
    if (user == null || _birthDate == null || _babies.any((b) => b.name.trim().isEmpty)) {
      _toast(tr('birthonboardingmodal_xeta_3cdbb6', 'Xəta'), tr('birthonboardingmodal_zeruri_saheleri_doldurun_ab6828', 'Zəruri sahələri doldurun'), destructive: true);
      return;
    }
    setState(() => _loading = true);
    final db = ref.read(dbProvider);
    try {
      final birth = _ymd(_birthDate!);
      final first = _babies.first;
      final deliveryLabel = _deliveryOptions.where((d) => d.value == _delivery).firstOrNull?.label ?? _delivery;
      // Legacy single-baby profile fields from the FIRST baby (partner screens still read them).
      await db.from('profiles').update({
        'life_stage': 'mommy',
        'baby_name': first.name.trim(),
        'baby_birth_date': birth,
        'baby_gender': first.gender,
        'birth_weight_kg': first.weight.isEmpty ? null : double.tryParse(first.weight),
        'birth_height_cm': first.height.isEmpty ? null : double.tryParse(first.height),
        'delivery_type': _delivery,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('user_id', user.id);
      // One user_children row per baby (read existing rows, insert only missing: the unique index is partial).
      final existing = await db.query(() => db.from('user_children').select('name, birth_date').eq('user_id', user.id).eq('is_active', true));
      final keys = {for (final c in existing.data ?? const <Map<String, dynamic>>[]) '${c['name']}::${c['birth_date']}'};
      // Premature support: copy the original EDD (or LMP + 280 days) to each baby.
      String? due = profile?.dueDate;
      if (due == null && profile?.lastPeriodDate != null) {
        final lmp = DateTime.tryParse(profile!.lastPeriodDate!);
        if (lmp != null) due = _ymd(DateTime(lmp.year, lmp.month, lmp.day + 280));
      }
      for (var i = 0; i < _babies.length; i++) {
        final baby = _babies[i];
        final name = baby.name.trim();
        if (keys.contains('$name::$birth')) continue;
        await db.query(() => db.from('user_children').insert({
              'user_id': user.id,
              'name': name,
              'birth_date': birth,
              'due_date': due,
              'gender': baby.gender,
              'avatar_emoji': baby.gender == 'girl' ? '👧' : '👦',
              'is_active': true,
              'sort_order': i,
              'notes': tr('birthonboardingmodal_notes_template', 'Doğum çəkisi: {weight} {weightUnit}, Boy: {height} {heightUnit}, Doğum tipi: {type}')
                  .replaceFirst('{weight}', baby.weight.isEmpty ? '-' : baby.weight)
                  .replaceFirst('{weightUnit}', tr('unit_kg', 'kq'))
                  .replaceFirst('{height}', baby.height.isEmpty ? '-' : baby.height)
                  .replaceFirst('{heightUnit}', tr('unit_cm', 'sm'))
                  .replaceFirst('{type}', deliveryLabel),
            }));
      }
      ref.read(userStoreProvider.notifier).setLifeStage('mommy');
      final names = _babies.map((b) => b.name.trim()).join(' & ');
      _toast(tr('birthonboardingmodal_tebrik_edirik_4dc427', 'Təbrik edirik! 🎉'), '$names ${tr('birth_welcome_world', 'dünyaya xoş gəldi! Analıq səyahətinizə başlayırıq.')}');
      widget.onComplete();
    } catch (error) {
      _toast(tr('birthonboardingmodal_xeta_bas_verdi_f22fba', 'Xəta baş verdi'), '$error', destructive: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _canProceed => switch (_step) {
        1 => _birthDate != null,
        2 => _babies.every((b) => b.name.trim().length >= 2),
        _ => true,
      };

  @override
  Widget build(BuildContext context) {
    final dark = AnacanTokens.of(context).isDark;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final a = context.a;
    final soft = AV4.soft2(context);
    final fill = AV4.fieldFill(context, inCard: true);
    // v4 sheet header: coral tint icon tile, title 20 w600, sub 13 soft, round close, segmented coral progress.
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: a.coralSoft, borderRadius: BorderRadius.circular(16)),
            alignment: Alignment.center,
            child: AIcon(AIcons.baby, size: 26, strokeWidth: 1.8, color: a.coralText),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('birthonboardingmodal_tebrik_edirik_4dc427', 'Təbrik edirik! 🎉'),
                  style: AV4.text(20, weight: FontWeight.w600, ls: -0.01, height: 1.3, color: a.ink)),
              const SizedBox(height: 2),
              Text(
                _multiple
                    ? tr('birthonboardingmodal_korpeleriniz_haqqinda_melumat', 'Körpələriniz haqqında məlumat verin')
                    : tr('birthonboardingmodal_korpeniz_haqqinda_melumat_verin_7560c6', 'Körpəniz haqqında məlumat verin'),
                style: AV4.text(13, weight: FontWeight.w500, height: 1.4, color: soft),
              ),
            ]),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: widget.onClose,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: AIcon(AIcons.x, size: 16, strokeWidth: 1.8, color: a.ink),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          for (var i = 0; i < totalSteps; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: 6,
                decoration: BoxDecoration(color: i < _step ? a.coral : (dark ? a.line : V4.track), borderRadius: BorderRadius.circular(999)),
              ),
            ),
          ],
        ]),
      ]),
    );

    Widget stepHead(AIconData icon, String title, String sub) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(children: [
            Container(
              width: 60,
              height: 60,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: a.coralSoft, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: AIcon(icon, size: 28, strokeWidth: 1.8, color: a.coralText),
            ),
            Text(title, textAlign: TextAlign.center, style: AV4.text(18, weight: FontWeight.w600, ls: -0.01, height: 1.35, color: a.ink)),
            const SizedBox(height: 2),
            Text(sub, textAlign: TextAlign.center, style: AV4.text(13.5, weight: FontWeight.w500, height: 1.45, color: soft)),
          ]),
        );

    Widget input(String value, ValueChanged<String> onChanged, {required String placeholder, double height = 56, double fontSize = 18, bool center = true, AIconData? icon, bool numeric = false, bool autofocus = false}) =>
        SizedBox(
          height: height,
          child: TextFormField(
            initialValue: value,
            autofocus: autofocus,
            onChanged: onChanged,
            textAlign: center ? TextAlign.center : TextAlign.start,
            keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true) : null,
            // `text-lg` loses to keyboard.css on phones: max(16px, 1em) of the 16px dialog.
            style: AV4.text(phoneInputFontSize(context, fontSize), weight: FontWeight.w500, color: a.ink, height: 1.3),
            cursorColor: a.coral,
            // v4 in-card field: soft fill, 1px line, radius 22; coral focus ring.
            decoration: InputDecoration(
              hintText: placeholder,
              hintStyle: AV4.text(phoneInputFontSize(context, fontSize), weight: FontWeight.w500, color: AV4.placeholder(context), height: 1.3),
              filled: true,
              fillColor: fill,
              contentPadding: EdgeInsetsDirectional.only(start: icon != null ? 40 : 18, end: 18),
              prefixIcon: icon != null ? Padding(padding: const EdgeInsetsDirectional.only(start: 14, end: 8), child: AIcon(icon, size: 18, color: soft)) : null,
              prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: a.line)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: a.coral, width: 1.5)),
            ),
          ),
        );

    Widget genderButtons(_Baby baby) => Row(children: [
          for (final (i, (value, label, emoji, bg, border)) in [
            ('boy', tr('birthonboardingmodal_oglan_e9715e', 'Oğlan'), '👦', a.blue1, a.blueInk),
            ('girl', tr('birthonboardingmodal_qiz_79bf6b', 'Qız'), '👧', a.coralSoft, a.coral),
          ].indexed) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(
              child: PressScale(
                onTap: () => setState(() => baby.gender = value),
                // v4 big choice: selected = 1.5px tint border + tint bg; idle = soft fill with a 1px line.
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: baby.gender == value ? bg : fill,
                    border: Border.all(color: baby.gender == value ? border : a.line, width: baby.gender == value ? 1.5 : 1),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(children: [
                    Padding(padding: EdgeInsets.only(bottom: _multiple ? 4 : 6), child: Text(emoji, style: TextStyle(fontSize: _multiple ? 24 : 30))),
                    Text(label, style: AV4.text(14, weight: FontWeight.w600, color: baby.gender == value ? border : a.ink)),
                  ]),
                ),
              ),
            ),
          ],
        ]);

    final locale = currentLanguage();
    late final Widget content;
    switch (_step) {
      case 1:
        content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          stepHead(
            AIcons.calendar,
            tr('birthonboardingmodal_dogum_tarixi_d96907', 'Doğum tarixi'),
            _multiple ? tr('birthonboardingmodal_korpeleriniz_ne_vaxt_doguldu', 'Körpələriniz nə vaxt doğuldu?') : tr('birthonboardingmodal_korpeniz_ne_vaxt_doguldu_165d80', 'Körpəniz nə vaxt doğuldu?'),
          ),
          GestureDetector(
            onTap: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(context: context, initialDate: _birthDate ?? now, firstDate: DateTime(2020, 1, 1), lastDate: now);
              if (picked != null) setState(() => _birthDate = picked);
            },
            // v4 date field inside the card: soft fill, 1px line, radius 22, leading icon 18 soft.
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(color: fill, border: Border.all(color: a.line), borderRadius: BorderRadius.circular(22)),
              child: Row(children: [
                AIcon(AIcons.calendar, size: 18, color: soft),
                const SizedBox(width: 10),
                Text(
                  _birthDate != null ? formatDatePattern(_birthDate!, 'd MMMM yyyy', language: locale) : tr('birthonboardingmodal_tarix_secin_3377b4', 'Tarix seçin'),
                  style: AV4.text(15, weight: FontWeight.w500, color: _birthDate == null ? AV4.placeholder(context) : a.ink),
                ),
              ]),
            ),
          ),
        ]);
      case 2:
        content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          stepHead(
            AIcons.heart,
            _multiple ? tr('birthonboardingmodal_korpelerin_adlari', 'Körpələrin adları') : tr('birthonboardingmodal_korpenin_adi_8a4e9e', 'Körpənin adı'),
            _multiple ? tr('birthonboardingmodal_balaca_mocuzelerinizin_adlari_nedir', 'Balaca möcüzələrinizin adları nədir?') : tr('birthonboardingmodal_balaca_mocuzenizin_adi_nedir_d5c071', 'Balaca möcüzənizin adı nədir?'),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: _multiple ? 320 : double.infinity),
            child: SingleChildScrollView(
              child: Column(children: [
                for (final (i, baby) in _babies.indexed)
                  Container(
                    margin: EdgeInsets.only(top: i > 0 ? 12 : 0),
                    padding: _multiple ? const EdgeInsets.all(12) : EdgeInsets.zero,
                    decoration: _multiple ? BoxDecoration(border: Border.all(color: a.line), borderRadius: BorderRadius.circular(22)) : null,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (_multiple)
                        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_nth(i), style: AV4.text(12, weight: FontWeight.w600, color: a.coralText))),
                      input(baby.name, (v) => setState(() => baby.name = v),
                          placeholder: tr('birthonboardingmodal_korpenin_adini_daxil_edin_7deaac', 'Körpənin adını daxil edin'),
                          height: _multiple ? 48 : 56,
                          fontSize: _multiple ? 16 : 18,
                          autofocus: i == 0),
                      SizedBox(height: _multiple ? 12 : 16),
                      genderButtons(baby),
                    ]),
                  ),
              ]),
            ),
          ),
        ]);
      case 3:
        content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          stepHead(AIcons.stethoscope, tr('birthonboardingmodal_dogum_tipi_c2efb4', 'Doğum tipi'), tr('birthonboardingmodal_dogum_nece_bas_tutdu_f27265', 'Doğum necə baş tutdu?')),
          for (final (i, o) in _deliveryOptions.indexed)
            Padding(
              padding: EdgeInsets.only(top: i > 0 ? 8 : 0),
              child: PressScale(
                scale: 0.98,
                onTap: () => setState(() => _delivery = o.value),
                // v4 option row: selected = 1.5px coral border + coral tint; emoji in a tint tile.
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: _delivery == o.value ? a.coralSoft : fill,
                    border: Border.all(color: _delivery == o.value ? a.coral : a.line, width: _delivery == o.value ? 1.5 : 1),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(14)),
                      child: Text(o.emoji, style: const TextStyle(fontSize: 22)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(o.label, style: AV4.text(15, weight: FontWeight.w600, color: a.ink)),
                        Text(o.description, style: AV4.text(12, weight: FontWeight.w500, color: soft)),
                      ]),
                    ),
                    if (_delivery == o.value) AIcon(AIcons.check, size: 20, strokeWidth: 2.4, color: a.coralText),
                  ]),
                ),
              ),
            ),
        ]);
      default:
        final cins = trInline('BirthOnboardingModal.tsx', 'Cins:');
        final kq = tr('birthonboardingmodal_ceki_kq_2f7555', 'Çəki (kq)');
        final sm = tr('birthonboardingmodal_boy_sm_3bc841', 'Boy (sm)');
        Widget kv(String k, String v) => Text.rich(TextSpan(children: [
              TextSpan(text: k, style: TextStyle(color: soft, fontWeight: FontWeight.w500)),
              TextSpan(text: v, style: TextStyle(color: a.ink, fontWeight: FontWeight.w600)),
            ]), style: AV4.text(14));
        content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          stepHead(AIcons.sparkles, tr('birthonboardingmodal_dogum_olculeri_674a98', 'Doğum ölçüləri'), tr('birthonboardingmodal_isteye_bagli_sonra_da_elave_ede_bilersin_ade2f0', 'İstəyə bağlı - sonra da əlavə edə bilərsiniz')),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: _multiple ? 240 : double.infinity),
            child: SingleChildScrollView(
              child: Column(children: [
                for (final (i, baby) in _babies.indexed)
                  Container(
                    margin: EdgeInsets.only(top: i > 0 ? 12 : 0),
                    padding: _multiple ? const EdgeInsets.all(12) : EdgeInsets.zero,
                    decoration: _multiple ? BoxDecoration(border: Border.all(color: a.line), borderRadius: BorderRadius.circular(22)) : null,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (_multiple)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(baby.name.trim().isNotEmpty ? baby.name.trim() : _nth(i), style: AV4.text(12, weight: FontWeight.w600, color: a.coralText)),
                        ),
                      Row(children: [
                        for (final (j, (label, value, icon, hint, set)) in [
                          (kq, baby.weight, AIcons.scale, '3.5', (String v) => baby.weight = v),
                          (sm, baby.height, AIcons.ruler, '50', (String v) => baby.height = v),
                        ].indexed) ...[
                          if (j > 0) const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(label, style: AV4.text(13, weight: FontWeight.w500, color: a.ink))),
                              input(value, (v) => setState(() => set(v)), placeholder: hint, height: 48, fontSize: 16, center: false, icon: icon, numeric: true),
                            ]),
                          ),
                        ],
                      ]),
                    ]),
                  ),
              ]),
            ),
          ),
          Container(
            margin: const EdgeInsets.only(top: 16),
            padding: const EdgeInsets.all(16),
            // v4 coral tint summary card.
            decoration: BoxDecoration(color: a.coralSoft, borderRadius: BorderRadius.circular(22)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  AIcon(AIcons.baby, size: 16, color: a.coralText),
                  const SizedBox(width: 8),
                  Text(tr('birthonboardingmodal_xulase_029c8a', 'Xülasə'), style: AV4.text(15, weight: FontWeight.w600, color: a.ink)),
                ]),
              ),
              for (final (i, baby) in _babies.indexed)
                Container(
                  margin: EdgeInsets.only(top: i > 0 ? 10 : 0),
                  padding: EdgeInsets.only(top: i > 0 ? 10 : 0),
                  decoration: i > 0 ? BoxDecoration(border: Border(top: BorderSide(color: a.coralText.withValues(alpha: 0.18)))) : null,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (_multiple)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(baby.name.trim().isNotEmpty ? baby.name.trim() : _nth(i),
                            style: AV4.text(12, weight: FontWeight.w600, color: a.coralText)),
                      ),
                    Row(children: [
                      Expanded(child: kv(tr('untranslated_ad_w3td2c', 'Ad:'), baby.name)),
                      const SizedBox(width: 8),
                      Expanded(child: kv('$cins ', baby.gender == 'boy' ? tr('birthonboardingmodal_oglan_e9715e', 'Oğlan') : tr('birthonboardingmodal_qiz_79bf6b', 'Qız'))),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: kv('$kq: ', baby.weight.isEmpty ? '-' : baby.weight)),
                      const SizedBox(width: 8),
                      Expanded(child: kv('$sm: ', baby.height.isEmpty ? '-' : baby.height)),
                    ]),
                  ]),
                ),
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.only(top: 10),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: a.coralText.withValues(alpha: 0.18)))),
                child: Row(children: [
                  Expanded(
                    child: kv(tr('untranslated_tarix_15qhck', 'Tarix:'), _birthDate != null ? formatDatePattern(_birthDate!, 'd MMM yyyy', language: locale) : '-'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: kv(tr('untranslated_tip_5d1vhb', 'Tip:'), _deliveryOptions.where((d) => d.value == _delivery).firstOrNull?.label ?? '')),
                ]),
              ),
            ]),
          ),
        ]);
    }

    Widget button(String label, VoidCallback? onTap, {bool outline = false, AIconData? leading, AIconData? trailing, bool spinner = false}) {
      // v4 buttons in a card: primary solid coral pill 52; secondary coral tint pill with coral text.
      final fg = outline ? a.coralText : a.onCoral;
      Widget body = Container(
        height: 52,
        decoration: BoxDecoration(
          color: outline ? a.coralSoft : a.coral,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (spinner)
            SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: a.onCoral))
          else ...[
            if (leading != null) ...[AIcon(leading, size: 16, color: fg, mirrorInRtl: leading == AIcons.chevronLeft), const SizedBox(width: 4)],
            Text(label, style: AV4.text(15, weight: FontWeight.w600, color: fg, height: 1.2)),
            if (trailing != null) ...[const SizedBox(width: 4), AIcon(trailing, size: 16, color: fg, mirrorInRtl: true)],
          ],
        ]),
      );
      if (onTap == null) body = Opacity(opacity: 0.45, child: body);
      return Expanded(child: GestureDetector(onTap: onTap, child: body));
    }

    final footer = Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Row(children: [
        if (_step > 1) ...[
          button(tr('common_geri', 'Geri'), () => setState(() => _step--), outline: true, leading: AIcons.chevronLeft),
          const SizedBox(width: 12),
        ],
        if (_step < totalSteps)
          button(tr('untranslated_davam_et_rchhd5', 'Davam et'), _canProceed ? () => setState(() => _step++) : null, trailing: AIcons.chevronRight)
        else
          button(tr('common_tamamla', 'Tamamla'), _loading ? null : _complete, leading: _loading ? null : AIcons.sparkles, spinner: _loading),
      ]),
    );

    return SafeArea(
      child: Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: AnimatedBuilder(
          animation: _enter,
          builder: (context, child) => Opacity(
            opacity: _enter.value.clamp(0.0, 1.0),
            child: Transform.translate(offset: Offset(0, 20 * (1 - _enter.value)), child: Transform.scale(scale: 0.9 + 0.1 * _enter.value, child: child)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            // v4 white card, radius 28.
            child: Material(
              color: a.surface,
              borderRadius: BorderRadius.circular(28),
              clipBehavior: Clip.antiAlias,
              elevation: 0,
              shadowColor: const Color(0x00000000),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                header,
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(position: Tween<Offset>(begin: Offset(rtlX(0.05, rtl), 0), end: Offset.zero).animate(animation), child: child),
                    ),
                    child: KeyedSubtree(key: ValueKey('step$_step'), child: content),
                  ),
                ),
                footer,
              ]),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
