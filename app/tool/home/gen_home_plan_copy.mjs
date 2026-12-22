// Flutter-only copy of the home "Bu günün planı" card and the pregnancy milestones of the bump "Qarşıda" list
// (Node 22) → app/assets/i18n/<lang>.json under @copy.home.plan.* (app/tool/i18n/copy_tables.mjs). Dart side:
// app/lib/features/home/plan/home_plan_copy.dart (CopyTable('home.plan'), Azerbaijani defaults inline).
// Languages without an entry fall back to English, then to the Azerbaijani default in the Dart call.
//
//   node app/tool/home/gen_home_plan_copy.mjs [--check]
//
// [VERIFY] en and ru are not native-reviewed yet. The ms_* (milestone) texts are medical schedule items that the
// Anacan medical board has NOT reviewed for Azerbaijan: they stay behind the remote config flag
// `pregnancy_milestones_enabled` (default false). The az texts must match kPregnancyMilestones in
// app/lib/features/home/bump/pregnancy_milestones.dart (test/features/home/plan/home_plan_copy_test.dart checks it).
import { emitCopySections, tableEntries } from '../i18n/copy_tables.mjs';

const SECTION = 'home.plan';

const COPY = {
  az: {
    plan_title: 'Bu günün planı',
    plan_left: '{n} addım qalıb',
    plan_all_done: 'Hamısı tamamlandı. Əla gün!',
    plan_vitamins: 'Vitaminləri qəbul et',
    plan_vitamins_sub: '{taken}/{total} qəbul edildi',
    plan_water: 'Su iç',
    plan_water_sub: '{count}/{goal} stəkan',
    plan_kicks: 'Təpikləri say',
    plan_tummy: 'Qarın üstə oyun vaxtı',
    plan_tummy_sub: 'Yalnız körpə oyaq və nəzarət altında olanda',
    plan_walk: 'Gəzinti',
    plan_walk_baby: 'Körpə ilə gəzinti',
    plan_walk_sub: 'Özünüzü yaxşı hiss edirsinizsə',
    plan_mood: 'Əhvalını qeyd et',
    cheer_title: 'Möhtəşəm!',
    cheer_body: 'Bu günün planını tam tamamladınız.',
    cheer_close: 'Davam et',
    upcoming_title: 'Qarşıda',
    // [VERIFY] medical board review required before enabling (ms_glucose, ms_rh, ms_tdap, ms_us3).
    ms_glucose_title: 'Qlükoza testi',
    ms_glucose_sub: 'Gestasion diabet skrininqi, adətən 24–28-ci həftə. Həkiminizlə dəqiqləşdirin.',
    ms_rh_title: 'Rh faktoru və anemiya analizi',
    ms_rh_sub: 'Üçüncü trimestrin başlanğıcı. Lazım olub-olmadığını həkiminizlə dəqiqləşdirin.',
    ms_tdap_title: 'Tdap peyvəndi',
    ms_tdap_sub: 'Göy öskürəyə qarşı, adətən 27–36-cı həftə. Həkiminizlə dəqiqləşdirin.',
    ms_us3_title: 'III trimestr USM',
    ms_us3_sub: 'Körpənin vəziyyəti və çəkisi. Vaxtını həkiminizlə dəqiqləşdirin.',
    ms_bag_title: 'Çanta hazır olsun',
    ms_bag_sub: 'Xəstəxana çantasını yoxlayın',
    ms_due_title: 'Təxmini doğuş tarixi',
    ms_due_sub: 'Bu, təxmini tarixdir. Planınızı həkiminizlə dəqiqləşdirin.',
  },
  en: {
    plan_title: "Today's plan",
    plan_left: '{n} steps left',
    plan_all_done: 'All done. Great day!',
    plan_vitamins: 'Take your vitamins',
    plan_vitamins_sub: '{taken}/{total} taken',
    plan_water: 'Drink water',
    plan_water_sub: '{count}/{goal} glasses',
    plan_kicks: 'Count the kicks',
    plan_tummy: 'Tummy time',
    plan_tummy_sub: 'Only while your baby is awake and watched',
    plan_walk: 'A walk',
    plan_walk_baby: 'A walk with your baby',
    plan_walk_sub: 'If you feel well',
    plan_mood: 'Log your mood',
    cheer_title: 'Amazing!',
    cheer_body: "You finished today's plan.",
    cheer_close: 'Continue',
    upcoming_title: 'Coming up',
    ms_glucose_title: 'Glucose test',
    ms_glucose_sub: 'Gestational diabetes screening, usually weeks 24 to 28. Check with your doctor.',
    ms_rh_title: 'Rh factor and anaemia test',
    ms_rh_sub: 'Start of the third trimester. Ask your doctor whether you need it.',
    ms_tdap_title: 'Tdap vaccine',
    ms_tdap_sub: 'Against whooping cough, usually weeks 27 to 36. Check with your doctor.',
    ms_us3_title: 'Third-trimester ultrasound',
    ms_us3_sub: "Baby's position and weight. Check the timing with your doctor.",
    ms_bag_title: 'Have your bag ready',
    ms_bag_sub: 'Check your hospital bag',
    ms_due_title: 'Estimated due date',
    ms_due_sub: 'This is an estimate. Plan the details with your doctor.',
  },
  ru: {
    plan_title: 'План на сегодня',
    plan_left: 'Осталось шагов: {n}',
    plan_all_done: 'Всё выполнено. Отличный день!',
    plan_vitamins: 'Примите витамины',
    plan_vitamins_sub: 'Принято: {taken}/{total}',
    plan_water: 'Пейте воду',
    plan_water_sub: '{count}/{goal} стаканов',
    plan_kicks: 'Посчитайте шевеления',
    plan_tummy: 'Время на животике',
    plan_tummy_sub: 'Только когда малыш не спит и под присмотром',
    plan_walk: 'Прогулка',
    plan_walk_baby: 'Прогулка с малышом',
    plan_walk_sub: 'Если вы хорошо себя чувствуете',
    plan_mood: 'Отметьте настроение',
    cheer_title: 'Потрясающе!',
    cheer_body: 'Вы полностью выполнили план на сегодня.',
    cheer_close: 'Продолжить',
    upcoming_title: 'Впереди',
    ms_glucose_title: 'Глюкозотолерантный тест',
    ms_glucose_sub: 'Скрининг гестационного диабета, обычно 24–28 недели. Уточните у врача.',
    ms_rh_title: 'Анализ на резус-фактор и анемию',
    ms_rh_sub: 'Начало третьего триместра. Уточните у врача, нужен ли он вам.',
    ms_tdap_title: 'Прививка Tdap',
    ms_tdap_sub: 'От коклюша, обычно 27–36 недели. Уточните у врача.',
    ms_us3_title: 'УЗИ в III триместре',
    ms_us3_sub: 'Положение и вес малыша. Сроки уточните у врача.',
    ms_bag_title: 'Подготовьте сумку',
    ms_bag_sub: 'Проверьте сумку в роддом',
    ms_due_title: 'Предполагаемая дата родов',
    ms_due_sub: 'Это примерная дата. Уточните план с врачом.',
  },
};

for (const [lang, table] of Object.entries(COPY)) {
  for (const key of Object.keys(COPY.az)) if (!(key in table)) throw new Error(`HOME_PLAN_COPY_MISSING ${lang}:${key}`);
  for (const key of Object.keys(table)) if (!(key in COPY.az)) throw new Error(`HOME_PLAN_COPY_EXTRA ${lang}:${key}`);
  if (lang === 'en') for (const [key, text] of Object.entries(table)) if (text.includes('\u2014')) throw new Error(`HOME_PLAN_COPY_EM_DASH en:${key}`);
}

emitCopySections('gen_home_plan_copy', [SECTION], Object.fromEntries(Object.entries(COPY).map(([lang, table]) => [lang, tableEntries(SECTION, table)])));
