import type { BusinessLanguage } from './routes';

/** Copy of the employee page "Şirkətinizə Anacan təklif edin" (/az/biznes/sirketinize-teklif-edin/, /ru/biznes/predlozhite-kompanii/,
 * /en/business/suggest-to-your-employer/). An employee asks their employer to add Anacan Premium to the benefits package:
 * a ready letter (copy, e-mail, WhatsApp) or a form that lets the Anacan team contact HR (business-lead function).
 * Same rules as business-copy.ts: Azerbaijani without loan words, no em dashes in English, prices only as on the business page. */
export type LetterTone = 'formal' | 'short';
export interface LetterValues { name: string; company: string; hr: string; link: string }
export interface BusinessAskCopy {
  eyebrow: string; title: string; titleEm: string; lead: string; ctaLetter: string; ctaForm: string; heroAlt: string; floatTitle: string; floatText: string;
  trustLabel: string; trust: [string, string][];
  whyEyebrow: string; whyTitle: string; whyAlt: string; why: [string, string][];
  waysEyebrow: string; waysTitle: string; waysLead: string; ways: [string, string, string][];
  letterEyebrow: string; letterTitle: string; letterLead: string; lName: string; lCompany: string; lHr: string; lOptional: string; lTone: string;
  tones: [LetterTone, string][]; lPreview: string; lCopy: string; lCopied: string; lEmail: string; lWhatsapp: string; lNote: string; lAlt: string;
  letter: Record<LetterTone, (v: LetterValues) => { subject: string; body: string }>;
  companyEyebrow: string; companyTitle: string; companyLead: string; companyAlt: string; companyPoints: string[]; companyPrice: string; companyLink: string; pdfButton: string;
  fatherEyebrow: string; fatherTitle: string; fatherText: string; fatherAlt: string; fatherCta: string;
  formEyebrow: string; formTitle: string; formLead: string; formPoints: string[];
  fName: string; fEmail: string; fCompany: string; fSize: string; fChoose: string; sizes: [string, string][]; fHr: string; fHrPlaceholder: string; fNote: string;
  fShareName: string; fSubmit: string; fSending: string; fConsent: string; sent: string; rateLimited: string; fallback: string; mailSubject: string;
  mHr: string; mShare: string; mYes: string; mNo: string; mNote: string;
  privacyTitle: string; privacyText: string; privacyPoints: string[];
  faqEyebrow: string; faqTitle: string; faq: [string, string][];
  endTitle: string; endText: string; endCta: string; endSecondary: string;
}

/** Role stored with the lead so the team sees at once that an employee, not HR, sent it (same text in every language). */
export const ASK_LEAD_ROLE = 'İşçi tövsiyəsi';

const sign = (name: string) => name ? `\n${name}` : '';

const AZ: BusinessAskCopy = {
  eyebrow: 'İşçilər üçün', title: 'Anacan-ı iş yerinizə gətirin. ', titleEm: 'Şirkətiniz ödəsin, siz istifadə edin.',
  lead: 'Hamiləlik, analıq məzuniyyəti, körpənin ilk ili və ya ailə planlaması: bu dövrdə hər gün yanınızda olan köməkçini şirkətiniz sosial paketə əlavə edə bilər. Bunu təklif etmək üçün 2 dəqiqə kifayətdir. Hazır məktubu götürün və ya insan resursları şöbəsi ilə biz özümüz danışaq.',
  ctaLetter: 'Hazır məktubu götürün', ctaForm: 'Biz özümüz yazaq', heroAlt: 'İşçi insan resursları menecerinə telefonunda Anacan tətbiqini göstərir',
  floatTitle: '2 dəqiqə', floatText: 'Hazır məktub, bir kliklə göndərin',
  trustLabel: 'Əsas üstünlüklər',
  trust: [['Sizə ödənişsiz', 'Proqramın xərcini şirkət ödəyir'], ['Məxfi', 'Şirkət sağlamlıq məlumatınızı görmür'], ['Adınız qorunur', 'Formda adınızı yalnız icazənizlə çəkirik']],
  whyEyebrow: 'Niyə təklif etməli', whyTitle: 'Bir məktub bütün komandaya fayda verir', whyAlt: 'Ofisdə qəhvə fasiləsində həmkarlar, aralarında hamilə qadın',
  why: [
    ['Ən çox sual olan dövr', 'Hamiləlik və körpənin ilk ili iş həyatının ən gərgin dövrlərindəndir. Etibarlı məlumat və gündəlik köməkçi bu yükü yüngülləşdirir.'],
    ['Premium-un bütün imkanları', 'Hamiləlik həftəbəhəftə, körpə izləyicisi, Anacan.AI köməkçisi, icma və həkim yoxlamalı məqalələr: hamısı şirkətin hesabına.'],
    ['Atalar da qoşulur', 'Ata da tətbiqə qoşulur və hər mərhələdə həyat yoldaşının yanında olur. Proqram təkcə qadın işçilər üçün deyil.'],
    ['Şirkət üçün də sərfəlidir', 'Ailəyə dost iş yeri nüfuzu, analıq məzuniyyətindən rahat qayıdış və sosial məsuliyyət hesabatı üçün hazır rəqəmlər.'],
  ],
  waysEyebrow: '3 yol', waysTitle: 'Necə təklif etməli', waysLead: 'Özünüzə rahat olanı seçin. Hər üçü pulsuzdur və heç bir öhdəlik yaratmır.',
  ways: [
    ['Hazır məktubu göndərin', 'Şirkətin və insan resursları əməkdaşının adını yazın, məktubu kopyalayın və ya e-poçtda, WhatsApp-da açın.', '#mektub'],
    ['Bizə əlaqəni verin', 'Şirkətin adını və istəsəniz insan resursları əlaqəsini yazın. Qalanını biz edirik, adınızı yalnız icazənizlə çəkirik.', '#biz-yazaq'],
    ['Təqdimatı paylaşın', 'Proqramın bir səhifəlik təsvirini (PDF) rəhbərinizə və ya insan resursları şöbəsinə göndərin.', 'pdf'],
  ],
  letterEyebrow: 'Hazır məktub', letterTitle: 'Məktubu doldurun və göndərin', letterLead: 'Boş xanaları doldurduqca məktub dəyişir. Heç nə bizə göndərilmir: məktub yalnız sizin cihazınızda hazırlanır.',
  lName: 'Adınız', lCompany: 'Şirkətin adı', lHr: 'Kimə yazırsınız', lOptional: 'istəyə bağlı', lTone: 'Məktubun növü',
  tones: [['formal', 'Rəsmi məktub'], ['short', 'Qısa mesaj']], lPreview: 'Məktubun mətni', lCopy: 'Mətni kopyala', lCopied: 'Kopyalandı',
  lEmail: 'E-poçtda aç', lWhatsapp: 'WhatsApp-da göndər', lNote: 'Məktubda şirkətlər üçün səhifəmizin linki var: insan resursları şöbəsi qiymət və təfərrüatları orada tapacaq.',
  lAlt: 'Ofisdə noutbukda məktub yazan qadın',
  letter: {
    formal: ({ name, company, hr, link }) => ({
      subject: 'Təklif: işçilər üçün Anacan proqramı',
      body: `${hr ? `Hörmətli ${hr},` : 'Hörmətli insan resursları komandası,'}\n\nSizə bir təklifim var. Anacan tətbiqinin şirkətlər üçün proqramı var: menstrual dövr, hamiləlik, analıq məzuniyyəti və körpənin ilk ili üçün Azərbaycan dilində gündəlik köməkçi.\n\n${company || 'Şirkətimiz'} üçün bunun üstünlükləri:\n• İşçilər üçün Premium ödənişsizdir, xərci şirkət qarşılayır.\n• Şirkət heç bir sağlamlıq məlumatı görmür, yalnız ümumi say və anonim hesabat alır.\n• Quraşdırma tələb olunmur: işçilər şirkət kodu və ya iş e-poçtu ilə qoşulur.\n• Atalar da qoşula bilər.\n\nƏtraflı məlumat və təklif forması: ${link}\n\nBu proqramın sosial paketimizə əlavə olunmasını nəzərdən keçirməyinizi xahiş edirəm.\n\nHörmətlə,${sign(name)}`,
    }),
    short: ({ name, company, hr, link }) => ({
      subject: 'Anacan proqramı haqqında',
      body: `${hr ? `Salam, ${hr}!` : 'Salam!'} Anacan tətbiqinin şirkətlər üçün proqramı var: işçilərə hamiləlik, körpə və ailə planlaması üçün Premium, xərci şirkət ödəyir, sağlamlıq məlumatları isə şirkətə açılmır. ${company ? `${company} üçün` : 'Bizim üçün'} də düşünə bilərikmi? Ətraflı: ${link}${name ? `\n${name}` : ''}`,
    }),
  },
  companyEyebrow: 'İnsan resursları nə görəcək', companyTitle: 'Şirkətiniz üçün hər şey hazırdır', companyLead: 'Məktubu oxuyan insan resursları əməkdaşı şirkətlər üçün səhifəmizdə bunları tapacaq:',
  companyAlt: 'İnsan resursları rəhbəri masasında bir səhifəlik təqdimatı oxuyur',
  companyPoints: ['Şirkətə xüsusi kod, QR kod və iş e-poçtu ilə qoşulma', 'İnsan resursları paneli: yalnız ümumi saylar və anonim hesabat', 'Sosial məsuliyyət (ESG) hesabatı üçün hazır PDF', 'Daxili elanlar üçün hazır mətnlər və şəkillər', 'Heç bir sistem quraşdırılması tələb olunmur'],
  companyPrice: 'Əsas paket bir işçi üçün ayda 1,5 ₼-dan başlayır (ən azı 50 yer).', companyLink: 'Şirkətlər üçün səhifə', pdfButton: 'Təqdimatı yüklə (PDF)',
  fatherEyebrow: 'Atalar üçün', fatherTitle: 'Ata olmağa hazırlaşırsınız? Siz də təklif edə bilərsiniz.',
  fatherText: 'Proqram yalnız qadın işçilər üçün deyil. Şirkətiniz qoşulsa, siz tərəfdaş rejimi ilə həyat yoldaşınızın hamiləliyini və körpənin inkişafını izləyə, hər mərhələdə yanında ola bilərsiniz.',
  fatherAlt: 'Ofisdə telefonuna baxıb gülümsəyən gənc ata', fatherCta: 'Atalar üçün imkanlar',
  formEyebrow: 'Biz özümüz yazaq', formTitle: 'Şirkətinizin adını bizə verin', formLead: 'Komandamız şirkətinizin insan resursları şöbəsi ilə əlaqə saxlayacaq və proqramı təqdim edəcək. Nəticəni sizə də bildirəcəyik.',
  formPoints: ['Adınızı yalnız icazə versəniz çəkirik', 'Sizdən heç bir ödəniş tələb olunmur', 'Bir neçə həmkarınız yazsa, təklif daha güclü olur'],
  fName: 'Adınız', fEmail: 'E-poçtunuz', fCompany: 'Şirkətin adı', fSize: 'Təxmini işçi sayı', fChoose: 'Bilmirəm', sizes: [['1–49', '1–49'], ['50–249', '50–249'], ['250–999', '250–999'], ['1000+', '1000 və daha çox']],
  fHr: 'İnsan resursları əlaqəsi', fHrPlaceholder: 'Ad, e-poçt və ya telefon (bilirsinizsə)', fNote: 'Qeyd',
  fShareName: 'Şirkətə adımı deyə bilərsiniz', fSubmit: 'Göndər', fSending: 'Göndərilir…',
  fConsent: 'Göndərməklə məlumatlarınızın yalnız bu müraciət üçün istifadəsinə razılıq verirsiniz.',
  sent: 'Təşəkkür edirik! Müraciətiniz bizə çatdı. Şirkətinizlə əlaqə saxladıqdan sonra sizə yazacağıq.',
  rateLimited: 'Çox sayda müraciət göndərildi. Bir az sonra yenidən yoxlayın və ya bizə birbaşa yazın.',
  fallback: 'Forma göndərilmədi, ona görə e-poçt proqramınızı hazır məktubla açdıq. Məktubu göndərin.', mailSubject: 'İşçi tövsiyəsi',
  mHr: 'İnsan resursları əlaqəsi', mShare: 'Adını şirkətə demək olar', mYes: 'Bəli', mNo: 'Xeyr', mNote: 'Qeyd',
  privacyTitle: 'Sizin məlumatınız sizə məxsusdur.',
  privacyText: 'Şirkətiniz proqrama qoşulsa belə, menstrual dövr, hamiləlik və ya körpə ilə bağlı qeydlərinizi heç kim, o cümlədən işəgötürən görmür.',
  privacyPoints: ['Şirkət yalnız ümumi saylar görür, 10 nəfərdən az qruplar göstərilmir', 'Kimin qoşulduğu şirkətə açılmır', 'Məlumatlar heç vaxt satılmır və reklam üçün istifadə olunmur'],
  faqEyebrow: 'Suallar', faqTitle: 'Tez-tez verilən suallar',
  faq: [
    ['Bu mənə nəyə başa gələcək?', 'Heç nəyə. Proqramın xərcini şirkət ödəyir. Bu səhifədən istifadə də pulsuzdur.'],
    ['Şirkət kimin təklif etdiyini biləcəkmi?', 'Hazır məktubu özünüz göndərsəniz, bəli, çünki məktub sizdən gedir. Formu doldursanız, biz insan resursları şöbəsi ilə özümüz əlaqə saxlayırıq və adınızı yalnız icazə versəniz çəkirik.'],
    ['Şirkət mənim sağlamlıq məlumatımı görəcəkmi?', 'Xeyr. Şirkət yalnız ümumi sayları görür: neçə işçinin qoşulduğunu və 10 nəfərdən az olmayan qruplar üzrə anonim bölgünü. Sizin qeydləriniz işəgötürənə heç vaxt açılmır.'],
    ['Artıq Premium abunəliyim var. Nə olacaq?', 'Şirkət proqramına qoşulduqda Premium şirkətin hesabına açılır. App Store və ya Google Play-dəki abunəliyiniz avtomatik dayanmır, istəsəniz onu mağazada özünüz ləğv edə bilərsiniz.'],
    ['Şirkətimiz kiçikdir. Yenə də təklif edə bilərəm?', 'Bəli. Əsas paket ən azı 50 yer üçündür, kiçik komandalar üçün şərtləri ayrıca müzakirə edirik. Formu doldurun və ya info@anacan.az ünvanına yazın.'],
    ['Şirkət razılaşmasa, nə olacaq?', 'Heç nə itirmirsiniz. Anacan-ın pulsuz versiyasından istifadəyə davam edə bilərsiniz. Bir neçə həmkarınız eyni təklifi etsə, bu, şirkətə marağın böyük olduğunu göstərir.'],
    ['Kimlər qoşula bilər?', 'Kimin qoşulacağına şirkət özü qərar verir. Adətən qadın işçilər və atalar qoşulur. Qoşulmaq hər bir işçi üçün könüllüdür.'],
  ],
  endTitle: 'Bir məktub bütün komandanı dəstəkləyə bilər.', endText: 'Hazır məktubu götürün və ya şirkətinizin adını bizə verin.', endCta: 'Hazır məktubu götürün', endSecondary: 'Biz özümüz yazaq',
};

const RU: BusinessAskCopy = {
  eyebrow: 'Для сотрудников', title: 'Предложите Anacan своей компании. ', titleEm: 'Платит работодатель, пользуетесь вы.',
  lead: 'Беременность, декретный отпуск, первый год малыша или планирование семьи: помощника, который рядом каждый день, компания может добавить в социальный пакет. Чтобы предложить это, хватит 2 минут. Возьмите готовое письмо или доверьте разговор с отделом кадров нам.',
  ctaLetter: 'Взять готовое письмо', ctaForm: 'Напишем сами', heroAlt: 'Сотрудница показывает менеджеру по персоналу приложение Anacan на телефоне',
  floatTitle: '2 минуты', floatText: 'Готовое письмо, отправка в один клик',
  trustLabel: 'Главное',
  trust: [['Для вас бесплатно', 'Программу оплачивает компания'], ['Конфиденциально', 'Компания не видит ваших данных о здоровье'], ['Ваше имя защищено', 'Через форму называем вас только с разрешения']],
  whyEyebrow: 'Зачем предлагать', whyTitle: 'Одно письмо поможет всей команде', whyAlt: 'Коллеги на кофе-брейке в офисе, среди них беременная женщина',
  why: [
    ['Время самых частых вопросов', 'Беременность и первый год малыша — одни из самых напряжённых периодов в работе. Надёжная информация и ежедневный помощник снимают часть нагрузки.'],
    ['Все возможности Premium', 'Беременность по неделям, трекер малыша, помощник Anacan.AI, сообщество и статьи, проверенные врачами: всё за счёт компании.'],
    ['Папы тоже подключаются', 'Папа подключается к приложению и рядом на каждом этапе. Программа не только для сотрудниц.'],
    ['Выгодно и компании', 'Репутация работодателя, дружелюбного к семье, спокойное возвращение из декрета и готовые цифры для отчёта о социальной ответственности.'],
  ],
  waysEyebrow: '3 способа', waysTitle: 'Как предложить', waysLead: 'Выберите удобный. Все три бесплатны и ни к чему не обязывают.',
  ways: [
    ['Отправьте готовое письмо', 'Укажите компанию и имя сотрудника отдела кадров, скопируйте письмо или откройте его в почте или WhatsApp.', '#mektub'],
    ['Дайте нам контакт', 'Напишите название компании и, если знаете, контакт отдела кадров. Остальное сделаем мы, ваше имя назовём только с разрешения.', '#biz-yazaq'],
    ['Поделитесь презентацией', 'Отправьте руководителю или в отдел кадров одностраничное описание программы (PDF).', 'pdf'],
  ],
  letterEyebrow: 'Готовое письмо', letterTitle: 'Заполните и отправьте', letterLead: 'Письмо меняется по мере заполнения полей. Нам ничего не отправляется: письмо готовится только на вашем устройстве.',
  lName: 'Ваше имя', lCompany: 'Название компании', lHr: 'Кому пишете', lOptional: 'необязательно', lTone: 'Тип письма',
  tones: [['formal', 'Официальное письмо'], ['short', 'Короткое сообщение']], lPreview: 'Текст письма', lCopy: 'Скопировать текст', lCopied: 'Скопировано',
  lEmail: 'Открыть в почте', lWhatsapp: 'Отправить в WhatsApp', lNote: 'В письме есть ссылка на нашу страницу для компаний: там отдел кадров найдёт цены и подробности.',
  lAlt: 'Женщина пишет письмо на ноутбуке в офисе',
  letter: {
    formal: ({ name, company, hr, link }) => ({
      subject: 'Предложение: программа Anacan для сотрудников',
      body: `${hr ? `Уважаемый(-ая) ${hr},` : 'Уважаемая команда отдела кадров,'}\n\nУ меня есть предложение. У приложения Anacan есть программа для компаний: ежедневный помощник на время цикла, беременности, декретного отпуска и первого года малыша.\n\nЧто это даст ${company || 'нашей компании'}:\n• Для сотрудников Premium бесплатен, расходы несёт компания.\n• Компания не видит никаких данных о здоровье, только общие цифры и анонимный отчёт.\n• Ничего не нужно устанавливать: сотрудники подключаются по коду компании или рабочей почте.\n• Подключиться могут и папы.\n\nПодробности и форма запроса: ${link}\n\nПрошу рассмотреть возможность добавить эту программу в наш социальный пакет.\n\nС уважением,${sign(name)}`,
    }),
    short: ({ name, company, hr, link }) => ({
      subject: 'О программе Anacan',
      body: `${hr ? `Здравствуйте, ${hr}!` : 'Здравствуйте!'} У приложения Anacan есть программа для компаний: Premium для сотрудников на время беременности, с малышом и при планировании семьи. Платит компания, данные о здоровье ей не передаются. Может, рассмотрим это ${company ? `для ${company}` : 'и у нас'}? Подробнее: ${link}${name ? `\n${name}` : ''}`,
    }),
  },
  companyEyebrow: 'Что увидит отдел кадров', companyTitle: 'Для компании всё уже готово', companyLead: 'На нашей странице для компаний сотрудник отдела кадров найдёт:',
  companyAlt: 'Руководитель отдела кадров читает одностраничную презентацию',
  companyPoints: ['Код компании, QR-код и подключение по рабочей почте', 'Панель отдела кадров: только общие цифры и анонимный отчёт', 'Готовый PDF для отчёта о социальной ответственности (ESG)', 'Готовые тексты и изображения для внутренних объявлений', 'Никакой установки систем не требуется'],
  companyPrice: 'Базовый пакет от 1,5 ₼ за сотрудника в месяц (не менее 50 мест).', companyLink: 'Страница для компаний', pdfButton: 'Скачать презентацию (PDF)',
  fatherEyebrow: 'Для пап', fatherTitle: 'Готовитесь стать папой? Вы тоже можете предложить.',
  fatherText: 'Программа не только для сотрудниц. Если компания подключится, в режиме партнёра вы сможете следить за беременностью жены и развитием малыша и быть рядом на каждом этапе.',
  fatherAlt: 'Молодой отец в офисе улыбается, глядя в телефон', fatherCta: 'Возможности для пап',
  formEyebrow: 'Напишем сами', formTitle: 'Назовите нам вашу компанию', formLead: 'Наша команда свяжется с отделом кадров вашей компании и представит программу. О результате сообщим и вам.',
  formPoints: ['Называем ваше имя только с вашего разрешения', 'С вас никакой оплаты', 'Если напишут несколько коллег, предложение будет сильнее'],
  fName: 'Ваше имя', fEmail: 'Ваш e-mail', fCompany: 'Название компании', fSize: 'Примерное число сотрудников', fChoose: 'Не знаю', sizes: [['1–49', '1–49'], ['50–249', '50–249'], ['250–999', '250–999'], ['1000+', '1000 и больше']],
  fHr: 'Контакт отдела кадров', fHrPlaceholder: 'Имя, e-mail или телефон (если знаете)', fNote: 'Комментарий',
  fShareName: 'Можно назвать компании моё имя', fSubmit: 'Отправить', fSending: 'Отправляем…',
  fConsent: 'Отправляя форму, вы соглашаетесь, что данные используются только для этого обращения.',
  sent: 'Спасибо! Ваше обращение получено. Мы напишем вам после разговора с компанией.',
  rateLimited: 'Слишком много обращений. Попробуйте чуть позже или напишите нам напрямую.',
  fallback: 'Форма не отправилась, поэтому мы открыли почтовую программу с готовым письмом. Отправьте его.', mailSubject: 'Рекомендация сотрудника',
  mHr: 'Контакт отдела кадров', mShare: 'Можно назвать имя компании', mYes: 'Да', mNo: 'Нет', mNote: 'Комментарий',
  privacyTitle: 'Ваши данные принадлежат вам.',
  privacyText: 'Даже если компания подключится к программе, ваши записи о цикле, беременности или малыше не видит никто, в том числе работодатель.',
  privacyPoints: ['Компания видит только общие цифры, группы меньше 10 человек скрыты', 'Кто подключился, компании не сообщается', 'Данные никогда не продаются и не используются для рекламы'],
  faqEyebrow: 'Вопросы', faqTitle: 'Частые вопросы',
  faq: [
    ['Сколько это будет стоить мне?', 'Ничего. Программу оплачивает компания. Эта страница тоже бесплатна.'],
    ['Узнает ли компания, кто предложил?', 'Если вы сами отправите готовое письмо, да, ведь оно идёт от вас. Если заполните форму, мы свяжемся с отделом кадров сами и назовём ваше имя только с вашего разрешения.'],
    ['Увидит ли компания мои данные о здоровье?', 'Нет. Компания видит только общие цифры: сколько сотрудников подключилось и анонимное распределение по группам не меньше 10 человек. Ваши записи работодателю никогда не открываются.'],
    ['У меня уже есть подписка Premium. Что будет?', 'После подключения к программе компании Premium открывается за счёт компании. Подписка в App Store или Google Play не останавливается автоматически, при желании отмените её в магазине сами.'],
    ['Наша компания небольшая. Можно предложить?', 'Да. Базовый пакет рассчитан минимум на 50 мест, для небольших команд условия обсуждаем отдельно. Заполните форму или напишите на info@anacan.az.'],
    ['А если компания откажется?', 'Вы ничего не теряете и можете дальше пользоваться бесплатной версией Anacan. Если то же предложат несколько коллег, компания увидит, что интерес большой.'],
    ['Кто может подключиться?', 'Кого подключать, решает компания. Обычно это сотрудницы и папы. Подключение для каждого сотрудника добровольное.'],
  ],
  endTitle: 'Одно письмо может поддержать всю команду.', endText: 'Возьмите готовое письмо или назовите нам вашу компанию.', endCta: 'Взять готовое письмо', endSecondary: 'Напишем сами',
};

const EN: BusinessAskCopy = {
  eyebrow: 'For employees', title: 'Bring Anacan to your workplace. ', titleEm: 'Your employer pays, you use it.',
  lead: 'Pregnancy, maternity leave, your baby\'s first year or planning a family: your company can add a daily companion for all of it to your benefits package. Suggesting it takes 2 minutes. Take a ready letter, or let us talk to HR for you.',
  ctaLetter: 'Get the ready letter', ctaForm: 'Let us write to them', heroAlt: 'An employee shows the Anacan app on her phone to an HR manager',
  floatTitle: '2 minutes', floatText: 'A ready letter, sent in one click',
  trustLabel: 'Key points',
  trust: [['Free for you', 'Your company pays for the programme'], ['Private', 'Your employer never sees your health data'], ['Your name is safe', 'Through the form we name you only with your permission']],
  whyEyebrow: 'Why suggest it', whyTitle: 'One letter helps the whole team', whyAlt: 'Colleagues on a coffee break in the office, one of them pregnant',
  why: [
    ['The time with the most questions', 'Pregnancy and a baby\'s first year are among the most demanding times of working life. Reliable information and a daily companion lighten the load.'],
    ['Everything in Premium', 'Pregnancy week by week, the baby tracker, the Anacan.AI assistant, the community and articles checked by doctors, all paid by the company.'],
    ['Dads join too', 'Dads join the app and stay close at every stage. The programme is not only for women employees.'],
    ['Good for the company too', 'A family-friendly employer reputation, a smoother return from maternity leave and ready numbers for the social responsibility report.'],
  ],
  waysEyebrow: '3 ways', waysTitle: 'How to suggest it', waysLead: 'Pick what suits you. All three are free and commit you to nothing.',
  ways: [
    ['Send the ready letter', 'Add your company and the HR person\'s name, then copy the letter or open it in e-mail or WhatsApp.', '#mektub'],
    ['Give us the contact', 'Tell us the company name and, if you know it, an HR contact. We do the rest and name you only with your permission.', '#biz-yazaq'],
    ['Share the overview', 'Send the one-page programme overview (PDF) to your manager or HR.', 'pdf'],
  ],
  letterEyebrow: 'Ready letter', letterTitle: 'Fill it in and send it', letterLead: 'The letter changes as you fill in the fields. Nothing is sent to us: the letter is prepared on your device only.',
  lName: 'Your name', lCompany: 'Company name', lHr: 'Who you are writing to', lOptional: 'optional', lTone: 'Letter type',
  tones: [['formal', 'Formal letter'], ['short', 'Short message']], lPreview: 'Letter text', lCopy: 'Copy text', lCopied: 'Copied',
  lEmail: 'Open in e-mail', lWhatsapp: 'Send on WhatsApp', lNote: 'The letter links to our page for employers, where HR finds prices and details.',
  lAlt: 'A woman writing a letter on her laptop in the office',
  letter: {
    formal: ({ name, company, hr, link }) => ({
      subject: 'Suggestion: the Anacan programme for employees',
      body: `${hr ? `Dear ${hr},` : 'Dear HR team,'}\n\nI have a suggestion. The Anacan app has a programme for employers: a daily companion for cycle tracking, pregnancy, maternity leave and the baby's first year.\n\nWhat it offers ${company || 'our company'}:\n• Premium is free for employees, the company covers the cost.\n• The company sees no health data, only overall numbers and an anonymous report.\n• Nothing to install: employees join with a company code or their work e-mail.\n• Dads can join too.\n\nDetails and request form: ${link}\n\nI would be grateful if you could consider adding this programme to our benefits package.\n\nKind regards,${sign(name)}`,
    }),
    short: ({ name, company, hr, link }) => ({
      subject: 'About the Anacan programme',
      body: `${hr ? `Hi ${hr}!` : 'Hi!'} The Anacan app has a programme for employers: Premium for employees during pregnancy, with a baby and when planning a family. The company pays and never sees health data. Could we consider it ${company ? `for ${company}` : 'here too'}? Details: ${link}${name ? `\n${name}` : ''}`,
    }),
  },
  companyEyebrow: 'What HR will see', companyTitle: 'Everything is ready for your company', companyLead: 'On our page for employers, HR will find:',
  companyAlt: 'An HR director reading a one-page overview at her desk',
  companyPoints: ['A company code, QR code and joining with a work e-mail', 'An HR dashboard with overall numbers and an anonymous report only', 'A ready PDF for the social responsibility (ESG) report', 'Ready texts and images for internal announcements', 'No system to install'],
  companyPrice: 'The basic package starts at ₼1.5 per employee per month (at least 50 places).', companyLink: 'Page for employers', pdfButton: 'Download the overview (PDF)',
  fatherEyebrow: 'For dads', fatherTitle: 'About to become a dad? You can suggest it too.',
  fatherText: 'The programme is not only for women employees. If your company joins, partner mode lets you follow your wife\'s pregnancy and your baby\'s development and be there at every stage.',
  fatherAlt: 'A young father in the office smiling at his phone', fatherCta: 'What dads get',
  formEyebrow: 'Let us write to them', formTitle: 'Tell us your company', formLead: 'Our team will contact your company\'s HR and present the programme. We will let you know how it goes.',
  formPoints: ['We name you only with your permission', 'Nothing to pay', 'When several colleagues write, the suggestion is stronger'],
  fName: 'Your name', fEmail: 'Your e-mail', fCompany: 'Company name', fSize: 'Approximate number of employees', fChoose: 'Not sure', sizes: [['1–49', '1–49'], ['50–249', '50–249'], ['250–999', '250–999'], ['1000+', '1000 or more']],
  fHr: 'HR contact', fHrPlaceholder: 'Name, e-mail or phone (if you know it)', fNote: 'Note',
  fShareName: 'You may tell the company my name', fSubmit: 'Send', fSending: 'Sending…',
  fConsent: 'By sending, you agree that your details are used only for this request.',
  sent: 'Thank you! We have your request. We will write to you after we talk to your company.',
  rateLimited: 'Too many requests. Please try again a little later or write to us directly.',
  fallback: 'The form did not send, so we opened your e-mail app with a ready message. Please send it.', mailSubject: 'Employee recommendation',
  mHr: 'HR contact', mShare: 'May name them to the company', mYes: 'Yes', mNo: 'No', mNote: 'Note',
  privacyTitle: 'Your data belongs to you.',
  privacyText: 'Even if your company joins the programme, nobody, including your employer, sees your notes about your cycle, pregnancy or baby.',
  privacyPoints: ['The company sees overall numbers only, groups under 10 people are hidden', 'Who joined is never shared with the company', 'Data is never sold or used for advertising'],
  faqEyebrow: 'Questions', faqTitle: 'Frequently asked questions',
  faq: [
    ['What will it cost me?', 'Nothing. The company pays for the programme, and this page is free too.'],
    ['Will my company know who suggested it?', 'If you send the ready letter yourself, yes, because it comes from you. If you use the form, we contact HR ourselves and name you only with your permission.'],
    ['Will my company see my health data?', 'No. The company sees overall numbers only: how many employees joined and an anonymous split for groups of at least 10 people. Your notes are never shown to your employer.'],
    ['I already pay for Premium. What happens?', 'When you join your company\'s programme, Premium is paid by the company. Your App Store or Google Play subscription does not stop on its own, so cancel it in the store if you wish.'],
    ['Our company is small. Can I still suggest it?', 'Yes. The basic package is for at least 50 places, and we agree terms for smaller teams separately. Fill in the form or write to info@anacan.az.'],
    ['What if the company says no?', 'You lose nothing and can keep using the free version of Anacan. If several colleagues suggest it, the company sees there is real interest.'],
    ['Who can join?', 'The company decides who joins. Usually it is women employees and dads. Joining is voluntary for every employee.'],
  ],
  endTitle: 'One letter can support the whole team.', endText: 'Take the ready letter or tell us your company.', endCta: 'Get the ready letter', endSecondary: 'Let us write to them',
};

export const BUSINESS_ASK_COPY: Record<BusinessLanguage, BusinessAskCopy> = { az: AZ, ru: RU, en: EN };
export const BUSINESS_ASK_META: Record<BusinessLanguage, readonly [string, string]> = {
  az: ['Şirkətinizə Anacan təklif edin', 'İşəgötürəniniz Anacan Premium-u sosial paketə əlavə edə bilər. Hazır məktubu götürün və ya insan resursları ilə biz danışaq. Sizə ödənişsiz və məxfi.'],
  ru: ['Предложите Anacan своей компании', 'Работодатель может добавить Anacan Premium в соцпакет. Возьмите готовое письмо или доверьте разговор с отделом кадров нам. Для вас бесплатно и конфиденциально.'],
  en: ['Suggest Anacan to your employer', 'Your employer can add Anacan Premium to your benefits. Take a ready letter or let us talk to HR for you. Free for you and fully private.'],
};
