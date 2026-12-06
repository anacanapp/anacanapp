// Ported from: src/components/tools/MentalHealthTracker.tsx
//
// Mental health (`mental-health`, host of the mood diary section): daily mood check-in (mirrored to daily_logs),
// last-7-days chart, breathing exercise, the EPDS questionnaire with the self-harm safety path, help lines.
// v4 layout: design artboard MentalSaglamliq.dc.html.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/date_utils.dart' show formatDatePattern;
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../domain/dates/local_date.dart';
import '../../../domain/health/emergency.dart' show fillEmergencyNumber;
import '../../../native/purchases/purchases_providers.dart' show analyticsSinkProvider;
import '../../legal/medical_disclaimer.dart';
import '../../settings/data/health_service.dart' show healthConnectedProvider, healthDailyQuery;
import '../../settings/ui/settings_ui.dart' show FadeRise, px;
import '../../../shell/nav/shell_controller.dart' show shellProvider;
import '../health_common/health_common.dart';
import '../health_common/health_ui.dart';
import '../v4_common/v4_tool.dart';
import 'epds_scoring.dart';
import 'mental_health_data.dart';

/// `#rrggbb` → colour (null when not a hex colour).
Color? _hex(Object? value, [int alpha = 0xFF]) {
  if (value is! String) return null;
  final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(value.trim());
  if (m == null) return null;
  return Color((alpha << 24) | int.parse(m[1]!, radix: 16));
}

// Line icons of the artboard (`.ic` stroke 1.7).
const _icShield = '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><path d="M12 8v4M12 16h.01"/>';
const _icNote = '<path d="M14 3v4a1 1 0 0 0 1 1h4M17 21H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h7l5 5v11a2 2 0 0 1-2 2zM9 13h6M9 17h4"/>';
const _icActivity = '<path d="M22 12h-4l-3 9L9 3l-3 9H2"/>';
const _icCalendar = '<path d="M5 4h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zM16 2v4M8 2v4M3 10h18"/>';
const _icWind = '<path d="M17.7 7.7A2.5 2.5 0 1 1 19.5 12H2M9.6 4.6A2 2 0 1 1 11 8H2M12.6 19.4A2 2 0 1 0 14 16H2"/>';
const _icCheck = '<path d="M9 11l3 3 8-8M20 12v7a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h9"/>';
const _icHeart =
    '<path d="M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7z"/>';
const _icPhone =
    '<path d="M22 16.9v3a2 2 0 0 1-2.2 2 19.8 19.8 0 0 1-8.6-3.1 19.5 19.5 0 0 1-6-6A19.8 19.8 0 0 1 2.1 4.2 2 2 0 0 1 4.1 2h3a2 2 0 0 1 2 1.7c.1 1 .4 1.9.7 2.8a2 2 0 0 1-.5 2.1L8 9.9a16 16 0 0 0 6 6l1.3-1.3a2 2 0 0 1 2.1-.4c.9.3 1.8.6 2.8.7a2 2 0 0 1 1.7 2z"/>';

/// The artboard's mood tiles by level value (1 Çox pis … 5 Əla): tile tint, face colour and mouth path.
const Map<num, ({Color bg, Color fg, String mouth})> _moodPalette = {
  1: (bg: V4Auto(0xFFFFE4E6), fg: V4Auto(0xFFC4262E), mouth: 'M10.5 22.5q5.5-5 11 0'),
  2: (bg: V4Auto(0xFFFFF1DE), fg: V4Auto(0xFF9A5A00), mouth: 'M11.5 21.5q4.5-3 9 0'),
  3: (bg: V4Auto(0xFFFFF7D6), fg: V4Auto(0xFF8A6A00), mouth: 'M11.5 20.5h9'),
  4: (bg: V4Auto(0xFFE6F5EA), fg: V4Auto(0xFF2F7A45), mouth: 'M11.5 19.5q4.5 3.5 9 0'),
  5: (bg: V4Auto(0xFFE3F2FC), fg: V4Auto(0xFF1F5E8C), mouth: 'M10.5 18.5q5.5 6 11 0'),
};

/// The artboard's note field: `radius 20; border 1px #EFE5E6; #FBF7F6; padding 14 16; 14px`, placeholder #8A7B80.
class _V4TextArea extends StatelessWidget {
  const _V4TextArea({required this.controller, this.placeholder, this.fieldKey});
  final TextEditingController controller;
  final String? placeholder;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final style = V4.t(14, height: 1.4);
    return Material(
      type: MaterialType.transparency,
      child: Container(
        height: 84,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const V4Auto(0xFFFBF7F6),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const V4Auto(0xFFEFE5E6)),
        ),
        child: TextField(
          key: fieldKey,
          controller: controller,
          maxLines: null,
          expands: true,
          textAlignVertical: TextAlignVertical.top,
          keyboardType: TextInputType.multiline,
          style: style,
          cursorColor: V4.primary,
          decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, hintText: placeholder, hintStyle: style.copyWith(color: V4.faint)),
        ),
      ),
    );
  }
}

class _MoodLevel {
  const _MoodLevel(this.value, this.emoji, this.label, this.color, this.soft);
  final num value;
  final String emoji;
  final String label;
  final Color color;
  final Color soft;
}

class _Breathing {
  const _Breathing(this.name, this.inhale, this.hold, this.exhale, this.description, this.emoji);
  final String name;
  final int inhale;
  final int hold;
  final int exhale;
  final String description;
  final String emoji;
}

class MentalHealthTracker extends ConsumerStatefulWidget {
  const MentalHealthTracker({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  ConsumerState<MentalHealthTracker> createState() => _MentalHealthTrackerState();
}

class _MentalHealthTrackerState extends ConsumerState<MentalHealthTracker> {
  final TextEditingController _notes = TextEditingController();
  bool _checkinPending = false;

  /// The mood picked in the check-in card, saved with the card's button (artboard: pick, then Yadda saxla).
  num? _picked;
  Map<String, num> _epdsAnswers = {};
  int _currentQuestion = 0;
  bool _submitting = false;
  String? _selectedExercise;
  bool _infoOpen = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  // Fallback mood colours mapped to the anacan palette (MentalHealthTracker.tsx literals).
  (Color, Color)? _fallbackColors(num value, ATokens a) => switch (value) {
    1 => (const V4Auto(0xFFFF8AA4), a.pink1),
    2 => (a.peach2, a.peach1),
    3 => (const V4Auto(0xFFFFC94D), a.yellow1),
    4 => (const V4Auto(0xFF8FD19E), a.green1),
    5 => (const V4Auto(0xFF63BD8B), a.green1),
    _ => null,
  };

  List<_MoodLevel> _moodLevels(List<Map<String, dynamic>> db, ATokens a) {
    final rows = db.isNotEmpty ? db : fallbackMoodLevels();
    return [
      for (final m in rows)
        () {
          final value = (m['mood_value'] as num?) ?? 0;
          final fb = _fallbackColors(value, a);
          final dbColor = db.isNotEmpty ? _hex(m['color']) : null;
          return _MoodLevel(
            value,
            '${m['emoji'] ?? ''}',
            '${m['label'] ?? ''}',
            dbColor ?? fb?.$1 ?? a.peach2,
            db.isNotEmpty && dbColor != null ? _hex(m['color'], 0x1F)! : (fb?.$2 ?? a.surfaceSoft),
          );
        }(),
    ];
  }

  List<_Breathing> _exercises(List<Map<String, dynamic>> db) {
    final rows = db.isNotEmpty ? db : fallbackBreathingExercises();
    return [
      for (final e in rows)
        _Breathing(
          '${e['name'] ?? ''}',
          (e['inhale_seconds'] as num?)?.toInt() ?? 0,
          (e['hold_seconds'] as num?)?.toInt() ?? 0,
          (e['exhale_seconds'] as num?)?.toInt() ?? 0,
          e['description'] is String ? e['description'] as String : '',
          e['icon'] == 'Wind'
              ? '🌙'
              : e['icon'] == 'Square'
              ? '📦'
              : '💨',
        ),
    ];
  }

  List<EpdsQuestion> _questions(List<Map<String, dynamic>> db) {
    if (db.isEmpty) return fallbackEpdsQuestions();
    return [
      for (final q in db)
        EpdsQuestion((q['question_number'] as num?)?.toInt() ?? 0, '${q['question_text'] ?? ''}', [
          for (final o in (q['options'] is List ? q['options'] as List : const []))
            if (o is Map) (value: (o['value'] as num?) ?? 0, label: '${o['text'] ?? ''}'),
        ]),
    ];
  }

  Future<void> _selectMood(num level) async {
    setState(() => _checkinPending = true);
    try {
      final notes = _notes.text;
      await ref.read(mentalHealthActionsProvider).addMoodCheckin(moodLevel: level.toInt(), notes: notes.isEmpty ? null : notes);
      // Mirrored to daily_logs so the dashboard mood card / weekly summaries stay the same (not awaited: the main
      // record is already saved).
      unawaited(ref.read(dailyLogActionsProvider).updateMood(level.toInt()));
      _notes.clear();
      _picked = null;
      if (mounted) AToastHost.of(context).success(tr('mentalhealthtracker_ehvaliniz_qeyd_edildi_dd9071', 'Əhvalınız qeyd edildi ✨'));
    } catch (_) {
      // mutateAsync rejected: React lets the promise reject unhandled; nothing is shown.
    } finally {
      if (mounted) setState(() => _checkinPending = false);
    }
  }

  String _riskLabel(String level) => switch (level) {
    'high' => tr('mentalhealthtracker_yuksek_risk_29a5a3', 'Yüksək Risk'),
    'moderate' => tr('mentalhealthtracker_risk_orta', 'Orta Risk'),
    _ => tr('mentalhealthtracker_risk_normal', 'Normal'),
  };

  String _assessmentLabel(Map<String, dynamic> a) => isEpdsSelfHarm(a) ? tr('epds_self_harm_label', 'Təcili dəstək') : _riskLabel('${a['risk_level']}');

  (Color, Color) _riskStyle(String level, ATokens a) => switch (level) {
    'high' => (a.pink1, a.pinkInk),
    'moderate' => (a.yellow1, a.warnInk),
    _ => (a.green1, a.greenInk),
  };

  void _call(String number) => ref.read(healthLinkLauncherProvider)(Uri(scheme: 'tel', path: number));

  Widget _emergencyCallButton(BuildContext context, String number, double height) => APillButton(
    buttonKey: const ValueKey('mh-emergency-call'),
    label: formatTr('weaning_call_emergency', 'Təcili yardım: {emergency}', {'emergency': number}),
    icon: const AIcon(AIcons.phone, size: 15, strokeWidth: 2.2),
    height: height,
    expand: true,
    background: context.a.pink2,
    onTap: () => _call(number),
  );

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final moodLevels = _moodLevels(ref.watch(moodLevelsDbQuery).data ?? const [], a);
    final exercises = _exercises(ref.watch(breathingExercisesDbQuery).data ?? const []);
    final questions = _questions(ref.watch(epdsQuestionsDbQuery).data ?? const []);
    final checkins = ref.watch(moodCheckinsQuery(14)).data ?? const <Map<String, dynamic>>[];
    final todayCheckin = ref.watch(todayMoodCheckinQuery).data;
    final assessments = ref.watch(epdsAssessmentsQuery).data ?? const <Map<String, dynamic>>[];
    final resources = ref.watch(mentalHealthResourcesQuery).data ?? const <Map<String, dynamic>>[];
    final dailyLogs = ref.watch(dailyLogsViewProvider).logs;
    final showPrompt = shouldShowEpdsPrompt(checkins, dailyLogs);
    final emergency = ref.watch(emergencyNumberProvider);

    final moodTrend = checkins.length >= 2
        ? checkins.take(7).fold<num>(0, (s, c) => s + ((c['mood_level'] as num?) ?? 0)) / (checkins.length < 7 ? checkins.length : 7)
        : null;
    final now = DateTime.now();
    final last7 = [
      for (var i = 0; i < 7; i++)
        () {
          final d = DateTime(now.year, now.month, now.day - (6 - i));
          final key = localDateKey(d);
          final c = checkins.where((c) => c['checked_at'] == key).firstOrNull;
          return (mood: (c?['mood_level'] as num?) ?? 0, day: formatDatePattern(d, 'EEE'));
        }(),
    ];
    final emergencyResources = resources.where((r) => r['is_emergency'] == true).toList();
    final emergencyPhone = emergencyResources.where((r) => r['phone'] is String && (r['phone'] as String).isNotEmpty).toList();
    final otherResources = resources.where((r) => r['is_emergency'] != true).toList();
    _MoodLevel? levelOf(num v) => moodLevels.where((m) => m.value == v).firstOrNull;

    Widget stat(Color bg, Color ink, Color deep, String svg, String value, String label) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V4Svg(svg, size: 20, color: ink),
          const SizedBox(height: 6),
          Text(value, maxLines: 1, style: V4.t(24, weight: FontWeight.w700, color: deep, height: 1.25)),
          const SizedBox(height: 6),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(12, weight: FontWeight.w600, color: ink, height: 1.3)),
        ],
      ),
    );

    // v4 artboard MentalSaglamliq.dc.html.
    return V4ToolPage(
      children: [
        V4ToolTop(
          onBack: widget.onBack,
          eyebrow: tr('mentalhealthtracker_rahatlama_ve_stress_azaltma_1a97bc', 'Rahatlama və stress azaltma'),
          title: tr('mentalhealthtracker_mental_saglamliq_68e65e', 'Mental Sağlamlıq'),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Compact disclaimer: `margin 12; radius 20; rgba(255,255,255,.75); padding 6 6 6 14`, Ətraflı / Bağla.
              Padding(padding: const EdgeInsets.only(top: 12), child: _disclaimer(emergency)),
              // Stats: 3 tinted tiles (`radius 22; padding 14 12; gap 6`).
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: stat(const V4Auto(0xFFE6F5EA), V4.greenInk, const V4Auto(0xFF1F5C32), _icNote, '${checkins.length}', tr('untranslated_qeyd_z0999u', 'Qeyd')),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: stat(
                          V4.blueTint,
                          V4.blueInk,
                          const V4Auto(0xFF164A70),
                          _icActivity,
                          moodTrend != null ? moodTrend.toStringAsFixed(1) : '—',
                          tr('untranslated_ortalama_qxgps6', 'Ortalama'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: stat(
                          const V4Auto(0xFFEFE9FD),
                          V4.lavInk,
                          V4.lavDeep,
                          _icCalendar,
                          '${assessments.length}',
                          trInline('MentalHealthTracker.dart', 'EPDS testi'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (showPrompt && assessments.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: V4Card(
                    color: V4.amberTint,
                    shadow: const [],
                    radius: 24,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const V4IconTile(
                          svg: '<path d="M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0zM12 9v4M12 17h.01"/>',
                          size: 40,
                          radius: 14,
                          tint: V4.white,
                          ink: V4.amberInk,
                          iconSize: 19,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('mentalhealthtracker_sizinle_danisaq_a4ad3a', 'Sizinlə danışaq?'), style: V4.t(15, weight: FontWeight.w600, color: V4.amberDeep, height: 1.35)),
                              const SizedBox(height: 2),
                              Text(
                                tr('mentalhealthtracker_qisa_sorgu_ile_veziyyeti_qiyme_97ab4c', 'Qısa sorğu ilə vəziyyəti qiymətləndirək?'),
                                style: V4.t(13, color: V4.amberDeep, height: 1.45),
                              ),
                              const SizedBox(height: 12),
                              V4PillButton(
                                expand: false,
                                label: tr('mentalhealthtracker_sorguya_basla_0563f3', 'Sorğuya başla'),
                                height: 44,
                                fontSize: 13,
                                onTap: () => _openEpds(questions, emergency, emergencyPhone),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Padding(padding: const EdgeInsets.only(top: 14), child: _checkinCard(context, todayCheckin, moodLevels, levelOf)),
              if (checkins.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: _weekChart(context, last7, moodTrend, levelOf)),
              // Tools: `h2 18px w600 margin 24 0 0`, 2 white r24 cards.
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Text(trInline('MentalHealthTracker.dart', 'Sənin üçün'), style: V4.t(18, weight: FontWeight.w600, height: 1.3)),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _actionCard(
                          _icWind,
                          V4.blueTint,
                          V4.blueInk,
                          tr('mentalhealthtracker_nefes_mesqi_8d98bb', 'Nəfəs Məşqi'),
                          tr('mentalhealthtracker_rahatlama_ve_stress_azaltma_1a97bc', 'Rahatlama və stress azaltma'),
                          () => _openBreathing(exercises),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _actionCard(
                          _icCheck,
                          const V4Auto(0xFFEFE9FD),
                          V4.lavInk,
                          tr('mentalhealthtracker_epds_testi_3c7a2d', 'EPDS Testi'),
                          tr('mentalhealthtracker_depressiya_riski_qiymetlendirme_2729fe', 'Depressiya riski qiymətləndirmə'),
                          () => _openEpds(questions, emergency, emergencyPhone),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Support row: `margin 14; radius 24; #FFE7E1; padding 14 16`, heart circle, emergency number pill.
              Padding(padding: const EdgeInsets.only(top: 14), child: _supportRow(emergency)),
              if (assessments.isNotEmpty) ...[
                _sectionTitle(tr('mentalhealthtracker_kecmis_neticeler_072044', 'Keçmiş Nəticələr')),
                V4Card(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  radius: 24,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < assessments.length && i < 3; i++)
                        Semantics(
                          button: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _showResult(assessments[i], emergency, emergencyPhone),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(border: i > 0 ? const Border(top: BorderSide(color: V4.line)) : null),
                              child: Row(
                                children: [
                                  const V4IconTile(svg: _icCheck, size: 40, radius: 14, tint: V4Auto(0xFFEFE9FD), ink: V4.lavInk, iconSize: 19),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(_formatCompleted(assessments[i]['completed_at']), style: V4.t(14, weight: FontWeight.w600, height: 1.35)),
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Text(
                                            '${tr('mentalhealthtracker_bal_label', 'Bal:')} ${_score(assessments[i]['total_score'])}/30',
                                            style: V4.t(12, color: V4.soft2, height: 1.4),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  () {
                                    final (bg, ink) = _riskStyle('${assessments[i]['risk_level']}', a);
                                    return V4Tag(_assessmentLabel(assessments[i]), bg: bg, fg: ink, height: 24, fontSize: 11);
                                  }(),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              // Hotlines from the resources table only (the support row above already calls the emergency number).
              if (emergencyResources.isNotEmpty) ...[
                _sectionTitle(tr('mentalhealthtracker_tecili_yardim_283100', 'Təcili Yardım')),
                vgap(10, [for (final r in emergencyResources) _emergencyResource(context, r)]),
              ],
              if (otherResources.isNotEmpty) ...[
                _sectionTitle(tr('mentalhealthtracker_destek_resurslari_345241', 'Dəstək Resursları')),
                vgap(10, [for (final r in otherResources) _otherResource(context, r)]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(String s) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Text(s, style: V4.t(18, weight: FontWeight.w600, height: 1.3)),
  );

  Widget _disclaimer(String emergency) {
    final full = fillEmergencyNumber(
      tr('medical_disclaimer_full', tr('medical_disclaimer_text', 'Bu məlumat yalnız maarifləndirmə məqsədi daşıyır və tibbi məsləhət, diaqnoz və ya müalicə əvəzi DEYİL. Hər hansı tibbi qərar verməzdən əvvəl mütləq həkiminizə və ya ixtisaslı tibb işçisinə müraciət edin. Təcili hallarda {emergency} nömrəsinə zəng edin.')),
      emergency,
    );
    return Container(
      key: const ValueKey('mh-disclaimer'),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(color: const V4Auto(0xBFFFFFFF), borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const V4Svg(_icShield, size: 17, color: V4.soft2),
              const SizedBox(width: 10),
              Expanded(child: Text(trInline('MentalHealthTracker.dart', 'Tibbi məsləhət əvəzi deyil.'), style: V4.t(12, color: V4.soft2, height: 1.4))),
              Semantics(
                button: true,
                expanded: _infoOpen,
                child: GestureDetector(
                  key: const ValueKey('mh-disclaimer-toggle'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _infoOpen = !_infoOpen),
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    child: Text(
                      _infoOpen ? trInline('MentalHealthTracker.dart', 'Bağla') : trInline('MentalHealthTracker.dart', 'Ətraflı'),
                      style: V4.t(12, weight: FontWeight.w600, color: V4.primaryText, height: 1.2),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_infoOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(27, 0, 10, 10),
              child: Text(full, style: V4.t(12, color: V4.soft2, height: 1.5)),
            ),
        ],
      ),
    );
  }

  Widget _supportRow(String emergency) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(color: V4.coralTint, borderRadius: BorderRadius.circular(24)),
    child: Row(
      children: [
        const V4IconTile(svg: _icHeart, size: 40, radius: 20, tint: V4.white, ink: V4.primaryText, iconSize: 19),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: trInline('MentalHealthTracker.dart', 'Kömək lazımdır?'), style: const TextStyle(fontWeight: FontWeight.w600)),
                TextSpan(text: ' ${trInline('MentalHealthTracker.dart', 'Tək deyilsən.')}'),
              ],
            ),
            style: V4.t(13, color: const V4Auto(0xFF5E2328), height: 1.4),
          ),
        ),
        const SizedBox(width: 12),
        Semantics(
          button: true,
          label: formatTr('weaning_call_emergency', 'Təcili yardım: {emergency}', {'emergency': emergency}),
          excludeSemantics: true,
          child: GestureDetector(
            key: const ValueKey('mh-support-call'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _call(emergency),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(22)),
              child: Text(emergency, style: V4.t(13, weight: FontWeight.w700, color: V4.primaryText, height: 1.2)),
            ),
          ),
        ),
        const SizedBox(width: 12),
        // `Psixoloq`: the doctors & hospitals tool (providers of the user's country).
        V4PillButton(
          key: const ValueKey('mh-support-psychologist'),
          expand: false,
          label: trInline('MentalHealthTracker.dart', 'Psixoloq'),
          height: 44,
          fontSize: 13,
          onTap: () => ref.read(shellProvider.notifier).openToolId('doctors'),
        ),
      ],
    ),
  );

  String _score(Object? v) => v is num ? (v == v.roundToDouble() ? '${v.toInt()}' : '$v') : '${v ?? ''}';

  String _formatCompleted(Object? iso) {
    final d = iso is String ? DateTime.tryParse(iso)?.toLocal() : null;
    return d == null ? '' : formatDatePattern(d, 'd MMMM yyyy');
  }

  /// The design's mood face (white disc, `currentColor` ring/eyes, a mouth per level), the level's emoji when the
  /// value is outside 1–5.
  Widget _face(_MoodLevel m, double size) {
    final p = _moodPalette[m.value];
    if (p == null) return Text(m.emoji, style: TextStyle(fontSize: size * 0.85, height: 1));
    final fg = '#${(p.fg.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    return SvgPicture.string(
      '<svg width="32" height="32" viewBox="0 0 32 32" xmlns="http://www.w3.org/2000/svg">'
      '<circle cx="16" cy="16" r="13" fill="#FFFFFF" stroke="$fg" stroke-width="1.8"/>'
      '<circle cx="11.5" cy="13.5" r="1.6" fill="$fg"/><circle cx="20.5" cy="13.5" r="1.6" fill="$fg"/>'
      '<path d="${p.mouth}" fill="none" stroke="$fg" stroke-width="1.8" stroke-linecap="round"/></svg>',
      width: size,
      height: size,
    );
  }

  Widget _checkinCard(BuildContext context, Map<String, dynamic>? todayCheckin, List<_MoodLevel> moodLevels, _MoodLevel? Function(num) levelOf) {
    final level = todayCheckin == null ? null : levelOf((todayCheckin['mood_level'] as num?) ?? 0);
    // `radius 28; padding 18; gap 14`, h2 18px w600 + 12px sub.
    return V4Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('mentalhealthtracker_bu_gun_necesen_26ad26', 'Bu gün necəsən?'), style: V4.t(18, weight: FontWeight.w600, height: 1.3)),
          if (todayCheckin == null) ...[
            const SizedBox(height: 2),
            Text(trInline('MentalHealthTracker.dart', 'Əhvalını seç, istəsən qısa qeyd yaz.'), style: V4.t(12, color: V4.soft2, height: 1.4)),
          ],
          const SizedBox(height: 14),
          if (todayCheckin != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              decoration: BoxDecoration(color: (level == null ? null : _moodPalette[level.value]?.bg) ?? const V4Auto(0xFFE6F5EA), borderRadius: BorderRadius.circular(20)),
              child: Column(
                children: [
                  if (level != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: _face(level, 56)),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${tr('mentalhealthtracker_bu_gun_ozunuzu_24fed0', 'Bu gün özünüzü')} '),
                        TextSpan(
                          text: (level?.label ?? '').toLowerCase(),
                          style: TextStyle(fontWeight: FontWeight.w700, color: (level == null ? null : _moodPalette[level.value]?.fg) ?? V4.primaryText),
                        ),
                        TextSpan(text: ' ${trInline('MentalHealthTracker.tsx', 'hiss edirsiniz')}'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: V4.t(17, weight: FontWeight.w500, height: 1.45),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      tr('mentalhealthtracker_qeyd_etdiyiniz_ucun_tesekkurle_52b458', '✨ Qeyd etdiyiniz üçün təşəkkürlər!'),
                      textAlign: TextAlign.center,
                      style: V4.t(12, color: V4.soft2, height: 1.4),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            // Radiogroup: 5 equal columns, gap 6, `min-height 84; radius 20; border 2px`, 32px face, 11px w600 label.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < moodLevels.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: moodLevels[i].label,
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _checkinPending ? null : () => setState(() => _picked = moodLevels[i].value),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 84),
                          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
                          decoration: BoxDecoration(
                            color: _moodPalette[moodLevels[i].value]?.bg ?? moodLevels[i].soft,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _picked == moodLevels[i].value ? (_moodPalette[moodLevels[i].value]?.fg ?? V4.primary) : const Color(0x00FFFFFF),
                              width: 2,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _face(moodLevels[i], 32),
                              const SizedBox(height: 6),
                              Text(
                                moodLevels[i].label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: V4.t(11, weight: FontWeight.w600, height: 1.3),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            _V4TextArea(
              fieldKey: const ValueKey('mh-notes'),
              controller: _notes,
              placeholder: tr('mentalhealthtracker_i_steyirsinizse_qisa_qeyd_elave_edin_9043bb', 'İstəyirsinizsə, qısa qeyd əlavə edin...'),
            ),
            const SizedBox(height: 14),
            // `height 52; radius 26`, #E9A2A8 until a mood is picked.
            V4PillButton(
              key: const ValueKey('mh-save'),
              label: tr('untranslated_yadda_saxla_bpdu9v', 'Yadda saxla'),
              bg: _picked == null ? const V4Auto(0xFFE9A2A8) : V4.primary,
              onTap: _picked == null || _checkinPending ? null : () => _selectMood(_picked!),
            ),
          ],
        ],
      ),
    );
  }

  Widget _weekChart(BuildContext context, List<({num mood, String day})> last7, num? moodTrend, _MoodLevel? Function(num) levelOf) {
    return V4Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              children: [
                const V4Svg(_icActivity, size: 20, color: V4.blueInk),
                const SizedBox(width: 8),
                Text(tr('mentalhealthtracker_son_7_gun_1d4103', 'Son 7 Gün'), style: V4.t(18, weight: FontWeight.w600, height: 1.3)),
              ],
            ),
          ),
          SizedBox(
            height: 112,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < last7.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, c) {
                        final barMax = c.maxHeight - 15 - 4;
                        final mood = last7[i].mood;
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              height: barMax * (mood > 0 ? mood / 5 : 0.15),
                              decoration: BoxDecoration(
                                color: mood > 0 ? (_moodPalette[mood]?.fg ?? levelOf(mood)?.color ?? V4.primary) : V4.track,
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            const SizedBox(height: 4),
                            SizedBox(
                              height: 15,
                              child: Text(last7[i].day, maxLines: 1, style: V4.t(10, weight: FontWeight.w600, color: V4.soft2)),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (moodTrend != null)
            Container(
              margin: const EdgeInsets.only(top: 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: const V4Auto(0xFFE6F5EA), borderRadius: BorderRadius.circular(20)),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (levelOf(moodTrend.round()) != null) ...[_face(levelOf(moodTrend.round())!, 30), const SizedBox(width: 12)],
                        Text('Ortalama: ${moodTrend.toStringAsFixed(1)}/5', style: V4.t(17, weight: FontWeight.w700, color: V4.greenInk, height: 1.4)),
                      ],
                    ),
                  ),
                  Text(
                    moodTrend >= 4
                        ? tr('mentalhealthtracker_ela_gedir_ozunuze_qaygi_goster_f76926', '🌟 Əla gedir! Özünüzə qayğı göstərməyə davam edin.')
                        : moodTrend >= 3
                        ? tr('mentalhealthtracker_yaxsi_gedir_ozunuze_vaxt_ayiri_a89726', '💪 Yaxşı gedir. Özünüzə vaxt ayırın.')
                        : tr(
                            'mentalhealthtracker_biraz_cetin_dovr_kecirirsiniz__85fe81',
                            '💝 Biraz çətin dövr keçirirsiniz. Yardım istəməkdən çəkinməyin.',
                          ),
                    textAlign: TextAlign.center,
                    style: V4.t(12, color: V4.greenInk, height: 1.4),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// `radius 24; padding 16; gap 10`, 44px r15 tinted icon, 15px w600 title, 12px sub.
  Widget _actionCard(String svg, Color tint, Color ink, String title, String sub, VoidCallback onTap) => Semantics(
    button: true,
    label: title,
    excludeSemantics: true,
    child: V4Card(
      onTap: onTap,
      radius: 24,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V4IconTile(svg: svg, size: 44, radius: 15, tint: tint, ink: ink, iconSize: 22),
          const SizedBox(height: 10),
          Text(title, style: V4.t(15, weight: FontWeight.w600, height: 1.3)),
          const SizedBox(height: 10),
          Text(sub, style: V4.t(12, color: V4.soft2, height: 1.4)),
        ],
      ),
    ),
  );

  Widget _emergencyResource(BuildContext context, Map<String, dynamic> r) {
    final phone = r['phone'];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: V4.pinkTint, borderRadius: BorderRadius.circular(24)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${r['name'] ?? ''}', style: V4.t(15, weight: FontWeight.w600, color: const V4Auto(0xFF5E2328), height: 1.4)),
                if (r['description'] is String) Text(r['description'] as String, style: V4.t(12, color: const V4Auto(0xFF7A3A40), height: 1.4)),
              ],
            ),
          ),
          if (phone is String && phone.isNotEmpty) ...[
            const SizedBox(width: 12),
            V4PillButton(
              expand: false,
              label: phone,
              leading: const V4Svg(_icPhone, size: 14, color: V4.onPrimary),
              height: 44,
              fontSize: 13,
              onTap: () => _call(phone),
            ),
          ],
        ],
      ),
    );
  }

  Widget _otherResource(BuildContext context, Map<String, dynamic> r) {
    final phone = r['phone'];
    final website = r['website'];
    return V4Card(
      radius: 24,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${r['name'] ?? ''}', style: V4.t(15, weight: FontWeight.w600, height: 1.35)),
          if (r['description'] is String)
            Padding(padding: const EdgeInsets.only(top: 2), child: Text(r['description'] as String, style: V4.t(12, color: V4.soft2, height: 1.4))),
          const SizedBox(height: 12),
          Row(
            children: hgap(8, [
              if (phone is String && phone.isNotEmpty)
                V4PillButton(
                  expand: false,
                  label: tr('mentalhealthtracker_zeng_et_15094d', 'Zəng et'),
                  leading: const V4Svg(_icPhone, size: 14, color: V4.primaryText),
                  height: 40,
                  fontSize: 13,
                  bg: V4.coralTint,
                  fg: V4.primaryText,
                  shadow: const [],
                  onTap: () => _call(phone),
                ),
              if (website is String && website.isNotEmpty)
                V4PillButton(
                  expand: false,
                  label: tr('mentalhealthtracker_sayt_3c7a2d', 'Sayt'),
                  leading: const V4Svg('<path d="M15 3h6v6M10 14 21 3M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/>', size: 14, color: V4.primaryText),
                  height: 40,
                  fontSize: 13,
                  bg: V4.coralTint,
                  fg: V4.primaryText,
                  shadow: const [],
                  onTap: () {
                    final uri = Uri.tryParse(website);
                    if (uri != null) ref.read(healthLinkLauncherProvider)(uri);
                  },
                ),
            ]),
          ),
        ],
      ),
    );
  }

  // ── breathing ──

  void _openBreathing(List<_Breathing> exercises) {
    _selectedExercise ??= exercises.firstOrNull?.name;
    showToolDialog<void>(
      context,
      builder: (ctx) => _BreathingDialog(exercises: exercises, initial: _selectedExercise, onSelect: (name) => _selectedExercise = name),
    );
  }

  // ── EPDS ──

  void _openEpds(List<EpdsQuestion> questions, String emergency, List<Map<String, dynamic>> emergencyPhone) {
    showToolDialog<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          void update(VoidCallback f) {
            setState(f);
            setLocal(() {});
          }

          return _epdsQuiz(ctx, questions, emergency, emergencyPhone, update);
        },
      ),
    );
  }

  Widget _epdsQuiz(
    BuildContext context,
    List<EpdsQuestion> questions,
    String emergency,
    List<Map<String, dynamic>> emergencyPhone,
    void Function(VoidCallback) update,
  ) {
    final a = context.a;
    final q = _currentQuestion < questions.length ? questions[_currentQuestion] : null;
    final selfHarmNow = q?.id == epdsSelfHarmQuestion && (_epdsAnswers['$epdsSelfHarmQuestion'] ?? 0) > 0;
    final answered = q != null && _epdsAnswers.containsKey('${q.id}');
    final complete = _epdsAnswers.length >= questions.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ToolDialogTitle(tr('mentalhealthtracker_epds_sorgusu_564f52', 'EPDS Sorğusu'), icon: AIcon(AIcons.brain, size: 20, color: a.green2)),
        vgap(16, [
          Row(
            children: hgap(8, [
              for (var i = 0; i < questions.length; i++)
                Expanded(
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(color: i <= _currentQuestion ? a.green2 : a.lineStrong, borderRadius: BorderRadius.circular(999)),
                  ),
                ),
            ]),
          ),
          Text(
            formatTr('mental_question_progress', 'Sual {n} / {total}', {'n': _currentQuestion + 1, 'total': questions.length}),
            textAlign: TextAlign.center,
            style: AStyles.listSub(context),
          ),
          if (q != null)
            KeyedSubtree(
              key: ValueKey('epds-q-$_currentQuestion'),
              child: FadeRise(
                dx: 20,
                dy: 0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(q.question, style: AStyles.heading(context, 18)),
                    ),
                    vgap(8, [
                      for (final o in q.options)
                        () {
                          final on = _epdsAnswers['${q.id}'] == o.value;
                          return ATap(
                            semanticLabel: o.label,
                            selected: on,
                            onTap: () => update(() => _epdsAnswers = {..._epdsAnswers, '${q.id}': o.value}),
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: on ? a.green1 : a.surfaceSoft,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: on ? a.green2 : const Color(0x00000000), width: 2),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 20,
                                    height: 20,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: on ? a.green2 : null,
                                      border: Border.all(color: on ? a.green2 : a.lineStrong, width: 2),
                                    ),
                                    child: on
                                        ? Container(
                                            width: 8,
                                            height: 8,
                                            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFFFFFFF)),
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      o.label,
                                      style: px(14, weight: FontWeight.w500, color: a.ink, height: 20 / 14),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }(),
                    ]),
                  ],
                ),
              ),
            ),
          if (selfHarmNow)
            Semantics(
              liveRegion: true,
              child: Container(
                key: const ValueKey('epds-self-harm-inline'),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(gradient: a.alertBg, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        tr(
                          'epds_self_harm_inline',
                          'Bu fikirlər çətin ola bilər və siz tək deyilsiniz. İndi kiminləsə danışın. Təhlükədəsinizsə, təcili yardıma zəng edin.',
                        ),
                        style: px(14, weight: FontWeight.w700, color: a.alertInk, height: 20 / 14),
                      ),
                    ),
                    _emergencyCallButton(context, emergency, 42),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Row(
              children: [
                APillButton(
                  kind: APillKind.soft,
                  label: tr('common_back', 'Geri'),
                  icon: const AIcon(AIcons.chevronLeft, size: 14, strokeWidth: 2.2, mirrorInRtl: true),
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  disabledOpacity: 0.45,
                  onTap: _currentQuestion == 0 ? null : () => update(() => _currentQuestion--),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _currentQuestion < questions.length - 1
                      ? APillButton(
                          label: tr('mentalhealthtracker_novbeti_6e8661', 'Növbəti'),
                          trailingIcon: const AIcon(AIcons.chevronRight, size: 14, strokeWidth: 2.2, mirrorInRtl: true),
                          height: 44,
                          expand: true,
                          background: a.green2,
                          onTap: answered ? () => update(() => _currentQuestion++) : null,
                        )
                      : APillButton(
                          label: tr('mentalhealthtracker_neticeni_gor_d2fef0', 'Nəticəni Gör'),
                          height: 44,
                          expand: true,
                          background: a.green2,
                          onTap: _submitting || !complete ? null : () => _submitEpds(context, questions, emergency, emergencyPhone, update),
                        ),
                ),
              ],
            ),
          ),
        ]),
      ],
    );
  }

  Future<void> _submitEpds(
    BuildContext dialogContext,
    List<EpdsQuestion> questions,
    String emergency,
    List<Map<String, dynamic>> emergencyPhone,
    void Function(VoidCallback) update,
  ) async {
    if (_epdsAnswers.length < questions.length) {
      AToastHost.of(context).error(tr('mentalhealthtracker_butun_suallara_cavab_verin_3e999d', 'Bütün suallara cavab verin'));
      return;
    }
    update(() => _submitting = true);
    final answers = Map<String, num>.of(_epdsAnswers);
    Map<String, dynamic> result;
    try {
      result = await ref.read(mentalHealthActionsProvider).submitEpds(answers);
    } catch (_) {
      // Saving failed (offline / server): still show the result on this device. A self-harm answer must never end
      // without the urgent help screen.
      final local = buildEpdsResult(answers);
      result = {
        'id': 'local-${DateTime.now().millisecondsSinceEpoch}',
        'user_id': '',
        'total_score': local.totalScore,
        'answers': answers,
        'risk_level': local.riskLevel,
        'recommendation': local.recommendation,
        'completed_at': DateTime.now().toUtc().toIso8601String(),
        'self_harm': local.selfHarm,
      };
    }
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _epdsAnswers = {};
      _currentQuestion = 0;
    });
    if (dialogContext.mounted) Navigator.of(dialogContext).pop();
    _showResult(result, emergency, emergencyPhone);
  }

  void _showResult(Map<String, dynamic> result, String emergency, List<Map<String, dynamic>> emergencyPhone) {
    showToolDialog<void>(context, builder: (ctx) => _resultContent(ctx, result, emergency, emergencyPhone));
  }

  Widget _resultContent(BuildContext context, Map<String, dynamic> result, String emergency, List<Map<String, dynamic>> emergencyPhone) {
    final a = context.a;
    final selfHarm = isEpdsSelfHarm(result);
    final risk = '${result['risk_level']}';
    final (bg, ink) = _riskStyle(selfHarm ? 'high' : risk, a);
    final urgent = risk == 'high' || selfHarm
        ? Semantics(
            liveRegion: true,
            child: Container(
              key: const ValueKey('epds-urgent-help'),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(gradient: a.alertBg, borderRadius: BorderRadius.circular(16)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      selfHarm
                          ? tr('epds_self_harm_result_title', 'Özünüzə zərər vermək fikirləri ciddidir. İndi kiminləsə danışın:')
                          : tr('mentalhealthtracker_zehmet_olmasa_mutexessisle_ela_07b456', '🆘 Zəhmət olmasa mütəxəssislə əlaqə saxlayın:'),
                      style: px(14, weight: FontWeight.w700, color: a.alertInk, height: 20 / 14),
                    ),
                  ),
                  vgap(8, [
                    _emergencyCallButton(context, emergency, 44),
                    for (final r in emergencyPhone)
                      APillButton(
                        label: '${r['name'] ?? ''}: ${r['phone']}',
                        icon: const AIcon(AIcons.phone, size: 15, strokeWidth: 2.2),
                        height: 44,
                        expand: true,
                        background: a.pink2,
                        onTap: () => _call('${r['phone']}'),
                      ),
                  ]),
                ],
              ),
            ),
          )
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ToolDialogTitle(tr('mentalhealthtracker_neticeniz_d14591', 'Nəticəniz'), center: true),
        vgap(24, [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AIcon(risk == 'low' && !selfHarm ? AIcons.circleCheck : AIcons.triangleAlert, size: 24, color: ink),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _assessmentLabel(result),
                      style: px(18, weight: FontWeight.w700, color: ink, height: 28 / 18),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (selfHarm) urgent!,
          Column(
            children: [
              Text(_score(result['total_score']), style: AStyles.heading(context, 52)),
              Text(tr('mentalhealthtracker_30_bal_suffix', '/ 30 bal'), style: px(16, color: a.inkSoft)),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: a.surfaceSoft, borderRadius: BorderRadius.circular(16)),
            child: Text(
              '${result['recommendation'] ?? ''}',
              textAlign: TextAlign.center,
              style: px(14, color: a.bodyText, height: 20 / 14),
            ),
          ),
          if (!selfHarm && urgent != null) urgent,
        ]),
      ],
    );
  }
}

/// The breathing exercise dialog: exercise list, then the timed inhale / hold / exhale circle (4 rounds).
class _BreathingDialog extends ConsumerStatefulWidget {
  const _BreathingDialog({required this.exercises, required this.initial, required this.onSelect});
  final List<_Breathing> exercises;
  final String? initial;
  final ValueChanged<String> onSelect;

  @override
  ConsumerState<_BreathingDialog> createState() => _BreathingDialogState();
}

class _BreathingDialogState extends ConsumerState<_BreathingDialog> {
  String _phase = 'idle';
  int _count = 0;
  late String? _selected = widget.initial;
  final OneShot _timer = OneShot();

  _Breathing? get _exercise => widget.exercises.where((e) => e.name == _selected).firstOrNull ?? widget.exercises.firstOrNull;

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  void _schedule() {
    final ex = _exercise;
    if (_phase == 'idle' || ex == null) return;
    final seconds = switch (_phase) {
      'inhale' => ex.inhale,
      'hold' => ex.hold,
      _ => ex.exhale,
    };
    _timer.run(Duration(seconds: seconds), () {
      if (!mounted) return;
      if (_phase == 'inhale') {
        setState(() => _phase = 'hold');
      } else if (_phase == 'hold') {
        setState(() => _phase = 'exhale');
      } else if (_phase == 'exhale') {
        if (_count < 3) {
          setState(() {
            _count++;
            _phase = 'inhale';
          });
        } else {
          setState(() {
            _phase = 'idle';
            _count = 0;
          });
          AToastHost.of(context).success(tr('mentalhealthtracker_tamamlandi_ozunuzu_nece_hiss_e_9a2212', 'Tamamlandı! Özünüzü necə hiss edirsiniz?'));
          ref.read(analyticsSinkProvider).logEvent('breathing_exercise_done', {'exercise_id': ex.name});
          return;
        }
      }
      _schedule();
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final connected = ref.watch(healthConnectedProvider);
    final mindfulness = connected ? (ref.watch(healthDailyQuery(7)).data?.mindfulness ?? const []) : const [];
    final weekMin = mindfulness.fold<num>(0, (s, x) => s + x.value);
    final ex = _exercise;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ToolDialogTitle(tr('mentalhealthtracker_nefes_mesqi_8d98bb', 'Nəfəs Məşqi'), icon: AIcon(AIcons.wind, size: 20, color: a.blue2)),
        if (_phase == 'idle')
          vgap(24, [
            if (connected && weekMin > 0)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: a.lav1, borderRadius: BorderRadius.circular(16)),
                child: Row(
                  children: [
                    AIcon(AIcons.wind, size: 15, color: a.lavInk),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tr(
                          'mh_health_mindfulness_bridge',
                          'Bu həftə Apple Health / Health Connect-də {min} dəqiqə rahatlama qeydə alınıb',
                        ).replaceAll('{min}', weekMin == weekMin.roundToDouble() ? '${weekMin.toInt()}' : '$weekMin'),
                        style: px(11.5, weight: FontWeight.w600, color: a.lavInk),
                      ),
                    ),
                  ],
                ),
              ),
            vgap(12, [
              for (final e in widget.exercises)
                ATap(
                  semanticLabel: e.name,
                  selected: ex?.name == e.name,
                  onTap: () {
                    setState(() => _selected = e.name);
                    widget.onSelect(e.name);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: ex?.name == e.name ? a.green1 : a.surfaceSoft,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: ex?.name == e.name ? a.green2 : const Color(0x00000000), width: 2),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(gradient: a.gradBlue, borderRadius: BorderRadius.circular(12)),
                          child: Text(e.emoji, style: const TextStyle(fontSize: 24, height: 1.2)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(e.name, style: AStyles.listTitle(context)),
                              Text(e.description, style: AStyles.listSub(context)),
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${tr('mentalhealthtracker_nefes_al_56f3c5', 'Nəfəs al:')} ${e.inhale}s • ${tr('mentalhealthtracker_saxla_colon', 'Saxla:')} ${e.hold}s • ${tr('mentalhealthtracker_burax_colon', 'Burax:')} ${e.exhale}s',
                                  style: px(12, weight: FontWeight.w600, color: a.greenInk, height: 16 / 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ]),
            APillButton(
              label: tr('mentalhealthtracker_basla_4820bc', 'Başla'),
              icon: const AIcon(AIcons.wind, size: 16, strokeWidth: 2.2),
              height: 48,
              expand: true,
              background: a.green2,
              onTap: () {
                setState(() {
                  _phase = 'inhale';
                  _count = 0;
                });
                _schedule();
              },
            ),
          ])
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Column(
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: _phase == 'exhale' ? 1 : 1.4),
                  duration: Duration(
                    seconds: ex == null
                        ? 0
                        : (_phase == 'inhale'
                              ? ex.inhale
                              : _phase == 'hold'
                              ? ex.hold
                              : ex.exhale),
                  ),
                  builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
                  child: AnimatedContainer(
                    duration: Duration(
                      seconds: ex == null
                          ? 0
                          : (_phase == 'inhale'
                                ? ex.inhale
                                : _phase == 'hold'
                                ? ex.hold
                                : ex.exhale),
                    ),
                    width: 176,
                    height: 176,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      // MentalHealthTracker.tsx literals: inhale #63bd8b, hold #63acdf, exhale var(--a-peach-2)
                      color: _phase == 'inhale'
                          ? const V4Auto(0xFF63BD8B)
                          : _phase == 'hold'
                          ? const V4Auto(0xFF63ACDF)
                          : a.peach2,
                      boxShadow: const [
                        BoxShadow(color: Color(0x1A000000), offset: Offset(0, 20), blurRadius: 25, spreadRadius: -5),
                        BoxShadow(color: Color(0x1A000000), offset: Offset(0, 8), blurRadius: 10, spreadRadius: -6),
                      ],
                    ),
                    child: Text(
                      _phase == 'inhale'
                          ? tr('mentalhealthtracker_nefes_al_50ff18', 'Nəfəs al')
                          : _phase == 'hold'
                          ? tr('mentalhealthtracker_saxla_3c7a2d', 'Saxla')
                          : tr('mentalhealthtracker_burax_3c7a2d', 'Burax'),
                      style: px(24, weight: FontWeight.w700, color: const Color(0xFFFFFFFF), height: 32 / 24),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                Text(
                  '${tr('mentalhealthtracker_dovre_a52cde', 'Dövrə:')} ${_count + 1} / 4',
                  style: px(20, weight: FontWeight.w700, color: a.ink, height: 28 / 20),
                ),
                const SizedBox(height: 16),
                APillButton(
                  kind: APillKind.soft,
                  label: tr('mentalhealthtracker_dayandir_b2ea06', 'Dayandır'),
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  onTap: () {
                    _timer.cancel();
                    setState(() => _phase = 'idle');
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }
}
