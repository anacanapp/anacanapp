// Ported from: the "Ailə maliyyəsi" v4 prototype (index.v4.html `MODS`, `GLOS`, `SEC`, `SECR`)
//
// The learning content: 6 modules, 16 lessons (cards: text, example, tips, table, myth and fact, checklist,
// calculator, quiz), the glossary and the card-safety self-check. Text is the prototype's, verbatim; `**...**` marks
// the prototype's bold parts. The prototype marks every lesson text as a sample that still needs partner and legal
// review, and the worked examples (30 ₼ a month, 1,200 ₼ in 24 months, 100 ₼ at 10 %, 12 × 50 ₼ vs 10 × 58 ₼, ...)
// are illustrative arithmetic, not real prices or bank rates.
//
// `placeholder` keeps the prototype's `{{NEEDED}}` official-source slots; they are not shown until a source link is
// filled in. `sponsorNote` is a sponsor placement note, shown only with the sponsor slots on.
import 'package:flutter/painting.dart' show Color;

import '../../../design/design.dart' show V4, V4Color;
import '../ff_copy.dart';

const Color _pinkInk = V4Color(0xFFB1275B, Color(0xFFFF9EC0));
const Color _tealTint = V4Color(0xFFE0F3F1, Color(0xFF1A3230));
const Color _tealInk = V4Color(0xFF1E6E66, Color(0xFF86D6CC));

class FfQuiz {
  const FfQuiz({required this.question, required this.answers, required this.correct, required this.explanation});
  final String question;
  final List<String> answers;
  final int correct;
  final String explanation;
}

/// One lesson card (`P[i]`).
class FfPage {
  const FfPage({
    required this.heading,
    this.text,
    this.story,
    this.example = false,
    this.tips,
    this.table,
    this.myth,
    this.fact,
    this.checklist,
    this.tool,
    this.quiz,
    this.placeholder,
    this.sponsorNote,
  });
  final String heading;
  final String? text;
  final String? story;

  /// The story is a worked example ("Nümunə") rather than a tip ("Bilmək faydalıdır").
  final bool example;
  final List<String>? tips;

  /// First row is the header.
  final List<List<String>>? table;
  final String? myth;
  final String? fact;
  final List<String>? checklist;

  /// A calculator id of `kFfCalcIds`.
  final String? tool;
  final FfQuiz? quiz;

  /// `{{NEEDED}}` slot of the prototype (official source link still to come); never shown while it is a placeholder.
  final String? placeholder;
  final String? sponsorNote;
}

class FfLesson {
  const FfLesson({required this.title, required this.minutes, required this.keyPoints, required this.pages});
  final String title;
  final int minutes;
  final List<String> keyPoints;
  final List<FfPage> pages;
}

class FfModule {
  const FfModule({required this.icon, required this.tint, required this.ink, required this.name, required this.description, required this.lessons});

  /// Icon name of `kFfIcons`.
  final String icon;
  final Color tint;
  final Color ink;
  final String name;
  final String description;
  final List<FfLesson> lessons;
}

/// `{{NEEDED}}` slots stay hidden until filled.
bool ffIsPlaceholder(String? s) => s == null || s.contains('{{NEEDED');

List<FfModule> ffModules() => [
  FfModule(
    icon: 'wallet', tint: V4.pinkTint, ink: _pinkInk,
    name: ffText('ff_m0_name', 'Analıq məzuniyyətində büdcə'),
    description: ffText('ff_m0_desc', 'Gəlir dəyişəndə ailə büdcəsini sakit qurmaq'),
    lessons: [
      FfLesson(
        title: ffText('ff_m0_l0_t', 'Gəlir dəyişəndə büdcə'),
        minutes: 4,
        keyPoints: [ffText('ff_m0_l0_k0', 'Büdcəni məzuniyyətdən əvvəl, sakit vaxtda qurun.'), ffText('ff_m0_l0_k1', 'Xərcləri üç qrupa bölün: mütləq, körpə üçün, gözləyə bilən.'), ffText('ff_m0_l0_k2', 'Qalan məbləğin bir hissəsini ehtiyat üçün ayırın.')],
        pages: [
          FfPage(heading: ffText('ff_m0_l0_p0_h', 'Gəlir dəyişir, plan da dəyişə bilər'), text: ffText('ff_m0_l0_p0_p', 'Məzuniyyət dövründə ailənin aylıq gəliri əvvəlkindən fərqli ola bilər. Büdcəni əvvəlcədən, sakit vaxtda qurmaq sonra qərarları asanlaşdırır.'), story: ffText('ff_m0_l0_p0_story', 'Ailə büdcəsi bir dəfə yazılıb qalan sənəd deyil. Hər ay 15 dəqiqə ayırıb onu yeniləmək kifayətdir.')),
          FfPage(heading: ffText('ff_m0_l0_p1_h', 'Xərcləri üç qrupa bölün'), tips: [ffText('ff_m0_l0_p1_tip0', '**Mütləq xərclər:** kirayə, kommunal, nəqliyyat, rabitə.'), ffText('ff_m0_l0_p1_tip1', '**Körpə üçün xərclər:** bez, qida, geyim, gigiyena.'), ffText('ff_m0_l0_p1_tip2', '**Gözləyə bilən xərclər:** böyük alışlar, təmir, səyahət.')]),
          FfPage(heading: ffText('ff_m0_l0_p2_h', 'Özünüz hesablayın'), tool: 'budget'),
          FfPage(heading: ffText('ff_m0_l0_p3_h', 'Özünüzü yoxlayın'), quiz: FfQuiz(question: ffText('ff_m0_l0_p3_q', 'Bu xərclərdən hansı “gözləyə bilən” qrupa aiddir?'), answers: [ffText('ff_m0_l0_p3_a0', 'Kommunal ödəniş'), ffText('ff_m0_l0_p3_a1', 'Yeni divan'), ffText('ff_m0_l0_p3_a2', 'Körpə bezi'), ffText('ff_m0_l0_p3_a3', 'Nəqliyyat')], correct: 1, explanation: ffText('ff_m0_l0_p3_e', 'Yeni mebel vacib ola bilər, amma alışı gəlir sabitləşənə qədər təxirə salmaq olar.'))),
          FfPage(heading: ffText('ff_m0_l0_p4_h', 'Rəsmi ödənişlər'), text: ffText('ff_m0_l0_p4_p', 'Analıq müavinətinin məbləği, şərtləri və müraciət qaydası barədə yalnız rəsmi mənbələrə baxın. Sosial şəbəkədəki rəqəmlər köhnə ola bilər.'), // [NEEDED] Rəsmi mənbə linki hüquqi yoxlamadan sonra əlavə olunacaq.
            placeholder: '{{NEEDED}} Rəsmi mənbə linki hüquqi yoxlamadan sonra əlavə olunacaq.'),
        ],
      ),
      FfLesson(
        title: ffText('ff_m0_l1_t', 'Körpə xərclərini planlamaq'),
        minutes: 5,
        keyPoints: [ffText('ff_m0_l1_k0', 'Birdəfəlik alışları aylıq xərclərdən ayrı planlayın.'), ffText('ff_m0_l1_k1', 'Hər şeyi əvvəlcədən almaq lazım deyil.'), ffText('ff_m0_l1_k2', 'Aylıq körpə xərclərini yazmaq sürprizləri azaldır.')],
        pages: [
          FfPage(heading: ffText('ff_m0_l1_p0_h', 'İki növ xərc var'), text: ffText('ff_m0_l1_p0_p', 'Körpə xərclərinin bir hissəsi birdəfəlikdir, bir hissəsi isə hər ay təkrarlanır. Onları ayrı planlamaq büdcəni daha aydın edir.'), table: [[ffText('ff_m0_l1_p0_tb0_0', 'Növ'), ffText('ff_m0_l1_p0_tb0_1', 'Nümunələr'), ffText('ff_m0_l1_p0_tb0_2', 'Necə planlamalı')], [ffText('ff_m0_l1_p0_tb1_0', 'Birdəfəlik'), ffText('ff_m0_l1_p0_tb1_1', 'Uşaq arabası, beşik, avtomobil oturacağı'), ffText('ff_m0_l1_p0_tb1_2', 'Yığım hədəfi qoyun')], [ffText('ff_m0_l1_p0_tb2_0', 'Aylıq'), ffText('ff_m0_l1_p0_tb2_1', 'Bez, gigiyena, qida, geyim'), ffText('ff_m0_l1_p0_tb2_2', 'Aylıq büdcəyə yazın')], [ffText('ff_m0_l1_p0_tb3_0', 'Arabir'), ffText('ff_m0_l1_p0_tb3_1', 'Böyüdükcə yeni geyim, oyuncaq'), ffText('ff_m0_l1_p0_tb3_2', 'Kiçik ehtiyat saxlayın')]]),
          FfPage(heading: ffText('ff_m0_l1_p1_h', 'Alış-verişdən əvvəl'), checklist: [ffText('ff_m0_l1_p1_ck0', 'Qohum və dostlardan ötürülə bilən əşyalar varmı?'), ffText('ff_m0_l1_p1_ck1', 'Hədiyyə siyahısı hazırlayıb yaxınlarla paylaşmısınızmı?'), ffText('ff_m0_l1_p1_ck2', 'Ölçüsü tez dəyişən geyimdən az alın.'), ffText('ff_m0_l1_p1_ck3', 'Böyük alışda ən azı iki satıcının qiymətini müqayisə edin.'), ffText('ff_m0_l1_p1_ck4', 'Qaytarma şərtlərini alışdan əvvəl öyrənin.')]),
          FfPage(heading: ffText('ff_m0_l1_p2_h', 'Mif və fakt'), myth: ffText('ff_m0_l1_p2_myth', 'Körpə doğulmazdan əvvəl hər şeyi almaq lazımdır.'), fact: ffText('ff_m0_l1_p2_fact', 'İlk həftələr üçün əsasları hazırlamaq kifayətdir. Qalan əşyaları ehtiyac yarananda almaq həm pula, həm yerə qənaət edir.')),
          FfPage(heading: ffText('ff_m0_l1_p3_h', 'Aylıq körpə xərcləriniz'), tool: 'baby'),
        ],
      ),
      FfLesson(
        title: ffText('ff_m0_l2_t', 'Kiçik ehtiyat fondu'),
        minutes: 4,
        keyPoints: [ffText('ff_m0_l2_k0', 'Ehtiyat fondu gözlənilməz xərclər üçündür.'), ffText('ff_m0_l2_k1', 'Kiçik, amma müntəzəm məbləğ ayırın.'), ffText('ff_m0_l2_k2', 'Fondu gündəlik kartdan ayrı saxlayın.')],
        pages: [
          FfPage(heading: ffText('ff_m0_l2_p0_h', 'Ehtiyat fondu nədir?'), text: ffText('ff_m0_l2_p0_p', 'Ehtiyat fondu gözlənilməz xərclər üçün ayrılmış puldur: məişət texnikasının xarab olması, gəlirin gecikməsi və ya təcili səfər. Bu pul ailəni borca girməkdən qoruyur.')),
          FfPage(heading: ffText('ff_m0_l2_p1_h', 'Kiçikdən başlamaq olar'), story: ffText('ff_m0_l2_p1_story', 'Fərz edək ki, ailə hər ay 30 ₼ ayırır. 12 aydan sonra ehtiyatda 360 ₼ olur. Bu, gözlənilməz kiçik xərci borcsuz ödəmək üçün kifayət edə bilər.'), example: true),
          FfPage(heading: ffText('ff_m0_l2_p2_h', 'Hədəfinizi hesablayın'), tool: 'emerg'),
          FfPage(heading: ffText('ff_m0_l2_p3_h', 'Harada saxlamalı?'), tips: [ffText('ff_m0_l2_p3_tip0', 'Gündəlik xərc kartından **ayrı** hesabda.'), ffText('ff_m0_l2_p3_tip1', 'Lazım olanda **tez çatıla bilən** yerdə.'), ffText('ff_m0_l2_p3_tip2', 'İstifadə etdinizsə, fondu yenidən **bərpa edin**.')]),
          FfPage(heading: ffText('ff_m0_l2_p4_h', 'Özünüzü yoxlayın'), quiz: FfQuiz(question: ffText('ff_m0_l2_p4_q', 'Ehtiyat fondundan hansı halda istifadə etmək məqsədəuyğundur?'), answers: [ffText('ff_m0_l2_p4_a0', 'Endirimdə olan yeni telefon üçün'), ffText('ff_m0_l2_p4_a1', 'Paltaryuyan maşın xarab olanda'), ffText('ff_m0_l2_p4_a2', 'Ad günü hədiyyəsi üçün')], correct: 1, explanation: ffText('ff_m0_l2_p4_e', 'Ehtiyat fondu planlaşdırılmamış, amma zəruri xərclər üçündür. Endirim və hədiyyə üçün ayrıca yığım etmək daha yaxşıdır.'))),
        ],
      ),
    ],
  ),
  FfModule(
    icon: 'piggy', tint: V4.greenTint, ink: V4.greenInk,
    name: ffText('ff_m1_name', 'Uşaq üçün yığım'),
    description: ffText('ff_m1_desc', 'Kiçik vərdişlə böyük hədəfə'),
    lessons: [
      FfLesson(
        title: ffText('ff_m1_l0_t', 'Kiçik, amma müntəzəm'),
        minutes: 3,
        keyPoints: [ffText('ff_m1_l0_k0', 'Məbləğ deyil, vərdiş önəmlidir.'), ffText('ff_m1_l0_k1', 'Maaş gələn gün ayırın.'), ffText('ff_m1_l0_k2', 'Yığımı ayrıca hesabda saxlayın.')],
        pages: [
          FfPage(heading: ffText('ff_m1_l0_p0_h', 'Məbləğ deyil, vərdiş önəmlidir'), text: ffText('ff_m1_l0_p0_p', 'Hər ay kiçik və eyni məbləğ ayırmaq, arabir böyük məbləğ ayırmaqdan daha asan davam etdirilir.')),
          FfPage(heading: ffText('ff_m1_l0_p1_h', 'Başlamaq üçün üç addım'), tips: [ffText('ff_m1_l0_p1_tip0', 'Hədəfi adlandırın: məsələn, bağça və ya təhsil.'), ffText('ff_m1_l0_p1_tip1', 'Maaş gələn gün ayırın, ayın sonunu gözləməyin.'), ffText('ff_m1_l0_p1_tip2', 'Yığımı gündəlik xərc hesabından ayrı saxlayın.')]),
          FfPage(heading: ffText('ff_m1_l0_p2_h', 'Mif və fakt'), myth: ffText('ff_m1_l0_p2_myth', 'Yığım etmək üçün böyük gəlir lazımdır.'), fact: ffText('ff_m1_l0_p2_fact', 'Yığım vərdişdir. Ayda kiçik məbləğlə başlamaq və gəlir artdıqca məbləği artırmaq olar.')),
          FfPage(heading: ffText('ff_m1_l0_p3_h', 'Hansı məhsul uyğundur?'), text: ffText('ff_m1_l0_p3_p', 'Əmanət və yığım məhsullarının şərtləri bankdan banka fərqlənir. Qərardan əvvəl faiz dərəcəsini, müddəti və vaxtından əvvəl çıxarma şərtlərini yazılı şəkildə soruşun və müqayisə edin.'), sponsorNote: ffText('ff_m1_l0_p3_ph', 'Tərəfdaşın məhsulu burada yalnız "Sponsorluq" etiketi ilə göstərilə bilər.')),
        ],
      ),
      FfLesson(
        title: ffText('ff_m1_l1_t', 'Hədəf qoymaq'),
        minutes: 4,
        keyPoints: [ffText('ff_m1_l1_k0', 'Yaxşı hədəf adlı, rəqəmli və tarixlidir.'), ffText('ff_m1_l1_k1', 'Aylıq məbləği hədəfdən geriyə hesablayın.'), ffText('ff_m1_l1_k2', 'Hədəfi ildə bir dəfə yeniləyin.')],
        pages: [
          FfPage(heading: ffText('ff_m1_l1_p0_h', 'Yaxşı hədəfin üç əlaməti'), tips: [ffText('ff_m1_l1_p0_tip0', '**Adı var:** “bağça üçün”, “məktəbə hazırlıq üçün”.'), ffText('ff_m1_l1_p0_tip1', '**Məbləği var:** təxmini də olsa, rəqəm yazın.'), ffText('ff_m1_l1_p0_tip2', '**Tarixi var:** nə vaxta qədər lazım olduğunu bilin.')]),
          FfPage(heading: ffText('ff_m1_l1_p1_h', 'Nümunə hədəf'), story: ffText('ff_m1_l1_p1_story', 'Ailə 24 ayda 1,200 ₼ yığmaq istəyir. Faizi nəzərə almasaq, bunun üçün ayda 50 ₼ ayırmaq lazımdır.'), example: true),
          FfPage(heading: ffText('ff_m1_l1_p2_h', 'Hədəfinizi hesablayın'), tool: 'goal'),
          FfPage(heading: ffText('ff_m1_l1_p3_h', 'Özünüzü yoxlayın'), quiz: FfQuiz(question: ffText('ff_m1_l1_p3_q', 'Hansı hədəf daha aydındır?'), answers: [ffText('ff_m1_l1_p3_a0', '“Bir az pul yığmaq istəyirəm”'), ffText('ff_m1_l1_p3_a1', '“2 ildə bağça üçün 1,200 ₼ yığmaq”'), ffText('ff_m1_l1_p3_a2', '“Gələcək üçün yığmaq”')], correct: 1, explanation: ffText('ff_m1_l1_p3_e', 'Adı, məbləği və tarixi olan hədəfi aylıq plana çevirmək asandır.'))),
        ],
      ),
      FfLesson(
        title: ffText('ff_m1_l2_t', 'Yığım necə böyüyür?'),
        minutes: 5,
        keyPoints: [ffText('ff_m1_l2_k0', 'Mürəkkəb faizdə gəlir də gəlir gətirir.'), ffText('ff_m1_l2_k1', 'Vaxt məbləğ qədər önəmlidir.'), ffText('ff_m1_l2_k2', 'Faiz dərəcəsini bankdan yazılı soruşun.')],
        pages: [
          FfPage(heading: ffText('ff_m1_l2_p0_h', 'Sadə və mürəkkəb faiz'), text: ffText('ff_m1_l2_p0_p', 'Sadə faizdə gəlir yalnız ilkin məbləğə hesablanır. Mürəkkəb faizdə isə qazanılan faiz də hesaba əlavə olunur və növbəti dövrdə o da gəlir gətirir.')),
          FfPage(heading: ffText('ff_m1_l2_p1_h', 'Hesablama nümunəsi'), story: ffText('ff_m1_l2_p1_story', 'Fərz edək, 100 ₼ illik 10% mürəkkəb faizlə qoyulub. 1-ci ildən sonra 110 ₼, 2-ci ildən sonra 121 ₼ olur. Bu, yalnız hesablama nümunəsidir, real bank dərəcəsi deyil.'), example: true),
          FfPage(heading: ffText('ff_m1_l2_p2_h', 'Öz rəqəmlərinizlə baxın'), tool: 'grow'),
          FfPage(heading: ffText('ff_m1_l2_p3_h', 'Özünüzü yoxlayın'), quiz: FfQuiz(question: ffText('ff_m1_l2_p3_q', 'Mürəkkəb faizdə nə baş verir?'), answers: [ffText('ff_m1_l2_p3_a0', 'Faiz yalnız ilk məbləğə hesablanır'), ffText('ff_m1_l2_p3_a1', 'Qazanılan faiz də yenidən gəlir gətirir'), ffText('ff_m1_l2_p3_a2', 'Məbləğ hər il dəyişmir')], correct: 1, explanation: ffText('ff_m1_l2_p3_e', 'Buna görə yığıma erkən başlamaq daha çox fayda verə bilər.'))),
          FfPage(heading: ffText('ff_m1_l2_p4_h', 'Qərardan əvvəl'), text: ffText('ff_m1_l2_p4_p', 'Hər bankın faiz dərəcəsi, vergi və çıxarma şərtləri fərqlidir. Rəqəmləri yalnız bankın rəsmi təklifindən götürün.'), // [NEEDED] Əmanətlərin sığortalanması barədə rəsmi mənbə linki.
            placeholder: '{{NEEDED}} Əmanətlərin sığortalanması barədə rəsmi mənbə linki.'),
        ],
      ),
    ],
  ),
  FfModule(
    icon: 'shield', tint: V4.blueTint, ink: V4.blueInk,
    name: ffText('ff_m2_name', 'Təhlükəsiz onlayn ödəniş'),
    description: ffText('ff_m2_desc', 'Kartı, kodları və pulu qorumaq'),
    lessons: [
      FfLesson(
        title: ffText('ff_m2_l0_t', 'Kartınızı qoruyun'),
        minutes: 4,
        keyPoints: [ffText('ff_m2_l0_k0', 'SMS kodu və kartın arxasındakı kod yalnız sizindir.'), ffText('ff_m2_l0_k1', 'Ödəmədən əvvəl saytın ünvanını yoxlayın.'), ffText('ff_m2_l0_k2', 'Şübhə varsa, kartı tətbiqdən bloklayın.')],
        pages: [
          FfPage(heading: ffText('ff_m2_l0_p0_h', 'Kodlar yalnız sizindir'), text: ffText('ff_m2_l0_p0_p', 'Bank əməkdaşı belə SMS kodunu və ya kartın arxasındakı kodu telefonla soruşmamalıdır. Belə zəng gəlsə, danışığı bitirin və bankın rəsmi nömrəsinə özünüz zəng edin.')),
          FfPage(heading: ffText('ff_m2_l0_p1_h', 'Ödəmədən əvvəl yoxlayın'), tips: [ffText('ff_m2_l0_p1_tip0', 'Saytın ünvanını diqqətlə oxuyun, hərf səhvlərinə baxın.'), ffText('ff_m2_l0_p1_tip1', '“Çox ucuz” təkliflərə və tələsdirən mesajlara ehtiyatla yanaşın.'), ffText('ff_m2_l0_p1_tip2', 'Kart əməliyyatları üçün bildirişləri açıq saxlayın.'), ffText('ff_m2_l0_p1_tip3', 'Onlayn alış üçün ayrıca limitli kartdan istifadəni düşünün.')]),
          FfPage(heading: ffText('ff_m2_l0_p2_h', 'Vərdişlərinizi yoxlayın'), tool: 'sec'),
          FfPage(heading: ffText('ff_m2_l0_p3_h', 'Şübhəli bir şey gördünüz?'), text: ffText('ff_m2_l0_p3_p', 'Kartı bankın tətbiqindən dərhal bloklayın və bankla rəsmi kanal üzrə əlaqə saxlayın. Nə qədər tez xəbər versəniz, bir o qədər yaxşıdır.')),
        ],
      ),
      FfLesson(
        title: ffText('ff_m2_l1_t', 'Sosial şəbəkədə alış-veriş'),
        minutes: 4,
        keyPoints: [ffText('ff_m2_l1_k0', 'Satıcı haqqında rəyləri əvvəlcədən oxuyun.'), ffText('ff_m2_l1_k1', 'Qaytarma şərtini yazılı alın.'), ffText('ff_m2_l1_k2', 'Ödənişi təsdiq edən sənədi saxlayın.')],
        pages: [
          FfPage(heading: ffText('ff_m2_l1_p0_h', 'Rahatdır, amma diqqət istəyir'), text: ffText('ff_m2_l1_p0_p', 'Ana-uşaq məhsullarını çox vaxt sosial şəbəkədəki kiçik mağazalardan alırıq. Bu rahatdır, amma ödənişdən əvvəl bir neçə şeyi yoxlamaq lazımdır.')),
          FfPage(heading: ffText('ff_m2_l1_p1_h', 'Ödəmədən əvvəl'), checklist: [ffText('ff_m2_l1_p1_ck0', 'Satıcının profilində real müştəri rəyləri varmı?'), ffText('ff_m2_l1_p1_ck1', 'Məhsulun real şəkli və ölçüsü göstərilibmi?'), ffText('ff_m2_l1_p1_ck2', 'Çatdırılma və qaytarma şərtləri yazılı verilibmi?'), ffText('ff_m2_l1_p1_ck3', 'Ödəniş üçün təhlükəsiz üsul təklif olunurmu?'), ffText('ff_m2_l1_p1_ck4', 'Ödənişi təsdiq edən qəbzi və ya ekran şəklini saxlayırsınızmı?')]),
          FfPage(heading: ffText('ff_m2_l1_p2_h', 'Özünüzü yoxlayın'), quiz: FfQuiz(question: ffText('ff_m2_l1_p2_q', 'Satıcı “yalnız bu gün, tam əvvəlcədən ödəniş” deyir və rəy yoxdur. Nə etməli?'), answers: [ffText('ff_m2_l1_p2_a0', 'Tez ödəmək, endirim qaçmasın'), ffText('ff_m2_l1_p2_a1', 'Tələsməmək, satıcını yoxlamaq və ya alışdan imtina etmək'), ffText('ff_m2_l1_p2_a2', 'Kart məlumatlarını mesajla göndərmək')], correct: 1, explanation: ffText('ff_m2_l1_p2_e', 'Tələsdirmə və rəysiz profil ehtiyatlı olmaq üçün səbəbdir. Kart məlumatlarını mesajla heç vaxt göndərməyin.'))),
        ],
      ),
      FfLesson(
        title: ffText('ff_m2_l2_t', 'Fırıldaq mesajlarını tanıyın'),
        minutes: 4,
        keyPoints: [ffText('ff_m2_l2_k0', 'Tələsdirən mesaj xəbərdarlıq əlamətidir.'), ffText('ff_m2_l2_k1', 'Mesajdakı linkə keçməyin.'), ffText('ff_m2_l2_k2', 'Bankın rəsmi tətbiqindən özünüz yoxlayın.')],
        pages: [
          FfPage(heading: ffText('ff_m2_l2_p0_h', 'Beş xəbərdarlıq əlaməti'), tips: [ffText('ff_m2_l2_p0_tip0', 'Sizi **tələsdirir**: “1 saat ərzində”.'), ffText('ff_m2_l2_p0_tip1', '**Uduş** və ya hədiyyə vəd edir.'), ffText('ff_m2_l2_p0_tip2', 'Naməlum **linkə** keçməyi istəyir.'), ffText('ff_m2_l2_p0_tip3', '**Kod**, şifrə və ya kart məlumatı soruşur.'), ffText('ff_m2_l2_p0_tip4', 'Yazı və ünvanda **səhvlər** var.')]),
          FfPage(heading: ffText('ff_m2_l2_p1_h', 'Mif və fakt'), myth: ffText('ff_m2_l2_p1_myth', 'Mesajda bankın adı varsa, deməli, rəsmidir.'), fact: ffText('ff_m2_l2_p1_fact', 'Fırıldaqçılar tanınmış adlardan istifadə edir. Mesajın doğru olub-olmadığını bankın rəsmi tətbiqindən və ya nömrəsindən yoxlayın.')),
          FfPage(heading: ffText('ff_m2_l2_p2_h', 'Özünüzü yoxlayın'), quiz: FfQuiz(question: ffText('ff_m2_l2_p2_q', '“Kartınız bloklanıb, linkə daxil olub məlumatları yeniləyin” SMS-i gəldi. Düzgün addım hansıdır?'), answers: [ffText('ff_m2_l2_p2_a0', 'Linkə keçib məlumatları yazmaq'), ffText('ff_m2_l2_p2_a1', 'Linkə keçməmək, bankın rəsmi tətbiqindən yoxlamaq'), ffText('ff_m2_l2_p2_a2', 'Mesaja cavab yazıb soruşmaq')], correct: 1, explanation: ffText('ff_m2_l2_p2_e', 'Linkə keçməyin və cavab yazmayın. Kartın vəziyyətini bankın rəsmi tətbiqindən özünüz yoxlayın.'))),
        ],
      ),
    ],
  ),
  FfModule(
    icon: 'store', tint: V4.amberTint, ink: V4.amberInk,
    name: ffText('ff_m3_name', 'Kiçik biznes üçün ödəniş qəbulu'),
    description: ffText('ff_m3_desc', 'Evdən iş quran analar üçün'),
    lessons: [
      FfLesson(
        title: ffText('ff_m3_l0_t', 'Ödəniş üsulları'),
        minutes: 4,
        keyPoints: [ffText('ff_m3_l0_k0', 'Müştəriyə bir neçə ödəniş yolu təklif edin.'), ffText('ff_m3_l0_k1', 'Hər üsulun öz rahatlığı və xərci var.'), ffText('ff_m3_l0_k2', 'Hər satışı qeyd edin.')],
        pages: [
          FfPage(heading: ffText('ff_m3_l0_p0_h', 'Evdən biznes edən analar üçün'), text: ffText('ff_m3_l0_p0_p', 'Əl işləri, şirniyyat və ya xidmət satırsınızsa, müştəriyə rahat ödəniş yolu təklif etmək satışı asanlaşdırır və etibar yaradır.')),
          FfPage(heading: ffText('ff_m3_l0_p1_h', 'Üsulları müqayisə edin'), table: [[ffText('ff_m3_l0_p1_tb0_0', 'Üsul'), ffText('ff_m3_l0_p1_tb0_1', 'Müştəri üçün'), ffText('ff_m3_l0_p1_tb0_2', 'Sizin üçün')], [ffText('ff_m3_l0_p1_tb1_0', 'Nağd'), ffText('ff_m3_l0_p1_tb1_1', 'Tanış və sadə'), ffText('ff_m3_l0_p1_tb1_2', 'Qeyd aparmaq çətindir')], [ffText('ff_m3_l0_p1_tb2_0', 'Kartdan karta'), ffText('ff_m3_l0_p1_tb2_1', 'Tez'), ffText('ff_m3_l0_p1_tb2_2', 'Hər köçürməni ayrıca yoxlamaq lazımdır')], [ffText('ff_m3_l0_p1_tb3_0', 'QR kod'), ffText('ff_m3_l0_p1_tb3_1', 'Telefonla rahat'), ffText('ff_m3_l0_p1_tb3_2', 'Qəbul xidmətinin şərtlərini öyrənin')], [ffText('ff_m3_l0_p1_tb4_0', 'Ödəniş linki'), ffText('ff_m3_l0_p1_tb4_1', 'Uzaqdan ödəyir'), ffText('ff_m3_l0_p1_tb4_2', 'Komissiyanı qiymətə daxil edin')]]),
          FfPage(heading: ffText('ff_m3_l0_p2_h', 'Özünüzü yoxlayın'), quiz: FfQuiz(question: ffText('ff_m3_l0_p2_q', 'Ödəniş linki ilə satış edəndə nəyi nəzərə almaq lazımdır?'), answers: [ffText('ff_m3_l0_p2_a0', 'Heç nəyi'), ffText('ff_m3_l0_p2_a1', 'Xidmətin komissiyasını qiymətə daxil etməyi'), ffText('ff_m3_l0_p2_a2', 'Yalnız nağd qəbul etməyi')], correct: 1, explanation: ffText('ff_m3_l0_p2_e', 'Komissiya kiçik görünsə də, qiymətə daxil edilməzsə mənfəətiniz azalır.'))),
          FfPage(heading: ffText('ff_m3_l0_p3_h', 'Qeydləri ayrı aparın'), text: ffText('ff_m3_l0_p3_p', 'Biznes gəlirini şəxsi xərclərdən ayrı izləmək hesabatı və planlamanı asanlaşdırır.'), // [NEEDED] Qeydiyyat və vergi tələbləri üçün rəsmi mənbə linki.
            placeholder: '{{NEEDED}} Qeydiyyat və vergi tələbləri üçün rəsmi mənbə linki.'),
        ],
      ),
      FfLesson(
        title: ffText('ff_m3_l1_t', 'Qiyməti düzgün qoymaq'),
        minutes: 5,
        keyPoints: [ffText('ff_m3_l1_k0', 'Qiymətə vaxtınızı da daxil edin.'), ffText('ff_m3_l1_k1', 'Qablaşdırma, çatdırılma və komissiyanı unutmayın.'), ffText('ff_m3_l1_k2', 'Mənfəəti faizlə planlayın.')],
        pages: [
          FfPage(heading: ffText('ff_m3_l1_p0_h', 'Vaxtınız da xərcdir'), text: ffText('ff_m3_l1_p0_p', 'Ev biznesində ən çox unudulan xərc öz vaxtınızdır. Bir tort üçün 4 saat işləyirsinizsə, bu saatların da dəyəri var.')),
          FfPage(heading: ffText('ff_m3_l1_p1_h', 'Qiymətin tərkibi'), tips: [ffText('ff_m3_l1_p1_tip0', '**Material:** un, parça, ip, qutu.'), ffText('ff_m3_l1_p1_tip1', '**Əmək:** sərf etdiyiniz saatlar.'), ffText('ff_m3_l1_p1_tip2', '**Əlavə xərclər:** qablaşdırma, çatdırılma.'), ffText('ff_m3_l1_p1_tip3', '**Ödəniş komissiyası:** onlayn ödəniş üçün.'), ffText('ff_m3_l1_p1_tip4', '**Mənfəət:** biznesin böyüməsi üçün.')]),
          FfPage(heading: ffText('ff_m3_l1_p2_h', 'Qiymət hesablayıcısı'), tool: 'price'),
          FfPage(heading: ffText('ff_m3_l1_p3_h', 'Özünüzü yoxlayın'), quiz: FfQuiz(question: ffText('ff_m3_l1_p3_q', 'Material 20 ₼, satış qiyməti 22 ₼. İşə 3 saat sərf olunub. Bu qiymət uyğundurmu?'), answers: [ffText('ff_m3_l1_p3_a0', 'Bəli, 2 ₼ qazanc var'), ffText('ff_m3_l1_p3_a1', 'Xeyr, əməyin dəyəri nəzərə alınmayıb'), ffText('ff_m3_l1_p3_a2', 'Fərqi yoxdur')], correct: 1, explanation: ffText('ff_m3_l1_p3_e', '3 saatlıq iş 2 ₼ ilə qiymətləndirilib. Əməyi, əlavə xərcləri və mənfəəti qiymətə daxil edin.'))),
        ],
      ),
      FfLesson(
        title: ffText('ff_m3_l2_t', 'Biznes və ailə pulunu ayırmaq'),
        minutes: 3,
        keyPoints: [ffText('ff_m3_l2_k0', 'Biznes üçün ayrıca kart və ya hesab açın.'), ffText('ff_m3_l2_k1', 'Hər satışı və xərci qeyd edin.'), ffText('ff_m3_l2_k2', 'Özünüzə sabit “maaş” təyin edin.')],
        pages: [
          FfPage(heading: ffText('ff_m3_l2_p0_h', 'Niyə ayırmalı?'), text: ffText('ff_m3_l2_p0_p', 'Pul eyni hesabda olanda biznesin həqiqətən qazanıb-qazanmadığını görmək çətinləşir. Ayrı hesab aydınlıq yaradır.')),
          FfPage(heading: ffText('ff_m3_l2_p1_h', 'Həftəlik qayda'), checklist: [ffText('ff_m3_l2_p1_ck0', 'Biznes gəlirləri ayrıca hesaba daxil olur.'), ffText('ff_m3_l2_p1_ck1', 'Hər satış və xərc cədvələ yazılır.'), ffText('ff_m3_l2_p1_ck2', 'Həftədə bir dəfə qalığı yoxlayıram.'), ffText('ff_m3_l2_p1_ck3', 'Özümə ayda sabit məbləğ köçürürəm.')]),
          FfPage(heading: ffText('ff_m3_l2_p2_h', 'Nümunə'), story: ffText('ff_m3_l2_p2_story', 'Leyla tort satır. Bütün satışlar ayrıca karta daxil olur, ayın sonunda o, özünə sabit məbləğ köçürür. Qalan pul materiala və yeni avadanlığa xərclənir.'), example: true),
        ],
      ),
    ],
  ),
  FfModule(
    icon: 'chat', tint: V4.lavTint, ink: V4.lavInk,
    name: ffText('ff_m4_name', 'Ailədə pul danışığı'),
    description: ffText('ff_m4_desc', 'Birlikdə qərar, sakit danışıq'),
    lessons: [
      FfLesson(
        title: ffText('ff_m4_l0_t', 'Ortaq büdcə danışığı'),
        minutes: 4,
        keyPoints: [ffText('ff_m4_l0_k0', 'Pul danışığı üçün sakit vaxt seçin.'), ffText('ff_m4_l0_k1', 'Rəqəmlərlə danışın, ittihamla yox.'), ffText('ff_m4_l0_k2', 'Ayda bir dəfə qısa “büdcə görüşü” keçirin.')],
        pages: [
          FfPage(heading: ffText('ff_m4_l0_p0_h', 'Pul haqqında danışmaq asan deyil'), text: ffText('ff_m4_l0_p0_p', 'Bir çox ailədə pul mövzusu gərginlik yaradır. Danışığı plana çevirmək onu daha sakit edir.')),
          FfPage(heading: ffText('ff_m4_l0_p1_h', 'Faydalı yanaşmalar'), tips: [ffText('ff_m4_l0_p1_tip0', 'Yorğun və tələsik olmadığınız vaxtı seçin.'), ffText('ff_m4_l0_p1_tip1', '“Sən” yox, “biz” deyin.'), ffText('ff_m4_l0_p1_tip2', 'Rəqəmlərə birlikdə baxın.'), ffText('ff_m4_l0_p1_tip3', 'Hər iki tərəf üçün şəxsi xərc payı ayırın.')]),
          FfPage(heading: ffText('ff_m4_l0_p2_h', 'Aylıq büdcə görüşü'), checklist: [ffText('ff_m4_l0_p2_ck0', 'Keçən ayın gəlir və xərclərinə baxdıq.'), ffText('ff_m4_l0_p2_ck1', 'Gələn ayın böyük xərclərini qeyd etdik.'), ffText('ff_m4_l0_p2_ck2', 'Yığım və ehtiyat fondunu yoxladıq.'), ffText('ff_m4_l0_p2_ck3', 'Hər birimiz üçün şəxsi xərc payını razılaşdırdıq.')]),
          FfPage(heading: ffText('ff_m4_l0_p3_h', 'Özünüzü yoxlayın'), quiz: FfQuiz(question: ffText('ff_m4_l0_p3_q', 'Büdcə danışığını hansı başlamaq daha yaxşıdır?'), answers: [ffText('ff_m4_l0_p3_a0', '“Sən çox pul xərcləyirsən”'), ffText('ff_m4_l0_p3_a1', '“Gəl, keçən aya birlikdə baxaq”'), ffText('ff_m4_l0_p3_a2', 'Danışmamaq')], correct: 1, explanation: ffText('ff_m4_l0_p3_e', 'Ortaq baxış danışığı mübahisədən plana çevirir.'))),
        ],
      ),
      FfLesson(
        title: ffText('ff_m4_l1_t', 'Uşağa pulu öyrətmək'),
        minutes: 4,
        keyPoints: [ffText('ff_m4_l1_k0', 'Pul vərdişləri erkən yaşda formalaşır.'), ffText('ff_m4_l1_k1', 'Üç qutu: xərclə, yığ, paylaş.'), ffText('ff_m4_l1_k2', 'Nümunə olmaq ən güclü dərsdir.')],
        pages: [
          FfPage(heading: ffText('ff_m4_l1_p0_h', 'Pul vərdişi erkən başlayır'), text: ffText('ff_m4_l1_p0_p', 'Uşaqlar pul haqqında ilk dərsləri valideynlərin davranışından alırlar. Mağazada seçim etmək, növbəni gözləmək, yığmaq kimi kiçik anlar da dərsdir.')),
          FfPage(heading: ffText('ff_m4_l1_p1_h', 'Yaşa uyğun addımlar'), table: [[ffText('ff_m4_l1_p1_tb0_0', 'Yaş'), ffText('ff_m4_l1_p1_tb0_1', 'Nə öyrənir'), ffText('ff_m4_l1_p1_tb0_2', 'Necə')], [ffText('ff_m4_l1_p1_tb1_0', 'Məktəbəqədər'), ffText('ff_m4_l1_p1_tb1_1', 'Pulun nə olduğunu'), ffText('ff_m4_l1_p1_tb1_2', 'Oyun mağazası, sikkələri saymaq')], [ffText('ff_m4_l1_p1_tb2_0', 'İbtidai sinif'), ffText('ff_m4_l1_p1_tb2_1', 'Seçim etməyi'), ffText('ff_m4_l1_p1_tb2_2', 'Kiçik cib pulu, hədəf üçün yığım')], [ffText('ff_m4_l1_p1_tb3_0', 'Yeniyetmə'), ffText('ff_m4_l1_p1_tb3_1', 'Planlamağı'), ffText('ff_m4_l1_p1_tb3_2', 'Aylıq məbləğ, öz xərclərini izləmək')]]),
          FfPage(heading: ffText('ff_m4_l1_p2_h', 'Üç qutu üsulu'), tips: [ffText('ff_m4_l1_p2_tip0', '**Xərclə:** indi istədiyi kiçik şeylər üçün.'), ffText('ff_m4_l1_p2_tip1', '**Yığ:** daha böyük arzu üçün.'), ffText('ff_m4_l1_p2_tip2', '**Paylaş:** hədiyyə və ya xeyriyyə üçün.')]),
        ],
      ),
    ],
  ),
  FfModule(
    icon: 'card', tint: _tealTint, ink: _tealInk,
    name: ffText('ff_m5_name', 'Taksit və kart: ağıllı istifadə'),
    description: ffText('ff_m5_desc', 'Ümumi məbləği görmək, borcu idarə etmək'),
    lessons: [
      FfLesson(
        title: ffText('ff_m5_l0_t', 'Taksiti anlamaq'),
        minutes: 4,
        keyPoints: [ffText('ff_m5_l0_k0', 'Aylıq ödənişə yox, ümumi məbləğə baxın.'), ffText('ff_m5_l0_k1', 'Komissiya və gecikmə cərimələrini soruşun.'), ffText('ff_m5_l0_k2', 'Bir neçə taksiti eyni anda izləyin.')],
        pages: [
          FfPage(heading: ffText('ff_m5_l0_p0_h', 'Aylıq rəqəm aldada bilər'), text: ffText('ff_m5_l0_p0_p', '“Ayda cəmi 40 ₼” cəlbedici səslənir. Amma qərar üçün əsas sual budur: sonda ümumilikdə nə qədər ödəyəcəksiniz?')),
          FfPage(heading: ffText('ff_m5_l0_p1_h', 'İmzadan əvvəl soruşun'), checklist: [ffText('ff_m5_l0_p1_ck0', 'Ümumi ödəniləcək məbləğ nə qədərdir?'), ffText('ff_m5_l0_p1_ck1', 'Komissiya və ya əlavə ödəniş varmı?'), ffText('ff_m5_l0_p1_ck2', 'Gecikmə olarsa, cərimə nə qədərdir?'), ffText('ff_m5_l0_p1_ck3', 'Vaxtından əvvəl bağlamaq mümkündürmü?')]),
          FfPage(heading: ffText('ff_m5_l0_p2_h', 'Taksiti hesablayın'), tool: 'inst'),
          FfPage(heading: ffText('ff_m5_l0_p3_h', 'Özünüzü yoxlayın'), quiz: FfQuiz(question: ffText('ff_m5_l0_p3_q', 'İki təklif: A, 12 ay × 50 ₼; B, 10 ay × 58 ₼. Hansında ümumi məbləğ azdır?'), answers: [ffText('ff_m5_l0_p3_a0', 'A: 600 ₼'), ffText('ff_m5_l0_p3_a1', 'B: 580 ₼'), ffText('ff_m5_l0_p3_a2', 'Eynidir')], correct: 1, explanation: ffText('ff_m5_l0_p3_e', 'A: 12 × 50 = 600 ₼. B: 10 × 58 = 580 ₼. Aylıq ödəniş az olsa da, ümumi məbləğ çox ola bilər.'))),
        ],
      ),
      FfLesson(
        title: ffText('ff_m5_l1_t', 'Kartı ağıllı istifadə'),
        minutes: 3,
        keyPoints: [ffText('ff_m5_l1_k0', 'Ödəniş tarixlərini təqvimə yazın.'), ffText('ff_m5_l1_k1', 'Limitin hamısını istifadə etmək məcburi deyil.'), ffText('ff_m5_l1_k2', 'Hər ay əməliyyatlara baxın.')],
        pages: [
          FfPage(heading: ffText('ff_m5_l1_p0_h', 'Kart alətdir'), text: ffText('ff_m5_l1_p0_p', 'Kart ödənişi rahat və izlənə biləndir. Onu planlı istifadə edəndə xərcləri görmək də asanlaşır.')),
          FfPage(heading: ffText('ff_m5_l1_p1_h', 'Üç vərdiş'), tips: [ffText('ff_m5_l1_p1_tip0', 'Ödəniş tarixlərini təqvimə və xatırlatmaya yazın.'), ffText('ff_m5_l1_p1_tip1', 'Hər ay əməliyyat tarixçəsinə 5 dəqiqə baxın.'), ffText('ff_m5_l1_p1_tip2', 'Abunəlikləri yoxlayın: istifadə etmədiklərinizi dayandırın.')]),
          FfPage(heading: ffText('ff_m5_l1_p2_h', 'Mif və fakt'), myth: ffText('ff_m5_l1_p2_myth', 'Kartın limiti nə qədərdirsə, o qədər xərcləmək olar.'), fact: ffText('ff_m5_l1_p2_fact', 'Limit bankın icazəsidir, büdcəniz deyil. Xərcləri ailə büdcəsinə görə planlayın.')),
        ],
      ),
    ],
  ),
];

/// `GLOS`: the glossary (term, plain-language definition).
List<(String, String)> ffGlossary() => [
  (ffText('ff_gl0_t', 'Büdcə'), ffText('ff_gl0_d', 'Gəlir və xərclərin müəyyən dövr üçün planı.')),
  (ffText('ff_gl1_t', 'Ehtiyat fondu'), ffText('ff_gl1_d', 'Gözlənilməz, amma zəruri xərclər üçün ayrılmış pul.')),
  (ffText('ff_gl2_t', 'Sadə faiz'), ffText('ff_gl2_d', 'Faizin yalnız ilkin məbləğə hesablanması.')),
  (ffText('ff_gl3_t', 'Mürəkkəb faiz'), ffText('ff_gl3_d', 'Qazanılan faizin də yenidən gəlir gətirməsi.')),
  (ffText('ff_gl4_t', 'İllik faiz dərəcəsi'), ffText('ff_gl4_d', 'Bir il üçün hesablanan faizin faizlə ifadəsi.')),
  (ffText('ff_gl5_t', 'Taksit'), ffText('ff_gl5_d', 'Alışın dəyərinin hissə-hissə ödənməsi.')),
  (ffText('ff_gl6_t', 'Komissiya'), ffText('ff_gl6_d', 'Xidmət üçün tutulan əlavə ödəniş.')),
  (ffText('ff_gl7_t', 'Kredit limiti'), ffText('ff_gl7_d', 'Bankın kartla istifadəyə icazə verdiyi maksimum məbləğ.')),
  (ffText('ff_gl8_t', 'CVV / CVC'), ffText('ff_gl8_d', 'Kartın arxasındakı üçrəqəmli təhlükəsizlik kodu. Heç kimlə paylaşılmır.')),
  (ffText('ff_gl9_t', 'Birdəfəlik kod'), ffText('ff_gl9_d', 'Əməliyyatı təsdiq etmək üçün SMS ilə gələn kod.')),
  (ffText('ff_gl10_t', 'Fişinq'), ffText('ff_gl10_d', 'Saxta mesaj və ya saytla şəxsi məlumat əldə etmə cəhdi.')),
  (ffText('ff_gl11_t', 'Keşbek'), ffText('ff_gl11_d', 'Alışın bir hissəsinin geri qaytarılması.')),
  (ffText('ff_gl12_t', 'Qəbz'), ffText('ff_gl12_d', 'Ödənişi təsdiq edən sənəd.')),
  (ffText('ff_gl13_t', 'Mənfəət'), ffText('ff_gl13_d', 'Gəlirdən bütün xərclər çıxıldıqdan sonra qalan məbləğ.')),
];

/// `SEC`: the card-safety self-check statements.
List<String> ffSecurityQuestions() => [
  ffText('ff_sec0', 'Kart kodlarını heç kimlə paylaşmıram.'),
  ffText('ff_sec1', 'Kart əməliyyatları üçün bildirişlər açıqdır.'),
  ffText('ff_sec2', 'Ödəmədən əvvəl saytın ünvanını yoxlayıram.'),
  ffText('ff_sec3', 'Mesajlardakı naməlum linklərə keçmirəm.'),
  ffText('ff_sec4', 'Bank tətbiqinə girişdə əlavə qoruma istifadə edirəm.'),
  ffText('ff_sec5', 'Onlayn alış üçün limit təyin etmişəm.'),
  ffText('ff_sec6', 'Ayda bir dəfə əməliyyatlara baxıram.'),
  ffText('ff_sec7', 'Kartı tez bloklamağın yolunu bilirəm.'),
];

/// `SECR`: the next step for each statement answered "Xeyr".
List<String> ffSecurityAdvice() => [
  ffText('ff_secr0', 'Kodları heç kimə deməyin, bank əməkdaşına da.'),
  ffText('ff_secr1', 'Bank tətbiqində əməliyyat bildirişlərini açın.'),
  ffText('ff_secr2', 'Ödəmədən əvvəl ünvanı hərf-hərf yoxlayın.'),
  ffText('ff_secr3', 'Naməlum linklərə keçməyin, bankı özünüz yoxlayın.'),
  ffText('ff_secr4', 'Bank tətbiqində əlavə girişi qorumanı aktiv edin.'),
  ffText('ff_secr5', 'Onlayn alışlar üçün kartda limit təyin edin.'),
  ffText('ff_secr6', 'Ayda bir dəfə əməliyyat tarixçəsinə baxın.'),
  ffText('ff_secr7', 'Kartı tətbiqdən necə bloklamağı indi öyrənin.'),
];
