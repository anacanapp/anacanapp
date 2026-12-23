import type { BusinessLanguage } from './routes';

/** Copy of the business page (/az/biznes/, /ru/biznes/, /en/business/). Kept out of the 21-language website copy files
 * because the page exists in these three languages only. Azerbaijani avoids loan words ("analıq məzuniyyəti", not "dekret").
 * No em dashes in English. Prices: the basic package start price comes from the B2B pricing model (₼1.5 per employee per
 * month, at least 50 places); every other price is given on request. */
export type StageKind = 'cycle' | 'pregnancy' | 'motherhood' | 'partner';
export interface BusinessCopy {
  eyebrow: string; title: string; titleEm: string; lead: string; ctaOffer: string; ctaHow: string; heroAlt: string; floatTitle: string; floatText: string;
  trustLabel: string; trust: [string, string][];
  stagesEyebrow: string; stagesTitle: string; stagesLead: string; more: string;
  stages: { kind: StageKind; img: string; title: string; text: string }[];
  reasonsEyebrow: string; reasonsTitle: string; returnAlt: string; reasons: [string, string][];
  appEyebrow: string; appTitle: string; appLead: string; appNote: string; screens: { img: string; title: string; alt: string }[];
  stepsEyebrow: string; stepsTitle: string; stepsLead: string; steps: [string, string][];
  reportEyebrow: string; reportTitle: string; reportLead: string; reportPoints: string[]; sample: string; sampleNote: string;
  sampleCompany: string; sampleKpis: [string, string][]; sampleMonths: string; sampleStages: string; sampleStageRows: [string, string][]; sampleHidden: string; panelLink: string;
  privacyTitle: string; privacyText: string; privacyPoints: string[]; privacyLink: string; privacyAlt: string;
  medicalEyebrow: string; medicalTitle: string; medicalText: string; medicalPoints: string[]; medicalLink: string;
  packagesEyebrow: string; packagesTitle: string; packagesLead: string; recommended: string; onRequest: string;
  packages: { name: string; who: string; highlight?: boolean; price?: string; priceNote?: string; items: string[] }[];
  pdfTitle: string; pdfText: string; pdfButton: string;
  formEyebrow: string; formTitle: string; formLead: string; formPoints: string[]; direct: string;
  fCompany: string; fSize: string; fChoose: string; fName: string; fRole: string; fEmail: string; fPhone: string; fMessage: string;
  fMeeting: string; fTime: string; fTimePlaceholder: string; fSubmit: string; fSending: string; fConsent: string;
  sent: string; rateLimited: string; fallback: string; sizes: [string, string][]; mailSubject: string;
  faqEyebrow: string; faqTitle: string; faq: [string, string][];
  askTitle: string; askText: string; askCta: string;
}

const AZ: BusinessCopy = {
  eyebrow: 'Anacan iş yerində', title: 'Analıq yolunda ', titleEm: 'işçilərinizin yanında olun.',
  lead: 'Anacan Premium-u işçilərinizə sosial paketin bir hissəsi kimi təqdim edin. Menstrual dövr, hamiləlik, analıq məzuniyyəti və körpənin ilk ili üçün Azərbaycan dilində etibarlı köməkçi. Xərci şirkət ödəyir, sağlamlıq məlumatları isə yalnız işçinin özündə qalır.',
  ctaOffer: 'Təklif alın', ctaHow: 'Necə işləyir', heroAlt: 'Ofisdə telefonuna baxan hamilə qadın', floatTitle: 'Tam məxfilik', floatText: 'Şirkət heç bir sağlamlıq məlumatı görmür',
  trustLabel: 'Əsas üstünlüklər',
  trust: [['İşçi üçün ödənişsiz', 'Xərci şirkət qarşılayır'], ['Məxfi', 'Hesabatlarda yalnız ümumi say'], ['Ana dilində', 'Azərbaycan dilində məzmun']],
  stagesEyebrow: 'Kimə kömək edir', stagesTitle: 'Hər həyat mərhələsi üçün bir tətbiq', stagesLead: 'Bir işçi ailə qurmağı planlaşdırır, digəri analıq məzuniyyətindən qayıdır. Anacan hər ikisinin yanındadır.', more: 'Ətraflı',
  stages: [
    { kind: 'cycle', img: 'stage-cycle', title: 'Ailə planlaması', text: 'Menstrual dövr təqvimi, ovulyasiya günləri və sağlamlıq qeydləri bir yerdə.' },
    { kind: 'pregnancy', img: 'stage-pregnancy', title: 'Hamiləlik', text: 'Həftəbəhəftə inkişaf, həkim müayinələri, analizlər və doğuşa hazırlıq.' },
    { kind: 'motherhood', img: 'stage-maternity', title: 'Analıq məzuniyyəti və ilk il', text: 'Qidalanma, yuxu, peyvənd təqvimi və körpənin inkişaf mərhələləri.' },
    { kind: 'partner', img: 'stage-father', title: 'Atalar', text: 'Ata da tətbiqə qoşulur, hər mərhələdə həyat yoldaşının yanında olur.' },
  ],
  reasonsEyebrow: 'İnsan resursları üçün', reasonsTitle: 'Niyə şirkətlər Anacan-ı seçir', returnAlt: 'Analıq məzuniyyətindən sonra işə qayıdan ana iş yoldaşı ilə görüşür',
  reasons: [
    ['Analıq məzuniyyətindən sonra rahat qayıdış', 'Hamiləlik və körpənin ilk ili işçinin ən çox sualla üzləşdiyi dövrdür. Etibarlı məlumat və gündəlik köməkçi bu keçidi xeyli asanlaşdırır.'],
    ['Ailəyə dost işəgötürən nüfuzu', 'Analığa real dəstək yeni əməkdaş cəlb etməkdə və komandanı qorumaqda fərq yaradır. Bunu sözlə deyil, işlə göstərin.'],
    ['İnsan resursları şöbəsinə əlavə yük yoxdur', 'Kodları və paneli biz təqdim edirik, işçilər özləri qoşulur. Heç bir sistem quraşdırılması tələb olunmur.'],
    ['Yerli dil, yerli həyat', 'Anacan Bakıda yaradılıb. Məzmun Azərbaycan dilində, yerli səhiyyə qaydaları və ailə ənənələri nəzərə alınaraq hazırlanır.'],
  ],
  appEyebrow: 'Tətbiqin içi', appTitle: 'İşçiniz nə alır', appLead: 'Bunlar tətbiqin real ekranlarıdır. Premium bütün imkanları açır.', appNote: 'Ekranlarda nümunə məlumatlar göstərilib.',
  screens: [
    { img: 'app-cycle', title: 'Menstrual dövr təqvimi', alt: 'Anacan tətbiqində menstrual dövr təqvimi ekranı' },
    { img: 'app-pregnancy', title: 'Hamiləlik həftəbəhəftə', alt: 'Anacan tətbiqində 19-cu hamiləlik həftəsi ekranı' },
    { img: 'app-partner', title: 'Atalar üçün tərəfdaş rejimi', alt: 'Anacan tətbiqində ata üçün tərəfdaş ekranı' },
    { img: 'app-ai', title: 'Anacan.AI köməkçisi', alt: 'Anacan.AI köməkçisi ilə söhbət ekranı' },
  ],
  stepsEyebrow: 'Proses', stepsTitle: 'Necə işləyir', stepsLead: 'Başlamaq üçün bir görüş kifayətdir.',
  steps: [
    ['Tanışlıq görüşü', 'Komandanızın ölçüsünü, ehtiyaclarını və büdcənizi öyrənirik, sizə uyğun təklif hazırlayırıq.'],
    ['Kod və iş e-poçtu', 'Şirkətinizə xüsusi kod və QR kod verilir. İstəsəniz, şirkət e-poçtu olan işçilər kodsuz, iş e-poçtunu təsdiqləməklə qoşulur.'],
    ['İşçilər qoşulur', 'İşçi tətbiqi yükləyir, Profil › Şirkət proqramı bölməsində kodu və ya iş e-poçtunu daxil edir və Premium dərhal açılır. Qoşulmaq könüllüdür.'],
    ['İnsan resursları paneli', 'Siz qoşulma sayını, kodları və anonim hesabatı öz panelinizdə görürsünüz. Ad və sağlamlıq qeydləri paylaşılmır.'],
  ],
  reportEyebrow: 'Hesabat', reportTitle: 'Nəticəni rəqəmlərlə görün, işçini yox',
  reportLead: 'İnsan resursları paneli proqramın necə işlədiyini göstərir, lakin heç kimin şəxsi məlumatını açmır.',
  reportPoints: ['Neçə işçi qoşulub və yerlərin neçə faizi istifadə olunur', 'Aylar üzrə qoşulma', 'Həyat mərhələsi üzrə anonim bölgü: 10 nəfərdən az qrup göstərilmir', 'Rəqəmlər faylı (CSV) və sosial məsuliyyət (ESG) hesabatı üçün hazır PDF'],
  sample: 'Nümunə', sampleNote: 'Bu, panelin görünüşünü göstərən nümunədir. Rəqəmlər real şirkətə aid deyil.',
  sampleCompany: 'Şirkətiniz', sampleKpis: [['86 / 120', 'qoşulan işçi / yer'], ['72%', 'yerlərin istifadəsi']],
  sampleMonths: 'Aylar üzrə qoşulma', sampleStages: 'Anonim mərhələ bölgüsü',
  sampleStageRows: [['Tsikl və ailə planlaması', '38'], ['Hamiləlik', '14'], ['Körpəli analar', '21'], ['Atalar və həyat yoldaşları', '13']],
  sampleHidden: '10-dan az olan qruplar gizlədilir', panelLink: 'Panelə daxil ol',
  privacyTitle: 'Sağlamlıq məlumatı işçiyə məxsusdur, şirkətə deyil.',
  privacyText: 'Xərci siz ödəyirsiniz, lakin işçinin menstrual dövr, hamiləlik və ya körpə ilə bağlı qeydlərini heç kim, o cümlədən işəgötürən görmür.',
  privacyPoints: ['Hesabatlarda ad yoxdur, yalnız ümumi saylar', 'İş e-poçtu açıq saxlanmır', 'Məlumatlar heç vaxt satılmır və reklam üçün istifadə olunmur'],
  privacyLink: 'Məxfilik siyasəti', privacyAlt: 'Telefonu əlində tutan qadın',
  medicalEyebrow: 'Etibarlı məzmun', medicalTitle: 'Məlumatlar mənbəyə əsaslanır',
  medicalText: 'Anacan məqalələri beynəlxalq tibbi mənbələr əsasında hazırlanır və mütəmadi yenilənir. Tətbiq diaqnoz qoymur və müalicə təyin etmir.',
  medicalPoints: ['Mənbələr: ÜST, UNICEF, ACOG, NHS, CDC', 'Təcili əlamətlərdə həmişə həkimə və ya 103 nömrəsinə yönləndirir', 'Tibbi məzmun heç vaxt reklam və ya sponsor məzmunu deyil'],
  medicalLink: 'Redaksiya və mənbələrimiz',
  packagesEyebrow: 'Paketlər', packagesTitle: 'Komandanıza uyğun seçim', packagesLead: 'Yekun qiymət işçi sayına, paketə və müddətə görə hazırlanır.',
  recommended: 'Tövsiyə edilən', onRequest: 'Qiymət sorğu əsasında',
  packages: [
    { name: 'Əsas', who: 'Kiçik və orta komandalar', price: 'Bir işçi üçün ayda 1,5 ₼-dan', priceNote: 'ən azı 50 yer',
      items: ['Seçdiyiniz sayda işçi üçün Anacan Premium', 'Şirkətə xüsusi kod, QR kod və iş e-poçtu ilə qoşulma', 'İnsan resursları paneli və anonim hesabat'] },
    { name: 'Ailəyə dost iş yeri', who: 'Sosial paketi olan şirkətlər', highlight: true,
      items: ['Əsas paketin bütün imkanları', 'Sosial məsuliyyət (ESG) hesabatı üçün hazır PDF', 'İşçilər üçün onlayn tanışlıq görüşü', 'Daxili elanlar üçün hazır mətnlər və şəkillər'] },
    { name: 'Xüsusi əməkdaşlıq', who: 'Böyük şirkətlər, sığorta və klinikalar', items: ['Müştəri və ya üzv bazanız üçün proqram', 'Şirkətinizin adı ilə birgə təqdimat', 'Şərtlər sizinlə birlikdə müəyyən edilir'] },
  ],
  pdfTitle: 'Rəhbərliyə təqdim etmək üçün', pdfText: 'Proqramın qısa təsviri bir səhifədə.', pdfButton: 'Təqdimatı yüklə (PDF)',
  formEyebrow: 'Əlaqə', formTitle: 'Şirkətiniz üçün təklif alın', formLead: 'Formu doldurun. 2 iş günü ərzində sizə fərdi təklif göndərəcək və ya qısa görüş təyin edəcəyik.',
  formPoints: ['Öhdəliksiz ilkin görüş', 'Komandanıza uyğun fərdi qiymət', 'Başlamaq üçün texniki iş tələb olunmur'], direct: 'Birbaşa yazın:',
  fCompany: 'Şirkətin adı', fSize: 'İşçi sayı', fChoose: 'Seçin', fName: 'Ad, soyad', fRole: 'Vəzifə', fEmail: 'İş e-poçtu', fPhone: 'Telefon', fMessage: 'Qeyd (istəyə bağlı)',
  fMeeting: 'Görüş təyin etmək istəyirəm', fTime: 'Sizə uyğun vaxt', fTimePlaceholder: 'Məsələn: çərşənbə axşamı, 11:00-dan sonra', fSubmit: 'Təklif alın', fSending: 'Göndərilir…',
  fConsent: 'Göndərməklə məlumatlarınızın yalnız bu müraciətə cavab üçün istifadəsinə razılıq verirsiniz.',
  sent: 'Təşəkkür edirik! Müraciətiniz bizə çatdı. Tezliklə sizinlə əlaqə saxlayacağıq.', rateLimited: 'Çox sayda müraciət göndərildi. Bir az sonra yenidən yoxlayın və ya bizə birbaşa yazın.',
  fallback: 'Forma göndərilmədi, ona görə e-poçt proqramınızı hazır məktubla açdıq. Məktubu göndərin.',
  sizes: [['1–49', '1–49'], ['50–249', '50–249'], ['250–999', '250–999'], ['1000+', '1000 və daha çox']], mailSubject: 'Korporativ təklif',
  askTitle: 'İşçisiniz və şirkətinizdə Anacan istəyirsiniz?', askText: 'Hazır məktubu götürün və ya şirkətinizin adını bizə verin.', askCta: 'Şirkətinizə təklif edin',
  faqEyebrow: 'Suallar', faqTitle: 'Tez-tez verilən suallar',
  faq: [
    ['Şirkət işçilərin sağlamlıq məlumatlarını görəcəkmi?', 'Xeyr. Şirkət yalnız ümumi sayları görür: neçə işçinin qoşulduğunu və 10 nəfərdən az olmayan qruplar üzrə anonim mərhələ bölgüsünü. Kimin qoşulduğu, menstrual dövr, hamiləlik və ya digər sağlamlıq qeydləri işəgötürənə heç vaxt açılmır.'],
    ['İşçi şirkətdən ayrılarsa, nə baş verir?', 'İnsan resursları paneldə onun iş e-poçtunu daxil edir, şirkət Premium-u bağlanır və yer başqa işçiyə keçir. İşçinin öz qeydləri onun şəxsi hesabında qalır.'],
    ['Qiymət necə müəyyən edilir?', 'Əsas paket bir işçi üçün ayda 1,5 ₼-dan başlayır. Yekun qiymət işçi sayına, paketə və müddətə görə hazırlanır. Formu doldurun, 2 iş günü ərzində təklifimizi göndərək.'],
    ['Anacan həkimi əvəz edirmi?', 'Xeyr. Anacan ümumi məlumat və izləmə vasitələri təqdim edir, diaqnoz qoymur və müalicə təyin etmir. Təcili əlamətlərdə tətbiq həmişə həkimə və ya 103 nömrəsinə yönləndirir.'],
    ['Yalnız qadın işçilər qoşula bilər?', 'Xeyr. Atalar da tətbiqə qoşularaq həyat yoldaşı ilə birlikdə prosesi izləyə bilər. Kimin qoşulacağına şirkət özü qərar verir.'],
  ],
};

const RU: BusinessCopy = {
  eyebrow: 'Anacan для компаний', title: 'Поддержите сотрудников ', titleEm: 'на пути к материнству.',
  lead: 'Предложите Anacan Premium сотрудникам как часть социального пакета. Надёжный помощник на время цикла, беременности, декретного отпуска и первого года малыша. Платит компания, а данные о здоровье остаются только у сотрудника.',
  ctaOffer: 'Получить предложение', ctaHow: 'Как это работает', heroAlt: 'Беременная женщина в офисе смотрит в телефон', floatTitle: 'Полная конфиденциальность', floatText: 'Компания не видит данных о здоровье',
  trustLabel: 'Главные преимущества',
  trust: [['Бесплатно для сотрудника', 'Расходы берёт на себя компания'], ['Конфиденциально', 'В отчётах только общие цифры'], ['Местный продукт', 'Создано в Баку']],
  stagesEyebrow: 'Кому помогает', stagesTitle: 'Одно приложение для каждого этапа', stagesLead: 'Одна сотрудница планирует семью, другая возвращается из декрета. Anacan рядом с обеими.', more: 'Подробнее',
  stages: [
    { kind: 'cycle', img: 'stage-cycle', title: 'Планирование семьи', text: 'Календарь цикла, дни овуляции и заметки о самочувствии в одном месте.' },
    { kind: 'pregnancy', img: 'stage-pregnancy', title: 'Беременность', text: 'Развитие по неделям, визиты к врачу, анализы и подготовка к родам.' },
    { kind: 'motherhood', img: 'stage-maternity', title: 'Декретный отпуск и первый год', text: 'Кормление, сон, календарь прививок и этапы развития малыша.' },
    { kind: 'partner', img: 'stage-father', title: 'Отцы', text: 'Папа тоже подключается к приложению и поддерживает супругу на каждом этапе.' },
  ],
  reasonsEyebrow: 'Для отдела кадров', reasonsTitle: 'Почему компании выбирают Anacan', returnAlt: 'Мама после декрета возвращается на работу и встречает коллегу',
  reasons: [
    ['Спокойное возвращение из декрета', 'Беременность и первый год малыша приносят больше всего вопросов. Надёжная информация и ежедневный помощник заметно облегчают этот переход.'],
    ['Репутация работодателя, дружественного к семье', 'Реальная поддержка материнства помогает привлекать и удерживать сотрудников. Покажите это делом, а не словами.'],
    ['Без нагрузки на отдел кадров', 'Коды и панель предоставляем мы, сотрудники подключаются сами. Ничего не нужно устанавливать.'],
    ['Местный язык и реалии', 'Anacan создан в Баку. Материалы учитывают местные правила здравоохранения и семейные традиции.'],
  ],
  appEyebrow: 'Внутри приложения', appTitle: 'Что получает сотрудник', appLead: 'Это реальные экраны приложения. Premium открывает все возможности.', appNote: 'На экранах показаны демонстрационные данные.',
  screens: [
    { img: 'app-cycle', title: 'Календарь цикла', alt: 'Экран календаря цикла в приложении Anacan' },
    { img: 'app-pregnancy', title: 'Беременность по неделям', alt: 'Экран 19-й недели беременности в приложении Anacan' },
    { img: 'app-partner', title: 'Режим для отцов', alt: 'Экран партнёра для отца в приложении Anacan' },
    { img: 'app-ai', title: 'Помощник Anacan.AI', alt: 'Экран чата с помощником Anacan.AI' },
  ],
  stepsEyebrow: 'Процесс', stepsTitle: 'Как это работает', stepsLead: 'Чтобы начать, достаточно одной встречи.',
  steps: [
    ['Знакомство', 'Узнаём размер команды, потребности и бюджет, готовим подходящее предложение.'],
    ['Код и рабочая почта', 'Компания получает свой код и QR-код. Сотрудники с корпоративной почтой могут подключиться без кода, подтвердив рабочий адрес.'],
    ['Сотрудники подключаются', 'Сотрудник скачивает приложение, вводит код или рабочую почту в разделе Профиль › Программа компании, и Premium открывается сразу. Участие добровольное.'],
    ['Панель для отдела кадров', 'Вы видите число подключений, коды и анонимный отчёт в своей панели. Имена и данные о здоровье не передаются.'],
  ],
  reportEyebrow: 'Отчётность', reportTitle: 'Видите результат в цифрах, а не людей',
  reportLead: 'Панель показывает, как работает программа, но не раскрывает ничьих личных данных.',
  reportPoints: ['Сколько сотрудников подключилось и какая доля мест занята', 'Подключения по месяцам', 'Анонимное распределение по этапам: группы меньше 10 человек скрыты', 'Файл с цифрами (CSV) и готовый PDF для отчёта ESG'],
  sample: 'Пример', sampleNote: 'Это пример внешнего вида панели. Цифры не относятся к реальной компании.',
  sampleCompany: 'Ваша компания', sampleKpis: [['86 / 120', 'подключились / мест'], ['72%', 'мест занято']],
  sampleMonths: 'Подключения по месяцам', sampleStages: 'Анонимное распределение',
  sampleStageRows: [['Цикл и планирование', '38'], ['Беременность', '14'], ['Мамы с малышами', '21'], ['Отцы и супруги', '13']],
  sampleHidden: 'Группы меньше 10 человек скрыты', panelLink: 'Войти в панель',
  privacyTitle: 'Данные о здоровье принадлежат сотруднику, а не компании.',
  privacyText: 'Вы оплачиваете программу, но записи сотрудника о цикле, беременности или малыше не видит никто, включая работодателя.',
  privacyPoints: ['В отчётах нет имён, только общие цифры', 'Рабочая почта не хранится в открытом виде', 'Данные никогда не продаются и не используются для рекламы'],
  privacyLink: 'Политика конфиденциальности', privacyAlt: 'Женщина держит телефон',
  medicalEyebrow: 'Надёжные материалы', medicalTitle: 'Информация основана на источниках',
  medicalText: 'Статьи Anacan готовятся по международным медицинским источникам и регулярно обновляются. Приложение не ставит диагнозы и не назначает лечение.',
  medicalPoints: ['Источники: ВОЗ, ЮНИСЕФ, ACOG, NHS, CDC', 'При тревожных симптомах всегда направляет к врачу или по номеру 103', 'Медицинские материалы никогда не бывают рекламными'],
  medicalLink: 'Редакция и источники',
  packagesEyebrow: 'Пакеты', packagesTitle: 'Выбор под вашу команду', packagesLead: 'Итоговая цена зависит от числа сотрудников, пакета и срока.',
  recommended: 'Рекомендуем', onRequest: 'Цена по запросу',
  packages: [
    { name: 'Базовый', who: 'Малые и средние команды', price: 'от 1,5 ₼ в месяц за сотрудника', priceNote: 'от 50 мест',
      items: ['Anacan Premium для нужного числа сотрудников', 'Свой код, QR-код и подключение по рабочей почте', 'Панель для отдела кадров и анонимный отчёт'] },
    { name: 'Семейно-дружественная компания', who: 'Компании с соцпакетом', highlight: true,
      items: ['Всё из базового пакета', 'Готовый PDF для отчёта ESG', 'Онлайн-знакомство для сотрудников', 'Готовые тексты и изображения для внутренних рассылок'] },
    { name: 'Особое партнёрство', who: 'Крупные компании, страховые и клиники', items: ['Программа для ваших клиентов или участников', 'Совместная подача с вашим брендом', 'Условия определяем вместе'] },
  ],
  pdfTitle: 'Для презентации руководству', pdfText: 'Краткое описание программы на одной странице.', pdfButton: 'Скачать презентацию (PDF)',
  formEyebrow: 'Связаться', formTitle: 'Получите предложение для компании', formLead: 'Заполните форму. В течение 2 рабочих дней пришлём индивидуальное предложение или назначим короткую встречу.',
  formPoints: ['Первая встреча ни к чему не обязывает', 'Цена под вашу команду', 'Для старта не нужна техническая работа'], direct: 'Напишите напрямую:',
  fCompany: 'Название компании', fSize: 'Число сотрудников', fChoose: 'Выберите', fName: 'Имя и фамилия', fRole: 'Должность', fEmail: 'Рабочая почта', fPhone: 'Телефон', fMessage: 'Комментарий (необязательно)',
  fMeeting: 'Хочу назначить встречу', fTime: 'Удобное время', fTimePlaceholder: 'Например: вторник после 11:00', fSubmit: 'Получить предложение', fSending: 'Отправляем…',
  fConsent: 'Отправляя форму, вы соглашаетесь, что данные будут использованы только для ответа на запрос.',
  sent: 'Спасибо! Ваш запрос получен. Мы скоро свяжемся с вами.', rateLimited: 'Слишком много запросов. Попробуйте позже или напишите нам напрямую.',
  fallback: 'Форма не отправилась, поэтому мы открыли почтовую программу с готовым письмом. Отправьте его.',
  sizes: [['1–49', '1–49'], ['50–249', '50–249'], ['250–999', '250–999'], ['1000+', '1000 и больше']], mailSubject: 'Корпоративное предложение',
  askTitle: 'Вы сотрудник и хотите Anacan в своей компании?', askText: 'Возьмите готовое письмо или назовите нам вашу компанию.', askCta: 'Предложить компании',
  faqEyebrow: 'Вопросы', faqTitle: 'Частые вопросы',
  faq: [
    ['Увидит ли компания данные о здоровье сотрудников?', 'Нет. Компания видит только общие цифры: сколько сотрудников подключилось и анонимное распределение по этапам для групп не меньше 10 человек. Кто подключился, данные о цикле, беременности и здоровье работодателю не открываются.'],
    ['Что будет, если сотрудник уйдёт из компании?', 'Отдел кадров вводит в панели его рабочую почту, корпоративный Premium отключается, и место переходит другому сотруднику. Личные записи остаются в его аккаунте.'],
    ['Как определяется цена?', 'Базовый пакет начинается от 1,5 ₼ в месяц за сотрудника. Итоговая цена зависит от числа сотрудников, пакета и срока. Заполните форму, и мы пришлём предложение в течение 2 рабочих дней.'],
    ['Заменяет ли Anacan врача?', 'Нет. Anacan даёт общую информацию и инструменты наблюдения, не ставит диагнозы и не назначает лечение. При тревожных симптомах приложение всегда направляет к врачу или по номеру 103.'],
    ['Могут ли подключиться только женщины?', 'Нет. Отцы тоже могут подключиться и проходить этот путь вместе с супругой. Кого подключать, решает компания.'],
  ],
};

const EN: BusinessCopy = {
  eyebrow: 'Anacan for employers', title: 'Stand by your people ', titleEm: 'on the road to parenthood.',
  lead: 'Offer Anacan Premium as part of your benefits package. A trusted companion for cycle tracking, pregnancy, maternity leave and the baby\'s first year. The company pays, and health data stays with the employee.',
  ctaOffer: 'Get a proposal', ctaHow: 'How it works', heroAlt: 'Pregnant woman in an office looking at her phone', floatTitle: 'Fully private', floatText: 'The company never sees health data',
  trustLabel: 'Key benefits',
  trust: [['Free for employees', 'The company covers the cost'], ['Private', 'Reports show totals only'], ['Made locally', 'Built in Baku']],
  stagesEyebrow: 'Who it helps', stagesTitle: 'One app for every life stage', stagesLead: 'One colleague is planning a family, another is coming back from maternity leave. Anacan supports both.', more: 'Learn more',
  stages: [
    { kind: 'cycle', img: 'stage-cycle', title: 'Family planning', text: 'Cycle calendar, ovulation days and health notes in one place.' },
    { kind: 'pregnancy', img: 'stage-pregnancy', title: 'Pregnancy', text: 'Week-by-week development, doctor visits, tests and birth preparation.' },
    { kind: 'motherhood', img: 'stage-maternity', title: 'Maternity leave and year one', text: 'Feeding, sleep, vaccination schedule and baby milestones.' },
    { kind: 'partner', img: 'stage-father', title: 'Fathers', text: 'Dads join the app too and support their partner at every stage.' },
  ],
  reasonsEyebrow: 'For HR teams', reasonsTitle: 'Why companies choose Anacan', returnAlt: 'Mother returning to work after maternity leave greets a colleague',
  reasons: [
    ['A smoother return from maternity leave', 'Pregnancy and the first year bring the most questions. Reliable information and a daily companion make the transition much easier.'],
    ['A family-friendly employer brand', 'Real support for parents helps you attract and keep people. Show it in practice, not just in words.'],
    ['No extra work for HR', 'We provide the codes and the dashboard, and employees join on their own. Nothing to install.'],
    ['Local language, local life', 'Anacan was built in Baku. Content reflects local healthcare rules and family traditions.'],
  ],
  appEyebrow: 'Inside the app', appTitle: 'What your employees get', appLead: 'These are real app screens, shown in Azerbaijani. Premium unlocks every feature.', appNote: 'Screens show sample data.',
  screens: [
    { img: 'app-cycle', title: 'Cycle calendar', alt: 'Cycle calendar screen in the Anacan app' },
    { img: 'app-pregnancy', title: 'Pregnancy week by week', alt: 'Pregnancy week 19 screen in the Anacan app' },
    { img: 'app-partner', title: 'Partner mode for dads', alt: 'Partner screen for fathers in the Anacan app' },
    { img: 'app-ai', title: 'Anacan.AI assistant', alt: 'Chat screen with the Anacan.AI assistant' },
  ],
  stepsEyebrow: 'Process', stepsTitle: 'How it works', stepsLead: 'One meeting is enough to get started.',
  steps: [
    ['Intro call', 'We learn about your team size, needs and budget, then prepare a proposal that fits.'],
    ['Code and work e-mail', 'Your company gets its own code and QR code. Employees with a company e-mail can also join without a code by confirming their work address.'],
    ['Employees join', 'An employee installs the app, enters the code or work e-mail under Profile › Company programme, and Premium opens right away. Joining is voluntary.'],
    ['HR dashboard', 'You see sign-ups, codes and an anonymous report in your own dashboard. Names and health records are never shared.'],
  ],
  reportEyebrow: 'Reporting', reportTitle: 'See the results in numbers, not people',
  reportLead: 'The HR dashboard shows how the programme is doing without revealing anyone\'s personal data.',
  reportPoints: ['How many employees joined and what share of places is used', 'Sign-ups by month', 'Anonymous split by life stage: groups under 10 people stay hidden', 'A CSV of the numbers and a ready PDF for your ESG report'],
  sample: 'Sample', sampleNote: 'This sample shows what the dashboard looks like. The numbers are not from a real company.',
  sampleCompany: 'Your company', sampleKpis: [['86 / 120', 'joined / places'], ['72%', 'places used']],
  sampleMonths: 'Sign-ups by month', sampleStages: 'Anonymous split',
  sampleStageRows: [['Cycle and family planning', '38'], ['Pregnancy', '14'], ['Mothers with babies', '21'], ['Fathers and partners', '13']],
  sampleHidden: 'Groups under 10 people are hidden', panelLink: 'Open the dashboard',
  privacyTitle: 'Health data belongs to the employee, not the company.',
  privacyText: 'You pay for the programme, but nobody, including the employer, sees an employee\'s cycle, pregnancy or baby records.',
  privacyPoints: ['Reports contain no names, only totals', 'Work e-mail is never stored in plain text', 'Data is never sold or used for advertising'],
  privacyLink: 'Privacy policy', privacyAlt: 'Woman holding a phone',
  medicalEyebrow: 'Trusted content', medicalTitle: 'Information based on sources',
  medicalText: 'Anacan articles are written from international medical sources and updated regularly. The app does not diagnose or prescribe treatment.',
  medicalPoints: ['Sources: WHO, UNICEF, ACOG, NHS, CDC', 'Urgent symptoms always point to a doctor or the 103 emergency line', 'Medical content is never sponsored or advertising'],
  medicalLink: 'Our editorial team and sources',
  packagesEyebrow: 'Packages', packagesTitle: 'A plan that fits your team', packagesLead: 'The final price depends on team size, package and term.',
  recommended: 'Recommended', onRequest: 'Price on request',
  packages: [
    { name: 'Essential', who: 'Small and mid-sized teams', price: 'From 1.5 ₼ per employee per month', priceNote: 'at least 50 places',
      items: ['Anacan Premium for as many employees as you choose', 'Your own code, QR code and work e-mail sign-up', 'HR dashboard and anonymous report'] },
    { name: 'Family-friendly workplace', who: 'Companies with a benefits package', highlight: true,
      items: ['Everything in Essential', 'A ready PDF for your ESG report', 'Online intro session for employees', 'Ready texts and images for internal announcements'] },
    { name: 'Custom partnership', who: 'Large companies, insurers and clinics', items: ['A programme for your customers or members', 'Co-branded launch', 'Terms agreed together'] },
  ],
  pdfTitle: 'To share with your leadership', pdfText: 'A one-page summary of the programme.', pdfButton: 'Download the one-pager (PDF)',
  formEyebrow: 'Contact', formTitle: 'Get a proposal for your company', formLead: 'Fill in the form. Within 2 working days we will send a tailored proposal or book a short call.',
  formPoints: ['No-obligation first meeting', 'Pricing that fits your team', 'No technical work needed to start'], direct: 'Or write to us:',
  fCompany: 'Company name', fSize: 'Number of employees', fChoose: 'Select', fName: 'Full name', fRole: 'Job title', fEmail: 'Work e-mail', fPhone: 'Phone', fMessage: 'Message (optional)',
  fMeeting: 'I would like to book a meeting', fTime: 'Preferred time', fTimePlaceholder: 'For example: Tuesday after 11:00', fSubmit: 'Get a proposal', fSending: 'Sending…',
  fConsent: 'By sending the form you agree that we use your details only to reply to this request.',
  sent: 'Thank you! We have received your request and will be in touch soon.', rateLimited: 'Too many requests. Please try again later or write to us directly.',
  fallback: 'The form could not be sent, so we opened your e-mail app with a ready message. Please send it.',
  sizes: [['1–49', '1–49'], ['50–249', '50–249'], ['250–999', '250–999'], ['1000+', '1000 or more']], mailSubject: 'Corporate proposal',
  askTitle: 'Work somewhere without Anacan yet?', askText: 'Take a ready letter or tell us your company.', askCta: 'Suggest it to your employer',
  faqEyebrow: 'Questions', faqTitle: 'Frequently asked questions',
  faq: [
    ['Will the company see employees\' health data?', 'No. The company only sees totals: how many employees joined and an anonymous split by life stage for groups of at least 10 people. Who joined and any cycle, pregnancy or health records are never shown to the employer.'],
    ['What happens when an employee leaves?', 'HR enters their work e-mail in the dashboard, the company Premium ends and the place goes to another employee. Their personal records stay in their own account.'],
    ['How is the price set?', 'The Essential package starts from 1.5 ₼ per employee per month. The final price depends on team size, package and term. Fill in the form and we will send a proposal within 2 working days.'],
    ['Does Anacan replace a doctor?', 'No. Anacan provides general information and tracking tools. It does not diagnose or prescribe treatment, and urgent symptoms always point to a doctor or the 103 emergency line.'],
    ['Can only women join?', 'No. Fathers can join too and follow the journey with their partner. The company decides who is eligible.'],
  ],
};

export const BUSINESS_COPY: Record<BusinessLanguage, BusinessCopy> = { az: AZ, ru: RU, en: EN };
export const BUSINESS_PDF: Record<BusinessLanguage, string> = {
  az: '/website/biznes/anacan-is-yerinde.pdf', ru: '/website/biznes/anacan-dlya-kompaniy.pdf', en: '/website/biznes/anacan-for-employers.pdf',
};
