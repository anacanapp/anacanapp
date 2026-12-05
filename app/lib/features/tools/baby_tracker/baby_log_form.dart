// v4 artboard QeydElave.dc.html ("Yeni qeyd"): the detailed entry form of the Baby tracker, pushed above the shell.
//
// Writes one baby_logs row through the offline outbox (useBabyLogs.addLog) with the chosen date and time:
// - Qida / Ana südü: breast_left | breast_right with start = chosen time, end = start + minutes.
// - Qida / Butulka: formula, notes "<ml> ml" (same 1–1000 ml validation and toast as the inline formula save).
// - Qida / Əlavə qida: solid, notes = food (max 80 characters, like the inline solid save).
// - Yuxu: sleep with start = chosen time, end = start + minutes; the day / night choice is written into notes.
// - Bez: diaper wet | dirty | mixed (the 10th change of a day unlocks diaper_hero, like the quick buttons).
// The optional note is appended to notes (" · note"). A future time is rejected.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Material, MaterialType, showDatePicker, showTimePicker, TimeOfDay;

import '../../../core/i18n/language_controller.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../domain/baby/baby_logs_range.dart';
import '../../../domain/js_compat.dart';
import '../../baby/hooks/baby_services.dart';
import '../../baby/hooks/use_baby_care_actions.dart';
import '../../baby/hooks/use_baby_logs.dart';
import 'baby_dates.g.dart';
import 'bt_v4.dart';

const String _f = 'baby_log_form.dart';
const int _diaperHeroAfter = 9;

/// 'sleep' | 'feeding' | 'diaper'
typedef BtCategory = String;

/// 'breast' | 'bottle' | 'solid'
typedef BtFeedType = String;

/// Opens the form above everything (full screen, slides up).
Future<void> showBabyLogForm(
  BuildContext context, {
  required BtCategory category,
  required BtFeedType feedType,
  required bool showBreast,
  required int feedingsToday,
  required int diapersToday,
  required VoidCallback onSaved,
}) =>
    Navigator.of(context, rootNavigator: true).push<void>(PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (ctx, _, _) => BabyLogForm(
        initialCategory: category,
        initialFeedType: feedType,
        showBreast: showBreast,
        feedingsToday: feedingsToday,
        diapersToday: diapersToday,
        onSaved: onSaved,
        onClose: () => Navigator.of(ctx).maybePop(),
      ),
      transitionsBuilder: (ctx, animation, _, child) => SlideTransition(
        position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: FadeTransition(opacity: animation, child: child),
      ),
    ));

class BabyLogForm extends ConsumerStatefulWidget {
  const BabyLogForm({
    super.key,
    this.initialCategory = 'feeding',
    this.initialFeedType = 'breast',
    this.showBreast = true,
    this.feedingsToday = 0,
    this.diapersToday = 0,
    this.onSaved,
    required this.onClose,
    this.initialTime,
  });
  final BtCategory initialCategory;
  final BtFeedType initialFeedType;

  /// Breastfeeding is offered until the second birthday.
  final bool showBreast;
  final int feedingsToday;
  final int diapersToday;
  final VoidCallback? onSaved;
  final VoidCallback onClose;

  /// Defaults to now (tests / goldens pin it).
  final DateTime? initialTime;

  @override
  ConsumerState<BabyLogForm> createState() => _BabyLogFormState();
}

class _BabyLogFormState extends ConsumerState<BabyLogForm> {
  late BtCategory _cat = widget.initialCategory;
  late BtFeedType _type = !widget.showBreast && widget.initialFeedType == 'breast' ? 'bottle' : widget.initialFeedType;
  String _side = 'left';
  String _diaper = 'wet';
  bool _night = false;
  late DateTime _at = widget.initialTime ?? DomainClock.now();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _toast({String? title, String? description, bool destructive = false}) {
    if (!mounted) return;
    AToastHost.of(context).show(title: title, description: description, destructive: destructive);
  }

  String _withNote(String? base) {
    final note = _note.text.trim();
    if (note.isEmpty) return base ?? '';
    return base == null || base.isEmpty ? note : '$base · $note';
  }

  Future<void> _pickDate() async {
    final now = DomainClock.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _at.isAfter(now) ? now : _at,
      firstDate: DateTime(now.year, now.month, now.day - 89),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    setState(() => _at = DateTime(picked.year, picked.month, picked.day, _at.hour, _at.minute));
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay(hour: _at.hour, minute: _at.minute));
    if (picked == null || !mounted) return;
    setState(() => _at = DateTime(_at.year, _at.month, _at.day, picked.hour, picked.minute));
  }

  /// Positive whole minutes up to [max], or null (toast shown).
  int? _minutes(int max) {
    final n = jsNumber(_amount.text.trim().replaceFirst(',', '.'));
    final m = n.isFinite ? jsRound(n) : double.nan;
    if (!m.isFinite || m <= 0 || m > max) {
      _toast(title: formatTrInline(_f, 'Müddəti 1–{inline_0} dəqiqə arasında daxil edin', [max]), destructive: true);
      return null;
    }
    return m.toInt();
  }

  Future<void> _save() async {
    if (_busy) return;
    final start = _at;
    if (start.isAfter(DomainClock.now().add(const Duration(minutes: 1)))) {
      _toast(title: trInline(_f, 'Gələcək vaxt seçmək olmaz'), destructive: true);
      return;
    }
    final services = ref.read(babyCareServicesProvider);
    final logs = ref.read(babyLogsActionsProvider);
    late final Future<AddLogResult> Function() write;
    late final String savedTitle;
    String? savedDescription;
    String? achievement;

    if (_cat == 'feeding' && _type == 'bottle') {
      final amount = jsRound(jsNumber(_amount.text.trim().replaceFirst(',', '.')));
      if (!amount.isFinite || amount <= 0 || amount > 1000) {
        _toast(title: bc('babytracker_ml_invalid'), destructive: true);
        return;
      }
      final ml = amount.toInt();
      write = () => logs.addLog(logType: 'feeding', feedType: 'formula', startTime: jsToIsoString(start), notes: _withNote('$ml ml'));
      savedTitle = '${bc('babytracker_formula')} $ml ml ${bc('babytracker_saved')}';
    } else if (_cat == 'feeding' && _type == 'solid') {
      final trimmed = _amount.text.trim();
      final name = trimmed.length > 80 ? trimmed.substring(0, 80) : trimmed;
      if (name.isEmpty) {
        _toast(title: trInline(_f, 'Nə yediyini yazın'), destructive: true);
        return;
      }
      write = () => logs.addLog(logType: 'feeding', feedType: 'solid', startTime: jsToIsoString(start), notes: _withNote(name));
      savedTitle = '$name ${bc('babytracker_saved')}';
    } else if (_cat == 'feeding') {
      final m = _minutes(180);
      if (m == null) return;
      final note = _withNote(null);
      write = () => logs.addLog(
            logType: 'feeding',
            feedType: _side == 'left' ? 'breast_left' : 'breast_right',
            startTime: jsToIsoString(start),
            endTime: jsToIsoString(start.add(Duration(minutes: m))),
            notes: note.isEmpty ? null : note,
          );
      savedTitle = _side == 'left' ? bc('babytracker_left_done') : bc('babytracker_right_done');
      savedDescription = '${bc('babytracker_duration')}: ${formatClockSeconds(m * 60)}';
      if (widget.feedingsToday >= feedingProAfter) achievement = 'feeding_pro';
    } else if (_cat == 'sleep') {
      final m = _minutes(1440);
      if (m == null) return;
      final kind = _night ? trInline(_f, 'Gecə yuxusu') : trInline(_f, 'Gündüz yuxusu');
      write = () => logs.addLog(
            logType: 'sleep',
            startTime: jsToIsoString(start),
            endTime: jsToIsoString(start.add(Duration(minutes: m))),
            notes: _withNote(kind),
          );
      savedTitle = bc('babytracker_sleep_ended');
      savedDescription = '${bc('babytracker_slept')}: ${formatClockSeconds(m * 60)}';
    } else {
      final note = _withNote(null);
      write = () => logs.addLog(logType: 'diaper', diaperType: _diaper, startTime: jsToIsoString(start), notes: note.isEmpty ? null : note);
      savedTitle = '${bc('babytracker_diaper_saved')}: ${_diaper == 'wet' ? bc('babytracker_diaper_wet') : _diaper == 'dirty' ? bc('babytracker_diaper_dirty') : bc('babytracker_diaper_mixed')}';
      if (widget.diapersToday >= _diaperHeroAfter) achievement = 'diaper_hero';
    }

    setState(() => _busy = true);
    try {
      unawaited(services.hapticLight());
      final res = await write();
      if (res.error != null) {
        _toast(title: bc('babytracker_save_error'), destructive: true);
        return;
      }
      widget.onSaved?.call();
      _toast(title: savedTitle, description: savedDescription);
      if (achievement != null) unawaited(services.unlockAchievement(achievement, 'mommy'));
      if (mounted) widget.onClose();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final pad = MediaQuery.paddingOf(context);
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final months = kBabyMonthShort[lang] ?? kBabyMonthShort['az']!;
    final dateText = '${_at.day} ${months[_at.month - 1]} ${_at.year}';
    final timeText = timeOfDay(_at);

    const cats = ['sleep', 'feeding', 'diaper'];
    String catLabel(String c) => c == 'sleep' ? trInline(_f, 'Yuxu') : c == 'feeding' ? trInline(_f, 'Qida') : trInline(_f, 'Bez');
    final types = [if (widget.showBreast || _type == 'breast') 'breast', 'bottle', 'solid'];
    String typeLabel(String t) => t == 'breast' ? trInline(_f, 'Ana südü') : t == 'bottle' ? trInline(_f, 'Butulka') : trInline(_f, 'Əlavə qida');
    final amountLabel = _cat == 'sleep' || _type == 'breast'
        ? trInline(_f, 'Müddət (dəqiqə)')
        : _type == 'bottle'
            ? trInline(_f, 'Miqdar (ml)')
            : trInline(_f, 'Nə yedi, nə qədər?');
    final amountPh = _cat == 'sleep'
        ? trInline(_f, 'Məs.: 60')
        : _type == 'breast'
            ? trInline(_f, 'Məs.: 15')
            : _type == 'bottle'
                ? trInline(_f, 'Məs.: 150')
                : trInline(_f, 'Məs.: tərəvəz püresi, 120 q');

    Widget group(String label, Widget child, {double gap = 10}) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [BtFieldLabel(label), SizedBox(height: gap), child],
        );
    Widget wrapRow(List<Widget> children) => Wrap(spacing: 8, runSpacing: 8, children: children);

    final amountField = group(
      amountLabel,
      BtTextField(
        key: ValueKey(_cat == 'feeding' && _type == 'bottle' ? 'bt-ml' : 'bt-amount'),
        controller: _amount,
        label: amountLabel,
        placeholder: amountPh,
        decimal: _cat == 'sleep' || _type != 'solid',
        maxLength: _cat == 'feeding' && _type == 'solid' ? 80 : null,
        onSubmitted: () => unawaited(_save()),
      ),
      gap: 8,
    );

    // Diaper state: Nəm (green), Çirkli (amber), Qarışıq (coral); the chosen one is tinted with its border.
    const diaperDefs = [
      ('wet', V4Auto(0xFFE7F4EA), V4Auto(0xFF1F5C32), V4Auto(0xFFB9D9C1)),
      ('dirty', V4Auto(0xFFFFF0DC), V4Auto(0xFF7A4700), V4Auto(0xFFF2D3A6)),
      ('mixed', V4Auto(0xFFFFE7E1), V4Auto(0xFF9E2B2E), V4Auto(0xFFF0C3C7)),
    ];
    String diaperLabel(String k) => k == 'wet' ? trInline(_f, 'Nəm') : k == 'dirty' ? trInline(_f, 'Çirkli') : trInline(_f, 'Qarışıq');

    final sections = <Widget>[
      group(
        trInline(_f, 'Nə qeyd edirik?'),
        Row(children: [
          for (var i = 0; i < cats.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: BtCategoryButton(
                key: ValueKey('bt-cat-${cats[i]}'),
                label: catLabel(cats[i]),
                selected: _cat == cats[i],
                onTap: () => setState(() => _cat = cats[i]),
              ),
            ),
          ],
        ]),
      ),
      if (_cat == 'feeding') ...[
        group(
          trInline(_f, 'Qida növü'),
          wrapRow([
            for (final t in types)
              BtOptionChip.feed(key: ValueKey('bt-type-$t'), label: typeLabel(t), selected: _type == t, onTap: () => setState(() => _type = t)),
          ]),
        ),
        if (_type == 'breast')
          group(
            trInline(_f, 'Hansı döş?'),
            wrapRow([
              for (final s in const ['left', 'right'])
                BtOptionChip.solid(
                  key: ValueKey('bt-side-$s'),
                  label: s == 'left' ? trInline(_f, 'Sol') : trInline(_f, 'Sağ'),
                  selected: _side == s,
                  onTap: () => setState(() => _side = s),
                ),
            ]),
          ),
        amountField,
      ],
      if (_cat == 'diaper')
        group(
          trInline(_f, 'Bezin vəziyyəti'),
          wrapRow([
            for (final d in diaperDefs)
              BtOptionChip(
                key: ValueKey('bt-form-diaper-${d.$1}'),
                label: diaperLabel(d.$1),
                selected: _diaper == d.$1,
                onTap: () => setState(() => _diaper = d.$1),
                bg: _diaper == d.$1 ? d.$2 : V4.white,
                fg: d.$3,
                border: _diaper == d.$1 ? d.$4 : V4.white,
              ),
          ]),
        ),
      if (_cat == 'sleep') ...[
        group(
          trInline(_f, 'Yuxu növü'),
          wrapRow([
            BtOptionChip.solid(key: const ValueKey('bt-sleep-day'), label: trInline(_f, 'Gündüz yuxusu'), selected: !_night, onTap: () => setState(() => _night = false)),
            BtOptionChip.solid(key: const ValueKey('bt-sleep-night'), label: trInline(_f, 'Gecə yuxusu'), selected: _night, onTap: () => setState(() => _night = true)),
          ]),
        ),
        amountField,
      ],
      group(
        trInline(_f, 'Tarix və vaxt'),
        Row(children: [
          Expanded(child: BtPickerPill(key: const ValueKey('bt-date'), svg: BtV4.icCalendar, text: dateText, label: trInline(_f, 'Tarix'), onTap: () => unawaited(_pickDate()))),
          const SizedBox(width: 10),
          Expanded(child: BtPickerPill(key: const ValueKey('bt-time'), svg: BtV4.icClock, text: timeText, label: trInline(_f, 'Vaxt'), onTap: () => unawaited(_pickTime()))),
        ]),
      ),
      group(
        trInline(_f, 'Qeyd'),
        BtTextField(
          key: const ValueKey('bt-note'),
          controller: _note,
          label: trInline(_f, 'Qeyd'),
          placeholder: trInline(_f, 'Məs.: yeni dad — brokoli, yaxşı qəbul etdi'),
          multiline: true,
          maxLength: 300,
        ),
        gap: 8,
      ),
    ];

    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: V4Auto(0xFFF8EEEC),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [V4Auto(0xFFF7C9CB), V4Auto(0xFFFBE4E2), V4Auto(0xFFF8EEEC)],
            stops: [0, 220 / 844, 1],
          ),
        ),
        child: AScope(
          child: Column(children: [
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(20, pad.top + 11, 20, 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    BtCircle(svg: BtV4.icClose, label: trInline(_f, 'Bağla'), onTap: widget.onClose),
                    const SizedBox(width: 12),
                    Expanded(child: Semantics(header: true, child: Text(trInline(_f, 'Yeni qeyd'), style: V4.t(17, weight: FontWeight.w500, color: BtV4.ink2, height: 1.26)))),
                    const SizedBox(width: 12),
                    BtCircle(key: const ValueKey('bt-log-check'), svg: BtV4.icCheck, label: trInline(_f, 'Yadda saxla'), onTap: () => unawaited(_save())),
                  ]),
                  const SizedBox(height: 22),
                  for (var i = 0; i < sections.length; i++) ...[if (i > 0) const SizedBox(height: 18), sections[i]],
                ]),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, (insets > 0 ? insets + 12 : (pad.bottom + 16 > 36 ? pad.bottom + 16 : 36))),
              child: BtPrimaryButton(key: const ValueKey('bt-log-save'), label: trInline(_f, 'Yadda saxla'), busy: _busy, onTap: () => unawaited(_save())),
            ),
          ]),
        ),
      ),
    );
  }
}
