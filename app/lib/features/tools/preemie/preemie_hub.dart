// Ported from: src/components/tools/PreemieHubScreen.tsx
//
// Guide for babies born before 37 weeks: corrected age, NICU, kangaroo care, feeding, infection protection and
// danger signs (one open accordion item at a time), with a personal status card for a premature selected child.
// v4 layout (design artboard Preemie.dc.html): the six topics are tabs, one topic shown at a time.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';

import '../../../core/i18n/language_controller.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/design.dart';
import '../../baby/hooks/baby_services.dart';
import '../../baby/hooks/use_children.dart';
import '../kit/kit.dart' show SafetyStrip;
import '../v4_common/v4_tool.dart';

class _Item {
  const _Item(this.id, this.emoji, this.title, this.body);
  final String id;
  final String emoji;
  final String title;
  final String body;
}

class _Section {
  const _Section(this.id, this.icon, this.iconBg, this.title, this.intro, this.items);
  final String id;
  final AIconData icon;
  final BoxDecoration Function(ATokens a) iconBg;
  final String title;
  final String? intro;
  final List<_Item> items;
}

List<_Section> _sections() => [
      _Section('corrected', AIcons.calendarClock, (a) => BoxDecoration(color: a.peach1, borderRadius: BorderRadius.circular(12)), tr('preemie_sec_corrected', 'Korreksiya olunmuş yaş nədir?'),
          tr('preemie_sec_corrected_intro', 'Vaxtından əvvəl doğulan körpənin inkişafı gözlənilən doğum tarixindən (EDD) hesablanan yaşla qiymətləndirilir.'), [
        _Item('c1', '🧮', tr('preemie_c1_t', 'Necə hesablanır?'),
            tr('preemie_c1_b', 'Korreksiya olunmuş yaş = real (xronoloji) yaş − erkənlik müddəti. Məsələn, körpə 2 ay əvvəl doğulubsa və indi 5 aylıqdırsa, korreksiya olunmuş yaşı 3 aydır. Praktikada bu, gözlənilən doğum tarixindən (EDD) bu günə qədər keçən müddətə bərabərdir.')),
        _Item('c2', '📈', tr('preemie_c2_t', 'Harada istifadə olunur?'),
            tr('preemie_c2_b', 'İnkişaf mərhələləri (dönmə, oturma, yerimə), böyümə əyriləri (çəki/boy percentilləri), oyun və məşğuliyyət seçimi — hamısı korreksiya olunmuş yaşla qiymətləndirilməlidir. Anacan bunu avtomatik tətbiq edir: böyümə qrafiki, günlük inkişaf məzmunu və oyun tövsiyələri artıq korreksiya olunmuş yaşla işləyir.')),
        _Item('c3', '💉', tr('preemie_c3_t', 'Harada istifadə OLUNMUR?'),
            tr('preemie_c3_b', 'Peyvəndlər korreksiya olunmuş yaşa görə DEYİL, real doğum tarixinə görə vurulur (beynəlxalq standart — WHO/AAP). Peyvənd təqvimini gecikdirməyin: vaxtından əvvəl doğulan körpələr infeksiyalara daha həssasdır və qorunmaya daha tez ehtiyac duyur.')),
        _Item('c4', '⏳', tr('preemie_c4_t', 'Nə vaxta qədər?'),
            tr('preemie_c4_b', 'Adətən 24 ay (2 yaş) korreksiya olunmuş yaşa qədər. Bu yaşdan sonra əksər körpələr yaşıdlarına çatır və korreksiyaya ehtiyac qalmır. Bəzi hallarda (çox erkən doğulanlar üçün) həkim 3 yaşa qədər davam etməyi məsləhət görə bilər.')),
      ]),
      _Section('nicu', AIcons.stethoscope, (a) => BoxDecoration(color: a.blue1, borderRadius: BorderRadius.circular(12)), tr('preemie_sec_nicu', 'NICU (intensiv qayğı) bələdçisi'),
          tr('preemie_sec_nicu_intro', 'Yenidoğulmuşların intensiv qayğı şöbəsi qorxuducu görünə bilər — amma orada nə baş verdiyini bilmək narahatlığı azaldır.'), [
        _Item('n1', '🖥️', tr('preemie_n1_t', 'Avadanlıq sizi qorxutmasın'),
            tr('preemie_n1_b', 'Monitorlar ürək ritmi, tənəffüs və oksigeni izləyir; qidalanma zondu körpə əmməyi öyrənənə qədər süd verir; CPAP tənəffüsə dəstəkdir; inkubator istiliyi qoruyur. Siqnal səsləri çox vaxt kiçik dəyişikliklərdir — hər siqnal təhlükə demək deyil.')),
        _Item('n2', '🤱', tr('preemie_n2_t', 'Valideyn kimi rolunuz böyükdür'),
            tr('preemie_n2_b', 'Səsiniz, toxunuşunuz və ana südü — heç bir avadanlığın verə bilmədiyi şeylərdir. Körpənizlə danışın, mahnı oxuyun, mümkün olanda dəri-dəriyə təmas edin. Tibb heyətindən körpənin qayğısında iştirak etməyi istəyin (bez dəyişmə, temperatur ölçmə).')),
        _Item('n3', '❓', tr('preemie_n3_t', 'Sual verməkdən çəkinməyin'),
            tr('preemie_n3_b', 'Hər gün soruşa biləcəkləriniz: bu gün çəkisi nə qədərdir? Qidalanma necə gedir? Bu günün planı nədir? Evə yazılmaq üçün hansı mərhələlər qalıb? Suallarınızı telefonda qeyd edin — görüşdə unutmayasınız.')),
        _Item('n4', '🏠', tr('preemie_n4_t', 'Evə yazılma meyarları'),
            tr('preemie_n4_b', 'Adətən körpə evə hazırdır: öz temperaturunu saxlaya bildikdə, zondsuz (sinə və ya butulka ilə) qidalana bildikdə, sabit çəki artımı olduqda və tənəffüs pauzaları (apnoe) keçdikdə. Bu adətən orijinal doğum tarixinə (EDD-yə) yaxın vaxta düşür.')),
        _Item('n5', '💛', tr('preemie_n5_t', 'Özünüzə də qulluq edin'),
            tr('preemie_n5_b', 'NICU səyahəti marafondur, sprint deyil. Yemək yeyin, yatın, növbələşin. Ağlamaq normaldır. Anacan-ın Mental Sağlamlıq alətindən istifadə edin və Community-dəki digər preemie valideynləri ilə əlaqə saxlayın — bu yolu keçən tək siz deyilsiniz.')),
      ]),
      _Section('kangaroo', AIcons.heartHandshake, (a) => BoxDecoration(color: a.pink1, borderRadius: BorderRadius.circular(12)), tr('preemie_sec_kangaroo', 'Kenquru qayğısı (dəri-dəriyə)'),
          tr('preemie_sec_kangaroo_intro', 'Dəri-dəriyə təmas preemie körpələr üçün elmi sübutlu ən güclü "müalicələrdən" biridir.'), [
        _Item('k1', '🔬', tr('preemie_k1_t', 'Faydaları (elmi sübutlu)'),
            tr('preemie_k1_b', 'Körpənin istiliyini, ürək ritmini və tənəffüsünü sabitləşdirir, çəki artımını sürətləndirir, yuxusunu dərinləşdirir, ananın süd ifrazını artırır və valideyn-körpə bağlılığını gücləndirir. ÜST (WHO) kenquru qayğısını bütün preemie körpələr üçün tövsiyə edir.')),
        _Item('k2', '📋', tr('preemie_k2_t', 'Necə edilir?'),
            tr('preemie_k2_b', 'Körpə yalnız bezlə sinənizə şaquli qoyulur, başı yana çevrilir (tənəffüs yolu açıq), üstündən yumşaq örtüklə örtülür. Rahat oturun və dincəlin. NICU-dadırsınızsa, vaxtı və qaydanı tibb heyəti ilə razılaşdırın.')),
        _Item('k3', '⏱️', tr('preemie_k3_t', 'Nə qədər?'),
            tr('preemie_k3_b', 'Mümkün qədər çox — hər seans ideal olaraq ən azı 60 dəqiqə (qısa seanslar körpəni yormaya bilər, amma köçürmə prosesi stress yaradır). Gündəlik rutinə çevirin.')),
        _Item('k4', '👨', tr('preemie_k4_t', 'Ata da edə bilər'),
            tr('preemie_k4_b', 'Kenquru qayğısı yalnız ana üçün deyil — ata ilə dəri-dəriyə təmas eyni dərəcədə faydalıdır və ataya körpə ilə erkən bağlılıq qurmağa kömək edir. Növbələşin.')),
      ]),
      _Section('feeding', AIcons.milk, (a) => BoxDecoration(color: a.yellow1, borderRadius: BorderRadius.circular(12)), tr('preemie_sec_feeding', 'Qidalanma və əmizdirmə'),
          tr('preemie_sec_feeding_intro', 'Ana südü preemie körpə üçün qida yox, dərmandır — infeksiyalardan qoruyur və bağırsağı yetişdirir.'), [
        _Item('f1', '🍼', tr('preemie_f1_t', 'İlk günlər: sağma rejimi'),
            tr('preemie_f1_b', 'Körpə hələ əmə bilmirsə belə, doğuşdan sonra ilk 6 saat ərzində sağmağa başlayın və gündə 8-10 dəfə (gecə daxil) davam edin — bu, süd ifrazını qoruyur. İlk damla kolostrum belə qiymətlidir; NICU-ya çatdırın.')),
        _Item('f2', '🔄', tr('preemie_f2_t', 'Zonddan sinəyə keçid mərhələlidir'),
            tr('preemie_f2_b', 'Əmmə-udma-nəfəs koordinasiyası adətən 32-34 həftəlikdə formalaşır. Keçid tədricən olur: əvvəl zondla qidalanma zamanı sinəyə "tanışlıq" (qeyri-qidalandırıcı əmmə), sonra qısa əmizdirmələr, sonra tam keçid. Səbirli olun — bu bacarıq məşq tələb edir.')),
        _Item('f3', '💪', tr('preemie_f3_t', 'Gücləndirici (fortifier) nədir?'),
            tr('preemie_f3_b', 'Bəzi preemie körpələrə ana südünə əlavə kalori, zülal və mineral verən gücləndirici təyin olunur — bu, ana südünün "kifayət etməməsi" demək deyil, sadəcə preemie körpənin tələbatı daha yüksəkdir. Yalnız həkim təyini ilə istifadə olunur.')),
        _Item('f4', '⚖️', tr('preemie_f4_t', 'Çəki izləməsi'),
            tr('preemie_f4_b', 'Çəki artımı preemie körpənin ən vacib göstəricilərindən biridir. Anacan-ın Böyümə İzləyicisində ölçüləri qeyd edin — qrafik avtomatik korreksiya olunmuş yaşla qurulur, yəni körpəniz yaşıdları ilə düzgün müqayisə olunur.')),
      ]),
      _Section('infection', AIcons.shieldCheck, (a) => BoxDecoration(color: a.green1, borderRadius: BorderRadius.circular(12)), tr('preemie_sec_infection', 'İnfeksiyadan qorunma (RSV daxil)'),
          tr('preemie_sec_infection_intro', 'Preemie körpənin immun sistemi hələ yetişməyib — ilk aylar sadə qaydalar böyük fərq yaradır.'), [
        _Item('i1', '🧼', tr('preemie_i1_t', 'Qızıl qayda: əl yumaq'),
            tr('preemie_i1_b', 'Körpəyə toxunmazdan əvvəl hər kəs əlini sabunla yumalı və ya dezinfeksiya etməlidir — istisnasız. Bu, ən sadə və ən effektiv qorunmadır.')),
        _Item('i2', '🚷', tr('preemie_i2_t', 'Ziyarətçi qaydaları'),
            tr('preemie_i2_b', 'Soyuqdəymə, öskürək və ya qızdırması olan heç kəs körpəyə yaxınlaşmamalıdır. Körpənin üzündən və əllərindən öpməyə icazə verməyin. İlk aylarda ziyarətçi sayını minimum saxlayın.')),
        _Item('i3', '🚭', tr('preemie_i3_t', 'Siqaret dumanı — qəti qadağa'),
            tr('preemie_i3_b', 'Siqaret dumanı (paltar üzərindəki qalıq daxil) preemie körpədə tənəffüs problemləri və ani körpə ölümü sindromu (SIDS) riskini kəskin artırır. Evdə və körpənin yanında siqaretə tam qadağa qoyun.')),
        _Item('i4', '🦠', tr('preemie_i4_t', 'RSV mövsümündə (payız-qış) diqqət'),
            tr('preemie_i4_b', 'RSV (respirator sinsitial virus) preemie körpələr üçün ən təhlükəli mövsümi virusdur. Payız-qış aylarında izdihamlı qapalı yerlərdən (ticarət mərkəzi, toy) uzaq durun. Körpənizin RSV-dən qorunma immunizasiyasına uyğun olub-olmadığını pediatrınızla müzakirə edin.')),
        _Item('i5', '💉', tr('preemie_i5_t', 'Peyvəndləri gecikdirməyin'),
            tr('preemie_i5_b', 'Preemie körpələr peyvəndləri real (xronoloji) yaşa görə, adi təqvimlə alır — korreksiya olunmuş yaş gözlənilmir. Ailə üzvlərinin qrip və göyöskürək peyvəndləri də körpəni dolayı qoruyur ("kokon strategiyası").')),
      ]),
      _Section('danger', AIcons.baby, (a) => BoxDecoration(gradient: a.alertBg, borderRadius: BorderRadius.circular(12)), tr('preemie_sec_danger', 'Nə vaxt dərhal həkimə?'),
          tr('preemie_sec_danger_intro', 'Preemie körpələrdə vəziyyət sürətlə dəyişə bilər — bu əlamətlərdə gözləməyin, dərhal tibbi yardım alın.'), [
        _Item('d1', '😮‍💨', tr('preemie_d1_t', 'Tənəffüs problemləri'),
            tr('preemie_d1_b', '15-20 saniyədən uzun nəfəs pauzaları (apnoe), inilti ilə nəfəs, burun pərlərinin gərilməsi, qabırğaarası batıqlar, dodaqların/üzün göyərməsi — dərhal təcili yardım çağırın.')),
        _Item('d2', '🌡️', tr('preemie_d2_t', 'Temperatur'),
            tr('preemie_d2_b', 'Qoltuqaltı temperatur 36.4°C-dən aşağı və ya 38°C-dən yuxarıdırsa — preemie körpədə hər ikisi ciddi qəbul edilməli və dərhal həkimə bildirilməlidir. Qızdırmanı evdə "salmağa" çalışıb gözləməyin.')),
        _Item('d3', '🍼', tr('preemie_d3_t', 'Qidalanma və aktivlik'),
            tr('preemie_d3_b', 'Ardıcıl 2-3 qidalanmadan imtina, adətkərdə olmayan süstlük/oyanmama, davamlı qusma (xüsusən yaşıl rəngli) — təcili qiymətləndirmə tələb edir.')),
        _Item('d4', '💧', tr('preemie_d4_t', 'Susuzlaşma əlamətləri'),
            tr('preemie_d4_b', '24 saatda 4-dən az islanmış bez, batıq əmgək, ağlayanda göz yaşının olmaması — susuzlaşma əlamətləridir. Anacan-dakı "Təhlükə Əlamətləri" alətində tam siyahı var.')),
      ]),
    ];

// v4 artboard Preemie.dc.html: line icon + tint per item (the catalogue's emoji is the fallback).
const _pe = (Color(0xFFFFF1DE), Color(0xFF9A5A00));
const _sk = (V4.blueTint, V4.blueInk);
const _pk = (V4.pinkTint, V4.primaryText);
const _lv = (Color(0xFFEFE9FD), V4.lavInk);
const _mt = (Color(0xFFE6F5EA), V4.greenInk);
const Map<String, String> _ic = {
  'calc': 'M6 2h12a2 2 0 0 1 2 2v16a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2zM8 6h8M8 10h.01M12 10h.01M16 10h.01M8 14h.01M12 14h.01M16 14h.01',
  'trend': 'M22 7l-8.5 8.5-5-5L2 17M16 7h6v6',
  'syringe': 'M18 2l4 4M17 7l3-3M19 9L8.7 19.3a1 1 0 0 1-1.4 0l-2.6-2.6a1 1 0 0 1 0-1.4L15 5M9 11l4 4M5 19l-3 3M14 4l6 6',
  'clock': 'M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM12 7v5l3 2',
  'monitor': 'M3 4h18v12H3zM8 20h8M12 16v4M6 10h3l1.5-3 2 6 1.5-3H18',
  'hand': 'M18 11V6a2 2 0 0 0-4 0v5M14 10V4a2 2 0 0 0-4 0v6M10 10.5V6a2 2 0 0 0-4 0v8M18 8a2 2 0 1 1 4 0v6a8 8 0 0 1-8 8h-2c-2.8 0-4.5-.9-6-2.4l-3.6-3.6a2 2 0 0 1 2.8-2.8L7 15',
  'milk': 'M8 2h8M9 2v3l-2 3v12a2 2 0 0 0 2 2h6a2 2 0 0 0 2-2V8l-2-3V2M7 12h10',
  'heart': 'M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7z',
  'home': 'M3 10l9-7 9 7v10a2 2 0 0 1-2 2h-4v-7H9v7H5a2 2 0 0 1-2-2z',
  'shield': 'M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z',
  'thermo': 'M14 14.8V4a2 2 0 0 0-4 0v10.8a4 4 0 1 0 4 0z',
  'moon': 'M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9z',
  'help': 'M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM9.1 9a3 3 0 0 1 5.8 1c0 2-3 3-3 3M12 17h.01',
  'user': 'M12 4a4 4 0 1 1 0 8 4 4 0 0 1 0-8zM4 21a8 8 0 0 1 16 0',
  'refresh': 'M21 12a9 9 0 0 1-15.5 6.2L3 16M3 12a9 9 0 0 1 15.5-6.2L21 8M21 3v5h-5M3 21v-5h5',
  'plus': 'M12 5v14M5 12h14',
  'scale': 'M12 3v18M5 7h14M5 7l-3 7a4 4 0 0 0 6 0zM19 7l-3 7a4 4 0 0 0 6 0z',
  'drop': 'M12 22a7 7 0 0 0 7-7c0-2-1-3.9-3-5.5s-3.5-4-4-6.5c-.5 2.5-2 4.9-4 6.5C6 11.1 5 13 5 15a7 7 0 0 0 7 7z',
  'users': 'M9 4a4 4 0 1 1 0 8 4 4 0 0 1 0-8zM2 21a7 7 0 0 1 14 0M16 3.5a4 4 0 0 1 0 7.5M22 21a7 7 0 0 0-4-6.3',
  'ban': 'M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM5.6 5.6l12.8 12.8',
  'wind': 'M17.7 7.7A2.5 2.5 0 1 1 19.5 12H2M9.6 4.6A2 2 0 1 1 11 8H2M12.6 19.4A2 2 0 1 0 14 16H2',
};
const Map<String, (String, (Color, Color))> _itemIcons = {
  'c1': ('calc', _pe), 'c2': ('trend', _sk), 'c3': ('syringe', _pk), 'c4': ('clock', _lv),
  'n1': ('monitor', _sk), 'n2': ('hand', _pk), 'n3': ('help', _lv), 'n4': ('home', _mt), 'n5': ('heart', _lv),
  'k1': ('trend', _mt), 'k2': ('hand', _pk), 'k3': ('clock', _pe), 'k4': ('user', _sk),
  'f1': ('milk', _mt), 'f2': ('refresh', _sk), 'f3': ('plus', _pe), 'f4': ('scale', _lv),
  'i1': ('drop', _sk), 'i2': ('users', _pk), 'i3': ('ban', _pk), 'i4': ('shield', _mt), 'i5': ('syringe', _lv),
  'd1': ('wind', _pk), 'd2': ('thermo', _pk), 'd3': ('milk', _pe), 'd4': ('drop', _sk),
};

/// Short tab labels of the topics.
String _tabLabel(String id) => switch (id) {
      'corrected' => trInline('PreemieHubScreen.tsx', 'Korreksiya olunmuş yaş'),
      'nicu' => trInline('PreemieHubScreen.tsx', 'NICU bələdçisi'),
      'kangaroo' => trInline('PreemieHubScreen.tsx', 'Kenquru qayğısı'),
      'feeding' => trInline('PreemieHubScreen.tsx', 'Qidalanma'),
      'infection' => trInline('PreemieHubScreen.tsx', 'İnfeksiyadan qorunma'),
      _ => trInline('PreemieHubScreen.tsx', 'Nə vaxt həkimə?'),
    };

class PreemieHubScreen extends ConsumerStatefulWidget {
  const PreemieHubScreen({super.key, required this.onBack});
  final VoidCallback onBack;
  @override
  ConsumerState<PreemieHubScreen> createState() => _PreemieHubScreenState();
}

class _PreemieHubScreenState extends ConsumerState<PreemieHubScreen> {
  String? _openId;
  String _tab = 'corrected';

  Future<void> _toggle(String id) async {
    await ref.read(babyCareServicesProvider).hapticLight();
    if (mounted) setState(() => _openId = _openId == id ? null : id);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appLanguageProvider);
    final selected = ref.watch(childrenProvider).selectedChild;
    final age = selected == null ? null : getChildAge(selected);
    final isPremature = age?.isPremature ?? false;
    final sections = _sections();
    final section = sections.firstWhere((s) => s.id == _tab, orElse: () => sections.first);

    return V4ToolPage(children: [
      V4ToolTop(title: tr('preemie_hub_title', 'Preemie Bələdçisi'), eyebrow: tr('preemie_hub_eyebrow', 'Vaxtından əvvəl doğulanlar'), onBack: widget.onBack, gap: 12),
      // Intro: `radius 26; linear-gradient(150deg, #FFF, #EFE9FD); padding 16px 18px; gap 12`.
      V4Gap(
        top: 18,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: V4.linear(150, const [Color(0xFFFFFFFF), Color(0xFFEFE9FD)]),
            boxShadow: V4.cardShadow,
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const V4IconTile(
              svg: '<path d="M12 3a9 9 0 1 1 0 18 9 9 0 0 1 0-18zM9 10h.01M15 10h.01M10 15a3.5 3.5 0 0 0 4 0"/>',
              size: 40,
              radius: 14,
              tint: V4.white,
              ink: V4.lavInk,
              iconSize: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                tr('preemie_hub_generic_intro', 'Dünyada hər 10 körpədən ~1-i vaxtından əvvəl (37 həftədən tez) doğulur. Bu bələdçi NICU günlərindən evdəki ilk aylara qədər yol göstərir.'),
                style: V4.t(14, color: V4.body, height: 1.55),
              ),
            ),
          ]),
        ),
      ),
      // Topic tabs: 44px chips, horizontal scroll.
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: V4ChipRow(children: [
          for (final s in sections)
            V4Chip(
              key: ValueKey('preemie-tab-${s.id}'),
              label: _tabLabel(s.id),
              selected: s.id == _tab,
              onTap: () => setState(() {
                _tab = s.id;
                _openId = null;
              }),
            ),
        ]),
      ),
      // Topic lead.
      V4Gap(
        top: 18,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(header: true, child: Text(section.title, style: V4.t(19, weight: FontWeight.w600, ls: -0.01, height: 1.3))),
          if (section.intro != null) ...[
            const SizedBox(height: 6),
            Text(section.intro!, style: V4.t(14, color: V4.soft2, height: 1.55)),
          ],
        ]),
      ),
      if (_tab == 'corrected' && isPremature && age != null) V4Gap(top: 14, child: _status(selected!.name, age)),
      V4Gap(
        top: 14,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < section.items.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _Accordion(item: section.items[i], open: _openId == section.items[i].id, onToggle: () => unawaited(_toggle(section.items[i].id))),
          ],
        ]),
      ),
      V4Gap(child: SafetyStrip(signs: tr('safety_preemie_signs', 'Zəng edin: nəfəs çətinliyi, rəng dəyişməsi (göy/solğun), pis əmmə, hərarət və ya soyuqluq'))),
      V4Gap(
        top: 16,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 1), child: V4Svg('<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/>', size: 16, color: V4.soft2)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              tr('preemie_hub_disclaimer', 'Bu məlumatlar maarifləndirici xarakter daşıyır və həkim müayinəsini/məsləhətini əvəz etmir. Körpənizlə bağlı bütün qərarları pediatrınızla birlikdə verin.'),
              style: V4.t(12, color: V4.soft2, height: 1.5),
            ),
          ),
        ]),
      ),
    ]);
  }

  /// The selected premature child's corrected age, in the artboard's calculator card (real values, no stepper).
  Widget _status(String name, ChildAge age) {
    final weeksAtBirth = age.gestationalWeeksAtBirth;
    final extra = age.gestationalExtraDays ?? 0;
    Widget cell(String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: const Color(0xD9FFFFFF), borderRadius: BorderRadius.circular(18)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: V4.t(11, color: V4.soft, height: 1.3)),
              const SizedBox(height: 2),
              Text(value, style: V4.t(17, weight: FontWeight.w700, height: 1.3)),
            ]),
          ),
        );
    return Container(
      key: const ValueKey('preemie-status'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: V4.linear(150, const [Color(0xFFFFFFFF), Color(0xFFFFE7E1), Color(0xFFFBC4C9)], const [0, 0.6, 1]),
        boxShadow: V4.heroShadow,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          V4IconTile(svg: '<path d="${_ic['calc']}"/>', size: 36, radius: 12, tint: V4.white, ink: V4.primaryText, iconSize: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$name${weeksAtBirth != null ? ' · $weeksAtBirth${extra != 0 ? '+$extra' : ''} ${tr('preemie_weeks_born', 'həftəlik doğulub')}' : ''}',
              style: V4.t(15, weight: FontWeight.w600, height: 1.3),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          cell(trInline('PreemieHubScreen.tsx', 'Doğulduğu gündən'), age.displayText),
          if (weeksAtBirth != null && weeksAtBirth < 40) ...[
            const SizedBox(width: 8),
            cell(trInline('PreemieHubScreen.tsx', 'Neçə həftə tez'), '${40 - weeksAtBirth} ${trInline('PreemieHubScreen.tsx', 'həftə')}'),
          ],
        ]),
        const SizedBox(height: 14),
        Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('preemie_hub_status_corrected', 'Korreksiya olunmuş yaş'), style: V4.t(12, color: V4.soft, height: 1.3)),
                ]),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text('≈ ${age.correctedDisplayText}',
                    textAlign: TextAlign.end, style: V4.t(22, weight: FontWeight.w700, ls: -0.02, color: V4.primaryText, height: 1.2)),
              ),
            ]),
          ),
        ),
        if (age.correctionApplied) ...[
          const SizedBox(height: 10),
          Text(
            tr('preemie_hub_status_note', 'Böyümə qrafiki, inkişaf məzmunu və oyun tövsiyələri avtomatik korreksiya olunmuş yaşla işləyir.'),
            style: V4.t(11.5, color: V4.soft3, height: 1.45),
          ),
        ],
      ]),
    );
  }
}

class _Accordion extends StatelessWidget {
  const _Accordion({required this.item, required this.open, required this.onToggle});
  final _Item item;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final reduce = animationsDisabled(context);
    final icon = _itemIcons[item.id];
    final tint = icon?.$2 ?? (V4.coralTint, V4.primaryText);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Semantics(
          button: true,
          expanded: open,
          child: GestureDetector(
            key: ValueKey('preemie-item-${item.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 72),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: tint.$1, borderRadius: BorderRadius.circular(16)),
                    child: icon != null
                        ? V4Svg('<path d="${_ic[icon.$1]}"/>', size: 22, color: tint.$2)
                        : Text(item.emoji, style: const TextStyle(fontSize: 22, height: 1.2)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(item.title, style: V4.t(15, weight: FontWeight.w600, height: 1.3))),
                  const SizedBox(width: 12),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: reduce ? Duration.zero : const Duration(milliseconds: 300),
                    child: const V4Svg('<path d="M6 9l6 6 6-6"/>', size: 18, color: V4.soft),
                  ),
                ]),
              ),
            ),
          ),
        ),
        () {
          final body = open
              ? Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(72, 0, 18, 16),
                  child: Text(item.body, style: V4.t(14, color: V4.body, height: 1.55)),
                )
              : const SizedBox(width: double.infinity);
          return reduce ? body : AnimatedSize(duration: const Duration(milliseconds: 220), alignment: Alignment.topCenter, child: body);
        }(),
      ]),
    );
  }
}
