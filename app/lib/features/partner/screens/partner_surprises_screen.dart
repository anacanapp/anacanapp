// Ported from: src/components/partner/v2/PartnerSurprisesScreen.tsx, src/components/partner/SurpriseTab.tsx
//
// The surprise planner: the admin-configured ideas (surprise_ideas) by category, planning one for a date (she gets
// a message), completing it (points, a message and a notification for her), the history of completed ones.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth.dart';
import '../../../core/i18n/date_utils.dart' show formatDatePattern;
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../../domain/dates/local_date.dart';
import '../../../domain/js_compat.dart' show DomainClock;
import '../../settings/ui/settings_ui.dart' show FadeRise, toasts;
import '../../tools/data/data.dart' show surpriseIdeasQuery;
import '../data/partner_backend.dart';
import '../data/partner_data.dart';
import '../data/partner_progress.dart';
import '../partner_ports.dart';
import '../ui/partner_ui.dart';
import 'screens_ui.dart';

/// A `surprise_ideas` row mapped for the UI (`title_az || title`, defaults for emoji / difficulty / points).
typedef SurpriseIdea = ({String id, String title, String? description, String emoji, String category, String difficulty, int points});

SurpriseIdea surpriseIdeaFromRow(Map<String, dynamic> r) {
  String? s(String k) => r[k] is String && (r[k] as String).isNotEmpty ? r[k] as String : null;
  final points = r['points'];
  return (
    id: '${r['id'] ?? ''}',
    title: s('title_az') ?? '${r['title'] ?? ''}',
    description: s('description_az') ?? s('description'),
    emoji: s('emoji') ?? '🎁',
    category: '${r['category'] ?? ''}',
    difficulty: s('difficulty') ?? 'easy',
    points: points is num && points != 0 ? points.toInt() : 10,
  );
}

/// The category chips: "all" plus every known category the ideas use (in order of first appearance).
List<({String id, String label, String emoji})> surpriseCategories(List<SurpriseIdea> ideas) {
  final labels = <String, (String, String)>{
    'romantic': (tr('surprisetab_romantic', 'Romantik'), '❤️'),
    'care': (tr('surprisetab_qaygi_868e7d', 'Qayğı'), '🤗'),
    'adventure': (tr('surprisetab_macera_bc3bdc', 'Macəra'), '🌟'),
    'gift': (tr('surprisetab_hediyye_8578f3', 'Hədiyyə'), '🎁'),
    'creative': (tr('surprisetab_yaradici_28b2b1', 'Yaradıcı'), '🎨'),
    'fun': (tr('surprisetab_eylence_43d0e0', 'Əyləncə'), '🎉'),
  };
  final out = [(id: 'all', label: tr('surprisetab_hamisi_c73c4d', 'Hamısı'), emoji: '✨')];
  final seen = <String>{};
  for (final idea in ideas) {
    if (!seen.add(idea.category)) continue;
    final l = labels[idea.category];
    if (l != null) out.add((id: idea.category, label: l.$1, emoji: l.$2));
  }
  return out;
}

String _dateLong(Object? value, String pattern) {
  final d = storedCalendarDate(value) ?? DateTime.tryParse('${value ?? ''}')?.toLocal();
  return d == null ? '' : formatDatePattern(d, pattern);
}

class PartnerSurprisesScreen extends StatelessWidget {
  const PartnerSurprisesScreen({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => PartnerSubScreen(
        onBack: onBack,
        eyebrow: tr('partnerv2_onu_sevindir', 'Onu sevindir'),
        title: tr('syncedfeaturesgrid_surpriz_planla_d495ce', 'Sürpriz Planla'),
        children: const [SurpriseTab()],
      );
}

/// `SurpriseTab`.
class SurpriseTab extends ConsumerStatefulWidget {
  const SurpriseTab({super.key});

  @override
  ConsumerState<SurpriseTab> createState() => _SurpriseTabState();
}

class _SurpriseTabState extends ConsumerState<SurpriseTab> {
  String _category = 'all';
  bool _showHistory = false;

  Future<void> _notifyHer(Map<String, dynamic> row) async {
    final profile = ref.read(authProfileProvider);
    final her = ref.read(partnerDataProvider).partnerProfile;
    if (profile == null || her == null) return;
    await ref.read(partnerBackendProvider).insert('partner_messages', {'sender_id': profile.userId, 'receiver_id': her.userId, ...row});
  }

  Future<void> _plan(SurpriseIdea idea, String date, String notes) async {
    final toast = toasts(context);
    await ref.read(partnerHapticsProvider).medium();
    final result = await ref.read(surprisesProvider.notifier).addSurprise({
      'surprise_id': idea.id,
      'surprise_title': idea.title,
      'surprise_emoji': idea.emoji,
      'surprise_category': idea.category,
      'surprise_points': idea.points,
      'planned_date': date,
      if (notes.isNotEmpty) 'notes': notes,
    });
    if (result == null) return;
    try {
      await _notifyHer({
        'message_type': 'surprise_planned',
        'content': tr('partner_surprise_planned', '🎁 Həyat yoldaşın sənin üçün xüsusi bir sürpriz planladı!'),
      });
    } catch (err) {
      debugPrint('Error sending surprise notification: $err');
    }
    toast.show(title: tr('surprisetab_surpriz_planlandi_0e685c', 'Sürpriz planlandı! 🎉'), description: '${idea.title} - ${_dateLong(date, 'd MMMM yyyy')}');
  }

  Future<void> _complete(Map<String, dynamic> s) async {
    final toast = toasts(context);
    final id = '${s['id']}';
    final title = '${s['surprise_title'] ?? ''}';
    final emoji = '${s['surprise_emoji'] ?? ''}';
    final points = s['surprise_points'] ?? 0;
    await ref.read(partnerHapticsProvider).heavy();
    final ok = await ref.read(surprisesProvider.notifier).completeSurprise(id);
    if (!ok) return;
    final profile = ref.read(authProfileProvider);
    final her = ref.read(partnerDataProvider).partnerProfile;
    if (profile != null && her != null) {
      try {
        await _notifyHer({
          'message_type': 'surprise_completed',
          'content': '$emoji ${tr('partner_surprise_completed_1', 'Həyat yoldaşın')} "$title" ${tr('partner_surprise_completed_2', 'sürprizini sənin üçün tamamladı! 🎉')}',
        });
        final name = profile.name.isNotEmpty ? profile.name : tr('surprisetab_heyat_yoldasin_fc543b', 'Həyat yoldaşın');
        await ref.read(partnerBackendProvider).insert('notifications', {
          'user_id': her.userId,
          'notification_type': 'surprise',
          'title': tr('surprisetab_surpriz_tamamlandi_ff52dd', 'Sürpriz Tamamlandı! 🎁'),
          'message': tr('surprisetab_partner_completed_msg_f123bc', '{partnerName} sənin üçün "{title}" sürprizini tamamladı! {emoji}')
              .replaceFirst('{partnerName}', name)
              .replaceFirst('{title}', title)
              .replaceFirst('{emoji}', emoji),
        });
      } catch (err) {
        debugPrint('Error sending surprise completion notification: $err');
      }
    }
    toast.show(title: '+$points ${tr('partner_points_earned_2', 'xal qazandın! 🏆')}', description: '$title ${tr('partner_surprise_done', 'tamamlandı!')}');
  }

  Future<void> _delete(String id) async {
    final toast = toasts(context);
    await ref.read(partnerHapticsProvider).light();
    await ref.read(surprisesProvider.notifier).deleteSurprise(id);
    toast.show(title: tr('surprisetab_surpriz_silindi_095181', 'Sürpriz silindi'));
  }

  Future<void> _openPlanner(SurpriseIdea idea) async {
    final result = await showGeneralDialog<(String, String)>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'surprise',
      barrierColor: const Color(0x80000000),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (ctx, _, _) => _PlanSheet(idea: idea),
      transitionBuilder: (ctx, anim, _, child) => FadeTransition(
        opacity: anim,
        child: SlideTransition(position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)), child: child),
      ),
    );
    if (result != null) await _plan(idea, result.$1, result.$2);
  }

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final surprises = ref.watch(surprisesProvider);
    // `usePartnerData()`: keeps her profile loaded for the messages to her.
    ref.watch(partnerDataProvider.select((d) => d.partnerProfile?.userId));
    final ideas = [for (final r in ref.watch(surpriseIdeasQuery).data ?? const <Map<String, dynamic>>[]) surpriseIdeaFromRow(r)];
    final categories = surpriseCategories(ideas);
    final filtered = _category == 'all' ? ideas : ideas.where((i) => i.category == _category).toList();
    final planned = surprises.plannedSurprises;
    final completed = surprises.completedSurprises;
    final muted = AV4.soft2(context);
    BoxDecoration card({double radius = 24, Border? border, Color? color}) =>
        BoxDecoration(color: color ?? a.surface, borderRadius: BorderRadius.circular(radius), boxShadow: V4.cardShadow, border: border);

    return FadeRise(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 128),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: card(radius: 28),
            child: Row(children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: a.coral, borderRadius: BorderRadius.circular(16)),
                child: AIcon(AIcons.gift, size: 24, color: a.onCoral),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('surprisetab_surpriz_planla_d495ce', 'Sürpriz Planla'), style: AV4.text(18, weight: FontWeight.w600, color: a.ink, ls: -0.01)),
                  Text(tr('surprisetab_onu_xosbext_etmek_ucun_7ecff1', 'Onu xoşbəxt etmək üçün'), style: AV4.text(13, color: muted)),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: a.coralSoft, borderRadius: BorderRadius.circular(18)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  AIcon(AIcons.trophy, size: 18, color: a.coral),
                  const SizedBox(width: 8),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(tr('untranslated_toplam_lheej5', 'Toplam'), style: AV4.text(11, weight: FontWeight.w500, color: a.coralText)),
                    Text('${surprises.totalPoints} xal', style: AV4.text(15, weight: FontWeight.w700, color: a.coralText, ls: -0.01)),
                  ]),
                ]),
              ),
            ]),
          ),
          if (planned.isNotEmpty) ...[
            const SizedBox(height: 22),
            Row(children: [
              AIcon(AIcons.clock, size: 18, color: a.coral),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '${tr('surprisetab_planlanmis_surprizler_3cd66a', 'Planlanmış Sürprizlər (')}${planned.length})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AV4.text(18, weight: FontWeight.w600, color: a.onBg, ls: -0.01),
                ),
              ),
            ]),
            for (final p in planned) ...[
              const SizedBox(height: 12),
              FadeRise(
                key: ValueKey('planned-${p['id']}'),
                dy: 0,
                dx: -20,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: card(),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: a.coralSoft, borderRadius: BorderRadius.circular(14)),
                        child: Text('${p['surprise_emoji'] ?? ''}', style: const TextStyle(fontSize: 22, height: 1.2)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${p['surprise_title'] ?? ''}', style: AV4.text(15, weight: FontWeight.w600, color: a.ink)),
                          const SizedBox(height: 2),
                          Row(children: [
                            AIcon(AIcons.calendar, size: 13, color: muted),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                _dateLong(p['planned_date'], 'd MMMM yyyy'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AV4.text(12.5, color: muted),
                              ),
                            ),
                          ]),
                        ]),
                      ),
                      PartnerTap(
                        key: ValueKey('planned-delete-${p['id']}'),
                        scale: 0.9,
                        onTap: () => unawaited(_delete('${p['id']}')),
                        child: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: a.coralSoft, shape: BoxShape.circle),
                          child: AIcon(AIcons.trash2, size: 17, color: a.coralText),
                        ),
                      ),
                      const SizedBox(width: 8),
                      PartnerTap(
                        key: ValueKey('planned-complete-${p['id']}'),
                        scale: 0.9,
                        onTap: () => unawaited(_complete(p)),
                        child: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(color: V4.green2, shape: BoxShape.circle),
                          child: const AIcon(AIcons.check, size: 20, color: Color(0xFFFFFFFF)),
                        ),
                      ),
                    ]),
                    if ((p['notes'] as String? ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(top: 8, start: 56),
                        child: Text('${p['notes']}', style: AV4.text(13, color: muted, height: 1.45)),
                      ),
                  ]),
                ),
              ),
            ],
          ],
          if (completed.isNotEmpty) ...[
            const SizedBox(height: 22),
            PartnerTap(
              key: const ValueKey('surprise-history'),
              scale: 0.98,
              onTap: () => setState(() => _showHistory = !_showHistory),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: card(),
                child: Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: a.green1, borderRadius: BorderRadius.circular(14)),
                    child: AIcon(AIcons.history, size: 20, color: a.greenInk),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr('surprisetab_surpriz_tarixcesi_46a7ab', 'Sürpriz Tarixçəsi'), style: AV4.text(15, weight: FontWeight.w600, color: a.ink)),
                      Text('${completed.length} ${tr('surprisetab_surpriz_tamamlanib_e7514f', 'sürpriz tamamlanıb')}', style: AV4.text(12.5, color: muted)),
                    ]),
                  ),
                  AnimatedRotation(
                    turns: _showHistory ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: AIcon(AIcons.chevronDown, size: 20, color: a.onBgSoft),
                  ),
                ]),
              ),
            ),
            if (_showHistory)
              for (final (i, c) in completed.indexed) ...[
                const SizedBox(height: 10),
                FadeRise(
                  key: ValueKey('completed-${c['id']}'),
                  dy: 0,
                  dx: -20,
                  delay: Duration(milliseconds: i * 50),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: card(),
                    child: Row(children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: a.green1, borderRadius: BorderRadius.circular(14)),
                        child: Text('${c['surprise_emoji'] ?? ''}', style: const TextStyle(fontSize: 20, height: 28 / 20)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${c['surprise_title'] ?? ''}', style: AV4.text(14, weight: FontWeight.w600, color: a.ink)),
                          Text(
                            c['completed_date'] != null ? _dateLong(c['completed_date'], 'd MMM yyyy') : tr('surprisetab_tamamlandi_5e0188', 'Tamamlandı'),
                            style: AV4.text(12, color: muted),
                          ),
                        ]),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(color: a.yellow1, borderRadius: BorderRadius.circular(999)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          AIcon(AIcons.star, size: 12, color: a.yellowInk),
                          const SizedBox(width: 4),
                          Text('+${c['surprise_points'] ?? 0}', style: AV4.text(12, weight: FontWeight.w600, color: a.yellowInk)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ],
          ],
          const SizedBox(height: 22),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              for (final (i, c) in categories.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                PartnerTap(
                  key: ValueKey('surprise-cat-${c.id}'),
                  onTap: () => setState(() => _category = c.id),
                  child: Container(
                    // v4 chip: 44 high pill, selected #D93A40 + white, unselected white + ink.
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: _category == c.id ? a.coral : a.surface,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: _category == c.id ? null : V4.cardShadow,
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(c.emoji),
                      const SizedBox(width: 8),
                      Text(c.label, style: AV4.text(13.5, weight: FontWeight.w600, color: _category == c.id ? a.onCoral : AV4.neutralInk(context))),
                    ]),
                  ),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 14),
          for (final (i, idea) in filtered.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            FadeRise(
              key: ValueKey('idea-${idea.id}'),
              delay: Duration(milliseconds: i * 50),
              child: _IdeaCard(
                idea: idea,
                planned: planned.any((p) => p['surprise_id'] == idea.id),
                onPlan: () => unawaited(_openPlanner(idea)),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FadeRise(
            dy: 0,
            delay: const Duration(milliseconds: 300),
            // v4 info row: rgba(255,255,255,.7), radius 24.
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: AV4.translucent(context), borderRadius: BorderRadius.circular(24)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  AIcon(AIcons.sparkles, size: 18, color: a.coral),
                  const SizedBox(width: 8),
                  Text(tr('surprisetab_ipucu_a842e4', 'İpucu'), style: AV4.text(15, weight: FontWeight.w600, color: a.ink)),
                ]),
                const SizedBox(height: 8),
                Text(
                  tr('surprisetab_kicik_ve_sade_jestler_cox_vaxt_53a074',
                      'Kiçik və sadə jestlər çox vaxt ən yadda qalanlar olur. Gözlənilməz anlarda edilən sürprizlər daha xüsusidir! 💕'),
                  style: AV4.text(13, color: muted, height: 1.5),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// v4 tinted tile per idea category (was a saturated gradient).
(Color, Color) _categoryTint(BuildContext context, String category) {
  final a = context.a;
  return switch (category) {
    'romantic' => (a.pink1, a.pinkInk),
    'care' => (a.lav1, a.lavInk),
    'adventure' => (a.yellow1, a.yellowInk),
    'gift' => (a.green1, a.greenInk),
    _ => (a.coralSoft, a.coralText),
  };
}

class _IdeaCard extends StatelessWidget {
  const _IdeaCard({required this.idea, required this.planned, required this.onPlan});
  final SurpriseIdea idea;
  final bool planned;
  final VoidCallback onPlan;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final (diffBg, diffFg) = switch (idea.difficulty) {
      'easy' => (a.green1, a.greenInk),
      'medium' => (a.yellow1, a.yellowInk),
      'hard' => (a.pink1, a.pinkInk),
      _ => (a.surfaceSoft, a.inkSoft),
    };
    final diffLabel = idea.difficulty == 'easy'
        ? tr('surprisetab_difficulty_easy', 'Asan')
        : idea.difficulty == 'medium'
            ? tr('surprisetab_difficulty_orta', 'Orta')
            : tr('surprisetab_cetin_4bf032', 'Çətin');
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: a.surface,
        borderRadius: BorderRadius.circular(24),
        // v4 card: no border at rest; a planned idea keeps a 1.5px coral ring.
        border: Border.all(color: planned ? a.coral.withValues(alpha: 0.5) : const Color(0x00000000), width: 1.5),
        boxShadow: V4.cardShadow,
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 52,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: _categoryTint(context, idea.category).$1, borderRadius: BorderRadius.circular(16)),
          child: Text(idea.emoji, style: const TextStyle(fontSize: 24, height: 32 / 24)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(idea.title, style: AV4.text(15, weight: FontWeight.w600, color: a.ink)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: diffBg, borderRadius: BorderRadius.circular(999)),
                child: Text(diffLabel, style: AV4.text(11, weight: FontWeight.w600, color: diffFg, height: 1.1)),
              ),
            ]),
            const SizedBox(height: 4),
            if (idea.description != null) Text(idea.description!, maxLines: 2, overflow: TextOverflow.ellipsis, style: AV4.text(13, color: AV4.soft2(context), height: 1.45)),
            const SizedBox(height: 12),
            Row(children: [
              AIcon(AIcons.star, size: 16, color: a.yellowInk),
              const SizedBox(width: 4),
              Expanded(child: Text('+${idea.points} xal', style: AV4.text(13, weight: FontWeight.w600, color: a.yellowInk))),
              if (planned)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  AIcon(AIcons.clock, size: 13, color: a.coralText),
                  const SizedBox(width: 4),
                  Text(tr('surprisetab_planlandi_3fb737', 'Planlandı'), style: AV4.text(12.5, weight: FontWeight.w600, color: a.coralText)),
                ])
              else
                PartnerTap(
                  key: ValueKey('idea-plan-${idea.id}'),
                  onTap: onPlan,
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(color: a.coral, borderRadius: BorderRadius.circular(19)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      AIcon(AIcons.sparkles, size: 15, color: a.onCoral),
                      const SizedBox(width: 6),
                      Text(tr('surprisetab_planla', 'Planla'), style: AV4.text(13.5, weight: FontWeight.w600, color: a.onCoral)),
                    ]),
                  ),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// The planning modal: a date (from today) and an optional note.
class _PlanSheet extends StatefulWidget {
  const _PlanSheet({required this.idea});
  final SurpriseIdea idea;

  @override
  State<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends State<_PlanSheet> {
  String _date = '';
  final TextEditingController _notes = TextEditingController();

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DomainClock.now();
    final first = DateTime(now.year, now.month, now.day);
    final current = storedCalendarDate(_date);
    final picked = await showDatePicker(context: context, initialDate: current ?? first, firstDate: first, lastDate: DateTime(now.year + 5, 12, 31));
    if (picked != null && mounted) setState(() => _date = localDateKey(picked));
  }

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final idea = widget.idea;
    final mq = MediaQuery.of(context);
    // v4 field inside a white sheet: soft fill + 1px line, radius 24.
    final field = BoxDecoration(color: AV4.fieldFill(context, inCard: true), borderRadius: BorderRadius.circular(24), border: Border.all(color: a.line));
    final label = AV4.text(14, weight: FontWeight.w500, color: a.ink);
    final shown = storedCalendarDate(_date);
    final tint = _categoryTint(context, idea.category);
    return AScope(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            constraints: BoxConstraints(maxWidth: 512, maxHeight: mq.size.height * 0.85),
            decoration: BoxDecoration(color: a.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(22, 14, 22, (mq.padding.bottom > 0 ? mq.padding.bottom : 20) + 100 + mq.viewInsets.bottom),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(
                  child: Container(width: 40, height: 5, margin: const EdgeInsets.only(bottom: 22), decoration: BoxDecoration(color: a.lineStrong, borderRadius: BorderRadius.circular(999))),
                ),
                Row(children: [
                  Container(
                    width: 60,
                    height: 60,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: tint.$1, borderRadius: BorderRadius.circular(18)),
                    child: Text(idea.emoji, style: const TextStyle(fontSize: 30, height: 36 / 30)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(idea.title, style: AV4.text(18, weight: FontWeight.w600, color: a.ink, ls: -0.01)),
                      if (idea.description != null) Text(idea.description!, style: AV4.text(13, color: AV4.soft2(context), height: 1.45)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(tr('surprisetab_tarix_sec_937037', 'Tarix seç'), style: label),
                ),
                GestureDetector(
                  key: const ValueKey('surprise-date'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => unawaited(_pickDate()),
                  child: Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    alignment: AlignmentDirectional.centerStart,
                    decoration: field,
                    child: Row(children: [
                      AIcon(AIcons.calendar, size: 18, color: AV4.placeholder(context)),
                      const SizedBox(width: 10),
                      Text(shown == null ? 'dd/mm/yyyy' : formatDatePattern(shown, 'dd.MM.yyyy'),
                          style: AV4.text(14.5, color: shown == null ? AV4.placeholder(context) : a.ink)),
                    ]),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(tr('surprisetab_qeyd_isteye_bagli_96c689', 'Qeyd (istəyə bağlı)'), style: label),
                ),
                Container(
                  height: 96,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  decoration: field,
                  child: TextField(
                    key: const ValueKey('surprise-notes'),
                    controller: _notes,
                    maxLines: null,
                    expands: true,
                    cursorColor: a.coral,
                    style: AV4.text(14.5, color: a.ink, height: 1.45),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: tr('surprisetab_xususi_qeydler_6c6d1f', 'Xüsusi qeydlər...'),
                      hintStyle: AV4.text(14.5, color: AV4.placeholder(context), height: 1.45),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                PartnerTap(
                  key: const ValueKey('surprise-submit'),
                  scale: 0.98,
                  enabled: _date.isNotEmpty,
                  onTap: () => Navigator.of(context).pop((_date, _notes.text)),
                  child: Opacity(
                    opacity: _date.isNotEmpty ? 1 : 0.45,
                    // v4 main action: solid #D93A40 pill, 60 high, coral shadow (no gradient).
                    child: Container(
                      height: 60,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(30), color: a.coral, boxShadow: _date.isNotEmpty ? a.coralShadow : null),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        AIcon(AIcons.gift, size: 20, color: a.onCoral),
                        const SizedBox(width: 8),
                        Text(tr('surprisetab_surprizi_planla_f95b6f', 'Sürprizi Planla'), style: AV4.text(16, weight: FontWeight.w600, color: a.onCoral)),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
