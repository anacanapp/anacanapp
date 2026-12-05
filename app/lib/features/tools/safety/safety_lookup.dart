// Ported from: src/components/tools/SafetyLookup.tsx
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/auth/auth_providers.dart';
import '../../../core/cache/cache.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/net/backend_providers.dart';
import '../../../design/design.dart';
import '../../../domain/js_compat.dart';
import '../../../domain/pregnancy/pregnancy_utils.dart' show getRealCalendarAge;
import '../../legal/medical_disclaimer.dart' show MedicalDisclaimer, MedicalDisclaimerVariant;
import '../data/data.dart' show safetyCategoriesQuery, safetyItemsQuery;
import '../kit/kit.dart';
import '../pregnancy_common/pregnancy_ui.dart';

/// `supabase.functions.invoke('safety-ai-lookup', { body })` → `{ data, error }` (tests override it).
final safetyAiLookupProvider = Provider<Future<({Object? data, Object? error})> Function(Map<String, Object?> body)>((ref) {
  SupabaseClient client() => ref.read(supabaseClientProvider);
  return (body) async {
    try {
      final res = await client().functions.invoke('safety-ai-lookup', body: body);
      return (data: res.data, error: null);
    } catch (e) {
      return (data: null, error: e);
    }
  };
});

typedef _Status = ({Gradient grad, Color soft, Color ink, Color deepInk, AIconData icon, String label, String emoji});

/// React bug: the az/de/ar/ka/kk/uz dictionaries hold a bare `\` for this key (the `\"` of the source literal cut
/// the extracted text); React renders it. Fall back to the Azerbaijani text instead.
String _aiSearchSuffix() {
  final value = tr('safetylookup_ai_ile_axtaris_edin_780816', '" — AI ilə axtarış edin');
  return value == r'\' ? '" — AI ilə axtarış edin' : value;
}

class SafetyLookup extends ConsumerStatefulWidget {
  const SafetyLookup({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  ConsumerState<SafetyLookup> createState() => _SafetyLookupState();
}

class _SafetyLookupState extends ConsumerState<SafetyLookup> {
  final TextEditingController _search = TextEditingController();
  String _category = 'all';
  bool _aiLoading = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  _Status _status(String? level) {
    final a = context.a;
    return switch (level) {
      'safe' => (grad: a.gradGreen, soft: a.green1, ink: a.greenInk, deepInk: a.greenInk, icon: AIcons.shieldCheck, label: tr('safetylookup_tehlukesiz_1f31cb', 'Təhlükəsiz'), emoji: '✅'),
      'warning' => (grad: a.gradYellow, soft: a.yellow1, ink: a.yellowInk, deepInk: a.yellowInk, icon: AIcons.shieldAlert, label: tr('safetylookup_ehtiyatli_ba7ebe', 'Ehtiyatlı'), emoji: '⚠️'),
      'danger' => (grad: a.gradPink, soft: a.pink1, ink: a.pinkInk, deepInk: a.alertInk, icon: AIcons.shieldX, label: tr('safetylookup_tehlukeli_056934', 'Təhlükəli'), emoji: '🚫'),
      _ => (
          grad: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a.surfaceSoft, a.lineStrong]),
          soft: a.surfaceSoft,
          ink: a.inkSoft,
          deepInk: a.ink,
          icon: AIcons.shield,
          label: tr('safetylookup_namelum_134662', 'Naməlum'),
          emoji: '❓',
        ),
    };
  }

  Future<void> _aiSearch() async {
    final toast = AToastHost.of(context);
    final q = _search.text.trim();
    if (q.length < 2) {
      toast.show(title: tr('safetylookup_en_azi_2_simvol_yazin_f08b6d', 'Ən azı 2 simvol yazın'), destructive: true);
      return;
    }
    final profile = ref.read(authProfileProvider);
    final userContext = <String, Object?>{'lifeStage': profile?.lifeStage};
    if (profile?.lifeStage == 'bump' && (profile?.lastPeriodDate ?? '').isNotEmpty) {
      final lmp = jsParseDate(profile!.lastPeriodDate!);
      if (lmp != null) {
        final diffDays = ((DomainClock.nowMs() - lmp.millisecondsSinceEpoch) / 86400000).floor();
        userContext['pregnancyWeek'] = (diffDays / 7).floor();
      }
    } else if (profile?.lifeStage == 'mommy' && (profile?.babyBirthDate ?? '').isNotEmpty) {
      userContext['babyAgeMonths'] = getRealCalendarAge(profile!.babyBirthDate).months;
      userContext['babyName'] = profile.babyName;
    }
    setState(() => _aiLoading = true);
    try {
      final res = await ref.read(safetyAiLookupProvider)({
        'query': q,
        'category': ?(_category != 'all' ? _category : null),
        'userContext': userContext,
        'language': currentLanguage(),
      });
      if (res.error != null) throw res.error!;
      final data = res.data;
      if (data is Map && data['success'] == true && data['item'] is Map) {
        await ref.read(queryClientProvider).invalidateQueries(queryKey: const ['safety_items']);
        final item = Map<String, dynamic>.from(data['item'] as Map);
        toast.show(
          title: tr('safetylookup_ai_ile_tapildi_5c2d49', 'AI ilə tapıldı! ✨'),
          description: '${item['name']} ${tr('safety_added_to_database', 'bazaya əlavə edildi')}',
        );
        if (mounted) unawaited(_openDetail(item));
      } else {
        toast.show(title: tr('safetylookup_hec_ne_tapilmadi_6a4eca', 'Heç nə tapılmadı'), destructive: true);
      }
    } catch (e) {
      toast.show(title: tr('safetylookup_xeta_bas_verdi_f22fba', 'Xəta baş verdi'), description: '$e', destructive: true);
    } finally {
      if (mounted) setState(() => _aiLoading = false);
    }
  }

  Future<void> _openDetail(Map<String, dynamic> item) => showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'dialog',
        barrierColor: const Color(0x80000000),
        transitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (ctx, _, _) => Center(child: AScope(child: _SafetyDetail(item: item, status: _status(item['safety_level'] as String?)))),
        transitionBuilder: (ctx, anim, _, child) => FadeTransition(
          opacity: anim,
          child: ScaleTransition(scale: Tween<double>(begin: 0.9, end: 1).animate(anim), child: child),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final itemsQ = ref.watch(safetyItemsQuery);
    final categoriesQ = ref.watch(safetyCategoriesQuery);
    if (itemsQ.isLoading || categoriesQ.isLoading) return const ToolLoading();
    final items = itemsQ.data ?? const <Map<String, dynamic>>[];
    final hamisi = tr('safetylookup_hamisi_6dc013', 'hamısı');
    final categories = [
      (id: 'all', name: tr('safetylookup_hamisi_c73c4d', 'Hamısı'), emoji: '✨'),
      for (final c in categoriesQ.data ?? const <Map<String, dynamic>>[])
        if (c['category_id'] != 'all' && '${c['name'] ?? ''}'.toLowerCase() != hamisi)
          (id: '${c['category_id']}', name: '${c['name'] ?? ''}', emoji: (c['emoji'] as String?)?.isNotEmpty == true ? c['emoji'] as String : '📦'),
    ];
    final q = _search.text.toLowerCase();
    final filtered = [
      for (final i in items)
        if ('${i['name'] ?? ''}'.toLowerCase().contains(q) && (_category == 'all' || i['category'] == _category)) i,
    ];
    int count(String level) => filtered.where((i) => i['safety_level'] == level).length;

    return ToolPage(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ToolHeader(
          onBack: widget.onBack,
          eyebrow: tr('safetylookup_ne_yoxlamaq_isteyirsiniz_33ce31', 'Nə yoxlamaq istəyirsiniz?'),
          title: tr('safetylookup_tehlukesizlik_sorgusu_bd80c3', 'Təhlükəsizlik Sorğusu'),
        ),
        PSearchBox(
          fieldKey: const ValueKey('safety-search'),
          controller: _search,
          iconSize: 16,
          placeholder: tr('safetylookup_ne_yoxlamaq_isteyirsiniz_33ce31', 'Nə yoxlamaq istəyirsiniz?'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        const MedicalDisclaimer(variant: MedicalDisclaimerVariant.anacan),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            for (final s in [
              (emoji: '✅', count: count('safe'), bg: a.green1, ink: a.greenInk),
              (emoji: '⚠️', count: count('warning'), bg: a.yellow1, ink: a.yellowInk),
              (emoji: '🚫', count: count('danger'), bg: a.pink1, ink: a.pinkInk),
            ]) ...[
              if (s.emoji != '✅') const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(color: s.bg, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(s.emoji, style: const TextStyle(fontSize: 14)),
                  const SizedBox(width: 6),
                  Text('${s.count}', style: V4.t(14, weight: FontWeight.w700, color: s.ink)),
                ]),
              ),
            ],
          ]),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(children: [
            for (var i = 0; i < categories.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              GestureDetector(
                key: ValueKey('safety-cat-${categories[i].id}'),
                onTap: () => setState(() => _category = categories[i].id),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: _category == categories[i].id ? a.coral : a.surface,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: _category == categories[i].id ? null : V4.cardShadow,
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(categories[i].emoji, style: const TextStyle(fontSize: 14)),
                    const SizedBox(width: 6),
                    Text(categories[i].name, style: V4.t(13.5, weight: FontWeight.w600, color: _category == categories[i].id ? a.onCoral : a.ink)),
                  ]),
                ),
              ),
            ],
          ]),
        ),
        for (var i = 0; i < filtered.length; i++) ...[if (i > 0) const SizedBox(height: 10), _itemRow(context, filtered[i])],
        if (filtered.isEmpty && _search.text.trim().length >= 2)
          ACard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 30),
            child: Column(children: [
              Padding(padding: const EdgeInsets.only(bottom: 14), child: V4IconTile(icon: AIcons.search, size: 56, radius: 18, iconSize: 24, tint: a.surfaceSoft, ink: a.inkSoft)),
              Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(tr('safetylookup_bazada_tapilmadi_1e2889', 'Bazada tapılmadı'), style: V4.t(17, weight: FontWeight.w600, color: a.ink))),
              Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Text('"${_search.text}${_aiSearchSuffix()}', textAlign: TextAlign.center, style: V4.t(13.5, color: a.bodyText, height: 1.5)),
              ),
              Opacity(
                opacity: _aiLoading ? 0.6 : 1,
                child: PCtaButton(
                  key: const ValueKey('safety-ai'),
                  block: false,
                  height: 52,
                  leading: _aiLoading ? null : AIcons.zap,
                  onTap: _aiLoading ? null : () => unawaited(_aiSearch()),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_aiLoading) ...[
                      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFFFFFFFF))),
                      const SizedBox(width: 6),
                    ],
                    Text(_aiLoading ? tr('safetylookup_axtarilir_f0f94f', 'Axtarılır...') : tr('safetylookup_ai_ile_axtar_01b8df', 'AI ilə axtar')),
                  ]),
                ),
              ),
            ]),
          ),
        if (filtered.isEmpty && _search.text.trim().length < 2)
          ACard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 30),
            child: Column(children: [
              Padding(padding: const EdgeInsets.only(bottom: 12), child: V4IconTile(icon: AIcons.shield, size: 56, radius: 18, iconSize: 24, tint: a.green1, ink: a.greenInk)),
              Text(tr('safetylookup_axtaris_etmeye_baslayin_5447ec', 'Axtarış etməyə başlayın'), style: V4.t(14, color: a.bodyText)),
            ]),
          ),
      ]),
    );
  }

  Widget _itemRow(BuildContext context, Map<String, dynamic> item) {
    final a = context.a;
    final cfg = _status(item['safety_level'] as String?);
    return GestureDetector(
      key: ValueKey('safety-item-${item['id']}'),
      onTap: () => unawaited(_openDetail(item)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
        child: Row(children: [
          V4IconTile(icon: cfg.icon, tint: cfg.soft, ink: cfg.deepInk, iconSize: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${item['name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(15, weight: FontWeight.w600, color: a.ink)),
              const SizedBox(height: 2),
              Text('${item['description'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(13, color: a.inkSoft)),
            ]),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: cfg.soft, borderRadius: BorderRadius.circular(999)),
            child: Text(cfg.label, style: V4.t(11.5, weight: FontWeight.w600, color: cfg.ink)),
          ),
        ]),
      ),
    );
  }
}

class _SafetyDetail extends StatelessWidget {
  const _SafetyDetail({required this.item, required this.status});
  final Map<String, dynamic> item;
  final _Status status;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final level = item['safety_level'];
    Widget tip(AIconData icon, Color color, String text) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 3), child: AIcon(icon, size: 14, color: color)),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: V4.t(13.5, color: a.bodyText, height: 1.5))),
          ]),
        );
    return Material(
      type: MaterialType.transparency,
      child: Container(
        key: const ValueKey('safety-detail'),
        constraints: BoxConstraints(maxWidth: 384, maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        margin: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(28), boxShadow: a.liftShadow),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: status.soft, borderRadius: BorderRadius.circular(22)),
              child: Row(children: [
                V4IconTile(icon: status.icon, tint: a.surface, ink: status.deepInk, iconSize: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${item['name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(18, weight: FontWeight.w700, color: status.deepInk)),
                    const SizedBox(height: 2),
                    Text('${status.emoji} ${status.label}', style: V4.t(13, weight: FontWeight.w600, color: status.deepInk)),
                  ]),
                ),
              ]),
            ),
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text('${item['description'] ?? ''}', style: V4.t(14, color: a.bodyText, height: 1.6)),
            ),
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: a.surfaceSoft, borderRadius: BorderRadius.circular(22)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  AIcon(AIcons.sparkles, size: 16, color: a.coralText),
                  const SizedBox(width: 8),
                  Text(tr('safetylookup_tovsiyeler_17a8f7', 'Tövsiyələr'), style: V4.t(15, weight: FontWeight.w600, color: a.ink)),
                ]),
                const SizedBox(height: 2),
                if (level == 'safe') ...[
                  tip(AIcons.check, a.greenInk, tr('safetylookup_hamilelik_dovrunde_istifade_ed_b320b9', 'Hamiləlik dövründə istifadə edə bilərsiniz')),
                  tip(AIcons.check, a.greenInk, tr('safetylookup_miqdari_normal_saxlayin_f90941', 'Miqdarı normal saxlayın')),
                ],
                if (level == 'warning') ...[
                  tip(AIcons.triangleAlert, a.yellowInk, tr('safetylookup_hekiminizle_meslehetlesin_1366f8', 'Həkiminizlə məsləhətləşin')),
                  tip(AIcons.triangleAlert, a.yellowInk, tr('safetylookup_miqdari_mehdudlasdirin_9faa97', 'Miqdarı məhdudlaşdırın')),
                ],
                if (level == 'danger') ...[
                  tip(AIcons.x, a.coralText, tr('safetylookup_hamilelik_dovrunde_istifade_et_7bc436', 'Hamiləlik dövründə istifadə etməyin')),
                  tip(AIcons.x, a.coralText, tr('safetylookup_alternativ_axtarin_7735a0', 'Alternativ axtarın')),
                ],
              ]),
            ),
            const Padding(padding: EdgeInsets.only(bottom: 12), child: MedicalDisclaimer(variant: MedicalDisclaimerVariant.anacan)),
            PCtaButton(
              key: const ValueKey('safety-detail-close'),
              height: 52,
              onTap: () => Navigator.of(context).pop(),
              child: Text(tr('safetylookup_bagla_84bdc9', 'Bağla')),
            ),
          ]),
        ),
      ),
    );
  }
}
