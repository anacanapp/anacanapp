/* Anacan · Premium hədiyyə et (owner 2026-12-28).
   The giver picks 1 month or 1 year, personalises a gift card and pays with Epoint (AZN) through
   api.anacan.az/functions/v1/premium-gift. The bank returns to this page with ?order=…; the key that unlocks the code
   stays in this browser (localStorage), and the code is also e-mailed to the giver. The recipient enters the code in
   the app (Profil › Hədiyyə kodu) or opens app.anacan.az/h/<CODE>. */
(function () {
  'use strict';
  var API = 'https://api.anacan.az/functions/v1/premium-gift';
  var LANG = window.GIFT_LANG || 'az';
  var CONSENT = 'gift-terms-v1';
  var GLYPH = '/website/brand-glyph-coral.png';
  var THEMES = { coral: ['#ff8a6b', '#ff5a5f', '#e03d58'], night: ['#3b2f6e', '#231d45', '#15122c'], mint: ['#5fd3b8', '#23a88f', '#157a6c'], gold: ['#fff0c9', '#f6cf7d', '#e3a54b'] };

  var COPY = {
    az: {
      title: 'Premium hədiyyə et · Anacan', lang: 'Dil', eyebrow: 'Anacan Premium hədiyyə',
      h1a: 'Sevdiyiniz anaya', h1b: 'qayğı hədiyyə edin',
      lead: 'Hamiləlikdən körpənin ilk illərinə qədər hər gün yanında olan Anacan Premium. 1 ay və ya 1 il seçin, kartı bəzəyin, kodu dərhal göndərin.',
      trust: ['Kod dərhal gəlir', 'Bir dəfəlik ödəniş', '12 ay etibarlı'],
      s1: 'Müddəti seçin', s2: 'Kartı bəzəyin', s2h: 'Hamısı istəyə bağlıdır. Kartda görünəcək.', s3: 'Ödəniş',
      monthly: '1 ay', yearly: '1 il', perMonth: 'ayda', best: 'Ən sərfəli', once: 'bir dəfəlik',
      to: 'Kimə', toPh: 'Məsələn, Aynur', from: 'Kimdən', fromPh: 'Adınız', msg: 'Ürək sözləriniz', msgPh: 'Qısa, isti bir mesaj yazın…',
      ideas: ['Bu yolda yanındayam ❤️', 'Ən gözəl ana olacaqsan!', 'Balaca möcüzəniz üçün 🎀'],
      theme: 'Rəng', themeNames: { coral: 'Mərcan', night: 'Gecə', mint: 'Nanə', gold: 'Qızılı' },
      email: 'E-poçtunuz', emailPh: 'siz@nümunə.az', emailHint: 'kod bura da göndəriləcək',
      consent: 'Bu rəqəmsal hədiyyədir: kod ödənişdən dərhal sonra verilir. {terms} və {privacy} ilə razıyam.', terms: 'İstifadə şərtləri', privacy: 'Məxfilik siyasəti',
      pay: 'Ödə', secure: 'Epoint ilə təhlükəsiz kart ödənişi · Visa, Mastercard', preview: 'Kartın önizləməsi',
      forName: '{name} üçün', forYou: 'Sənin üçün', love: 'Sevgiylə, {name}', loveAnon: 'Sevgiylə', plan1: '1 ay Premium', plan12: '1 il Premium',
      stageNote: 'Ödənişdən sonra bu kartı kodla birlikdə şəkil kimi yükləyə və ya WhatsApp ilə göndərə bilərsiniz.',
      howT: 'Necə işləyir?',
      how: [['Seçin və ödəyin', 'Müddəti seçin, kartı bəzəyin, kartla ödəyin.'], ['Kodu göndərin', 'Kod və kart dərhal bu səhifədə görünür, e-poçtunuza da gəlir.'], ['Premium aktivləşir', 'Hədiyyə alan şəxs kodu tətbiqdə yazır, Premium dərhal açılır.']],
      perksT: 'Premium ilə nələr açılır?', perks: ['Limitsiz Anacan.AI', 'Partnyor rejimi və birgə alətlər', '30+ alətin hamısı, reklamsız', '21 dildə, istənilən cihazda'],
      faqT: 'Suallar',
      faq: [['Kodu necə aktivləşdirmək olar?', 'Anacan tətbiqində Profil › Hədiyyə kodu bölməsinə kodu yazmaq və ya hədiyyə linkini açmaq kifayətdir. Hesab yoxdursa, əvvəl qeydiyyatdan keçmək lazımdır.'],
        ['Kod nə qədər etibarlıdır?', 'Kod bir dəfə istifadə olunur və alındığı gündən 12 ay ərzində aktivləşdirilə bilər. Premium müddəti aktivləşdirildiyi gündən başlayır.'],
        ['Abunəlik avtomatik yenilənir?', 'Xeyr. Bu, bir dəfəlik ödənişdir: kart yadda saxlanmır, müddət bitəndə heç nə tutulmur.'],
        ['Qarşı tərəfin artıq abunəliyi varsa?', 'App Store və ya Google Play-də avtomatik yenilənən abunəliyi olan şəxs kodu həmin abunəlik bitəndən sonra aktivləşdirə bilər. Kod 12 ay gözləyir.'],
        ['Kodu itirsəm?', 'Kod ödəniş zamanı yazdığınız e-poçta da göndərilir. Tapmasanız, sifariş vaxtını yazaraq Anacan dəstək xidmətinə müraciət edin.']],
      footer: '© 2026 Anacan · anacan.az',
      errors: { invalid_email: 'E-poçt ünvanını yoxlayın.', consent_required: 'Davam etmək üçün şərtlərlə razılaşın.', invalid_giver_name: 'Adınız ən azı 2 hərf olmalıdır.',
        too_many_orders: 'Çox sayda cəhd oldu. Bir az sonra yenidən yoxlayın.', payments_unavailable: 'Kartla ödəniş hazırda əlçatan deyil. Bir az sonra yenidən yoxlayın.', generic: 'Ödənişi başlatmaq olmadı. Yenidən cəhd edin.' },
      unavailable: 'Kartla ödəniş tezliklə açılacaq.',
      waitT: 'Ödəniş təsdiqlənir…', waitP: 'Bir neçə saniyə çəkir. Səhifəni bağlamayın.',
      okT: 'Hədiyyəniz hazırdır!', okP: 'Kodu kartla birlikdə göndərin. Kod e-poçtunuza da göndərildi.', okPnoMail: 'Kodu kartla birlikdə göndərin.',
      copy: 'Kodu kopyala', copied: 'Kopyalandı', share: 'Paylaş', save: 'Şəkli yüklə', wa: 'WhatsApp',
      shareText: '🎁 Sənə Anacan Premium hədiyyə etdim ({plan})! Kod: {code}\nAktivləşdirmək üçün linki aç: {link}',
      howToT: 'Hədiyyəni alan nə etməlidir?', howTo: ['Anacan tətbiqini yükləyib daxil olsun.', 'Profil › Hədiyyə kodu bölməsinə kodu yazsın və ya linki açsın.', 'Premium dərhal aktivləşir.'],
      redeemed: 'Bu kod artıq aktivləşdirilib ✓',
      failT: 'Ödəniş alınmadı', failP: 'Kartdan pul tutulmayıb. Yenidən cəhd edə bilərsiniz.', retry: 'Yenidən cəhd et',
      lostT: 'Sifariş tapılmadı', lostP: 'Kod ödəniş zamanı yazdığınız e-poçta göndərilir. Orada tapa bilərsiniz.', back: 'Yeni hədiyyə',
      slowP: 'Təsdiq gecikir. Kod hazır olan kimi e-poçtunuza göndəriləcək; bu səhifəni sonra yeniləyə bilərsiniz.', newGift: 'Daha bir hədiyyə et',
      cardHow: 'Anacan tətbiqində Profil › Hədiyyə kodu', currency: '₼'
    },
    en: {
      title: 'Gift Premium · Anacan', lang: 'Language', eyebrow: 'Anacan Premium gift',
      h1a: 'Give a mum you love', h1b: 'the gift of care',
      lead: 'Anacan Premium supports her every day, from pregnancy through baby\u2019s first years. Pick 1 month or 1 year, decorate the card and send the code right away.',
      trust: ['Code arrives instantly', 'One-time payment', 'Valid for 12 months'],
      s1: 'Choose the length', s2: 'Decorate the card', s2h: 'All optional. Shown on the card.', s3: 'Payment',
      monthly: '1 month', yearly: '1 year', perMonth: 'per month', best: 'Best value', once: 'one-time',
      to: 'To', toPh: 'e.g. Aynur', from: 'From', fromPh: 'Your name', msg: 'Your message', msgPh: 'Write a short, warm note…',
      ideas: ['I\u2019m with you on this journey ❤️', 'You\u2019ll be the best mum!', 'For your little miracle 🎀'],
      theme: 'Colour', themeNames: { coral: 'Coral', night: 'Night', mint: 'Mint', gold: 'Gold' },
      email: 'Your e-mail', emailPh: 'you@example.com', emailHint: 'we\u2019ll send the code here too',
      consent: 'This is a digital gift: the code is issued right after payment. I agree to the {terms} and the {privacy}.', terms: 'Terms of use', privacy: 'Privacy policy',
      pay: 'Pay', secure: 'Secure card payment with Epoint · Visa, Mastercard', preview: 'Card preview',
      forName: 'For {name}', forYou: 'For you', love: 'With love, {name}', loveAnon: 'With love', plan1: '1 month of Premium', plan12: '1 year of Premium',
      stageNote: 'After payment you can download this card with the code as an image or send it on WhatsApp.',
      howT: 'How it works',
      how: [['Choose and pay', 'Pick the length, decorate the card, pay by card.'], ['Send the code', 'The code and card appear here at once and arrive by e-mail too.'], ['Premium starts', 'They enter the code in the app and Premium opens right away.']],
      perksT: 'What Premium unlocks', perks: ['Unlimited Anacan.AI', 'Partner mode and shared tools', 'All 30+ tools, ad-free', 'In 21 languages, on any device'],
      faqT: 'Questions',
      faq: [['How is the code activated?', 'In the Anacan app, enter it in Profile › Gift code, or open the gift link. New users sign up first.'],
        ['How long is the code valid?', 'It works once and can be activated within 12 months of purchase. The Premium period starts on activation.'],
        ['Does it renew automatically?', 'No. It is a one-time payment: the card is not saved and nothing is charged later.'],
        ['What if they already subscribe?', 'Someone with an auto-renewing App Store or Google Play subscription can activate the code after that subscription ends. The code waits 12 months.'],
        ['What if I lose the code?', 'It is also sent to the e-mail you enter at checkout. If you can\u2019t find it, contact Anacan support with the time of your order.']],
      footer: '© 2026 Anacan · anacan.az',
      errors: { invalid_email: 'Please check the e-mail address.', consent_required: 'Please accept the terms to continue.', invalid_giver_name: 'Your name needs at least 2 letters.',
        too_many_orders: 'Too many attempts. Please try again a little later.', payments_unavailable: 'Card payment is not available right now. Please try again later.', generic: 'Could not start the payment. Please try again.' },
      unavailable: 'Card payment opens soon.',
      waitT: 'Confirming payment…', waitP: 'This takes a few seconds. Please keep this page open.',
      okT: 'Your gift is ready!', okP: 'Send the code with the card. We also e-mailed it to you.', okPnoMail: 'Send the code with the card.',
      copy: 'Copy code', copied: 'Copied', share: 'Share', save: 'Save image', wa: 'WhatsApp',
      shareText: '🎁 I got you Anacan Premium ({plan})! Code: {code}\nOpen the link to activate: {link}',
      howToT: 'What does the recipient do?', howTo: ['Install the Anacan app and sign in.', 'Enter the code in Profile › Gift code, or open the link.', 'Premium starts right away.'],
      redeemed: 'This code has been activated ✓',
      failT: 'Payment did not go through', failP: 'Your card was not charged. You can try again.', retry: 'Try again',
      lostT: 'Order not found', lostP: 'The code is sent to the e-mail you entered at checkout. You can find it there.', back: 'New gift',
      slowP: 'Confirmation is taking longer. The code will be e-mailed to you as soon as it is ready; you can also refresh this page later.', newGift: 'Give another gift',
      cardHow: 'Anacan app › Profile › Gift code', currency: 'AZN'
    },
    ru: {
      title: 'Подарить Premium · Anacan', lang: 'Язык', eyebrow: 'Anacan Premium в подарок',
      h1a: 'Подарите любимой маме', h1b: 'заботу',
      lead: 'Anacan Premium рядом каждый день: от беременности до первых лет малыша. Выберите 1 месяц или 1 год, украсьте открытку и сразу отправьте код.',
      trust: ['Код приходит сразу', 'Разовая оплата', 'Действует 12 месяцев'],
      s1: 'Выберите срок', s2: 'Украсьте открытку', s2h: 'Всё по желанию. Будет на открытке.', s3: 'Оплата',
      monthly: '1 месяц', yearly: '1 год', perMonth: 'в месяц', best: 'Выгоднее всего', once: 'разово',
      to: 'Кому', toPh: 'Например, Айнур', from: 'От кого', fromPh: 'Ваше имя', msg: 'Ваши слова', msgPh: 'Напишите короткое тёплое пожелание…',
      ideas: ['Я рядом на этом пути ❤️', 'Ты будешь лучшей мамой!', 'Для вашего маленького чуда 🎀'],
      theme: 'Цвет', themeNames: { coral: 'Коралл', night: 'Ночь', mint: 'Мята', gold: 'Золото' },
      email: 'Ваш e-mail', emailPh: 'vy@primer.ru', emailHint: 'сюда тоже придёт код',
      consent: 'Это цифровой подарок: код выдаётся сразу после оплаты. Я согласен(на) с {terms} и {privacy}.', terms: 'Условиями использования', privacy: 'Политикой конфиденциальности',
      pay: 'Оплатить', secure: 'Безопасная оплата картой через Epoint · Visa, Mastercard', preview: 'Предпросмотр открытки',
      forName: 'Для {name}', forYou: 'Для тебя', love: 'С любовью, {name}', loveAnon: 'С любовью', plan1: '1 месяц Premium', plan12: '1 год Premium',
      stageNote: 'После оплаты открытку с кодом можно скачать как картинку или отправить в WhatsApp.',
      howT: 'Как это работает',
      how: [['Выберите и оплатите', 'Выберите срок, украсьте открытку, оплатите картой.'], ['Отправьте код', 'Код и открытка сразу появятся здесь и придут на e-mail.'], ['Premium включается', 'Получатель вводит код в приложении, Premium открывается сразу.']],
      perksT: 'Что открывает Premium', perks: ['Безлимитный Anacan.AI', 'Режим партнёра и общие инструменты', 'Все 30+ инструментов без рекламы', 'На 21 языке, на любом устройстве'],
      faqT: 'Вопросы',
      faq: [['Как активировать код?', 'В приложении Anacan введите его в разделе Профиль › Подарочный код или откройте ссылку. Новым пользователям нужно сначала зарегистрироваться.'],
        ['Сколько действует код?', 'Код используется один раз, активировать его можно в течение 12 месяцев с покупки. Срок Premium начинается с активации.'],
        ['Подписка продлевается сама?', 'Нет. Это разовая оплата: карта не сохраняется, позже ничего не списывается.'],
        ['Если у получателя уже есть подписка?', 'При автопродлеваемой подписке App Store или Google Play код можно активировать после её окончания. Код ждёт 12 месяцев.'],
        ['Если я потеряю код?', 'Код также отправляется на e-mail, указанный при оплате. Если не найдёте, напишите в поддержку Anacan и укажите время заказа.']],
      footer: '© 2026 Anacan · anacan.az',
      errors: { invalid_email: 'Проверьте адрес e-mail.', consent_required: 'Чтобы продолжить, примите условия.', invalid_giver_name: 'Имя должно быть не короче 2 букв.',
        too_many_orders: 'Слишком много попыток. Попробуйте чуть позже.', payments_unavailable: 'Оплата картой сейчас недоступна. Попробуйте позже.', generic: 'Не удалось начать оплату. Попробуйте ещё раз.' },
      unavailable: 'Оплата картой скоро откроется.',
      waitT: 'Подтверждаем оплату…', waitP: 'Это займёт несколько секунд. Не закрывайте страницу.',
      okT: 'Подарок готов!', okP: 'Отправьте код вместе с открыткой. Мы также прислали его вам на e-mail.', okPnoMail: 'Отправьте код вместе с открыткой.',
      copy: 'Скопировать код', copied: 'Скопировано', share: 'Поделиться', save: 'Скачать картинку', wa: 'WhatsApp',
      shareText: '🎁 Дарю тебе Anacan Premium ({plan})! Код: {code}\nОткрой ссылку, чтобы активировать: {link}',
      howToT: 'Что делать получателю?', howTo: ['Установить приложение Anacan и войти.', 'Ввести код в разделе Профиль › Подарочный код или открыть ссылку.', 'Premium включится сразу.'],
      redeemed: 'Этот код уже активирован ✓',
      failT: 'Оплата не прошла', failP: 'Деньги не списаны. Можно попробовать ещё раз.', retry: 'Попробовать снова',
      lostT: 'Заказ не найден', lostP: 'Код отправлен на e-mail, указанный при оплате. Найдите его там.', back: 'Новый подарок',
      slowP: 'Подтверждение задерживается. Код придёт на e-mail, как только будет готов; страницу можно обновить позже.', newGift: 'Подарить ещё',
      cardHow: 'Приложение Anacan › Профиль › Подарочный код', currency: 'AZN'
    },
    tr: {
      title: 'Premium hediye et · Anacan', lang: 'Dil', eyebrow: 'Anacan Premium hediye',
      h1a: 'Sevdiğiniz anneye', h1b: 'özen hediye edin',
      lead: 'Hamilelikten bebeğin ilk yıllarına kadar her gün yanında olan Anacan Premium. 1 ay ya da 1 yıl seçin, kartı süsleyin, kodu hemen gönderin.',
      trust: ['Kod hemen gelir', 'Tek seferlik ödeme', '12 ay geçerli'],
      s1: 'Süreyi seçin', s2: 'Kartı süsleyin', s2h: 'Hepsi isteğe bağlı. Kartta görünür.', s3: 'Ödeme',
      monthly: '1 ay', yearly: '1 yıl', perMonth: 'aylık', best: 'En avantajlı', once: 'tek seferlik',
      to: 'Kime', toPh: 'Örneğin Aynur', from: 'Kimden', fromPh: 'Adınız', msg: 'İçten sözleriniz', msgPh: 'Kısa, sıcak bir not yazın…',
      ideas: ['Bu yolda yanındayım ❤️', 'En güzel anne sen olacaksın!', 'Minik mucizeniz için 🎀'],
      theme: 'Renk', themeNames: { coral: 'Mercan', night: 'Gece', mint: 'Nane', gold: 'Altın' },
      email: 'E-postanız', emailPh: 'siz@ornek.com', emailHint: 'kod buraya da gönderilir',
      consent: 'Bu dijital bir hediyedir: kod ödemeden hemen sonra verilir. {terms} ve {privacy} metnini kabul ediyorum.', terms: 'Kullanım koşulları', privacy: 'Gizlilik politikası',
      pay: 'Öde', secure: 'Epoint ile güvenli kart ödemesi · Visa, Mastercard', preview: 'Kart önizlemesi',
      forName: '{name} için', forYou: 'Senin için', love: 'Sevgiyle, {name}', loveAnon: 'Sevgiyle', plan1: '1 ay Premium', plan12: '1 yıl Premium',
      stageNote: 'Ödemeden sonra bu kartı kodla birlikte resim olarak indirebilir ya da WhatsApp ile gönderebilirsiniz.',
      howT: 'Nasıl çalışır?',
      how: [['Seçin ve ödeyin', 'Süreyi seçin, kartı süsleyin, kartla ödeyin.'], ['Kodu gönderin', 'Kod ve kart hemen bu sayfada görünür, e-postanıza da gelir.'], ['Premium başlar', 'Hediye alan kişi kodu uygulamaya yazar, Premium hemen açılır.']],
      perksT: 'Premium ile neler açılır?', perks: ['Sınırsız Anacan.AI', 'Partner modu ve ortak araçlar', '30+ aracın tamamı, reklamsız', '21 dilde, her cihazda'],
      faqT: 'Sorular',
      faq: [['Kod nasıl etkinleştirilir?', 'Anacan uygulamasında Profil › Hediye kodu bölümüne kodu yazmak ya da hediye bağlantısını açmak yeterli. Hesabı olmayan önce kayıt olur.'],
        ['Kod ne kadar geçerli?', 'Kod bir kez kullanılır ve satın alındıktan sonra 12 ay içinde etkinleştirilebilir. Premium süresi etkinleştirildiği gün başlar.'],
        ['Otomatik yenilenir mi?', 'Hayır. Tek seferlik ödemedir: kart kaydedilmez, sonradan bir şey çekilmez.'],
        ['Karşı tarafın zaten aboneliği varsa?', 'App Store veya Google Play\u2019de otomatik yenilenen aboneliği olan kişi kodu o abonelik bittikten sonra etkinleştirebilir. Kod 12 ay bekler.'],
        ['Kodu kaybedersem?', 'Kod ödemede yazdığınız e-postaya da gönderilir. Bulamazsanız sipariş saatini belirterek Anacan destek ekibine yazın.']],
      footer: '© 2026 Anacan · anacan.az',
      errors: { invalid_email: 'E-posta adresini kontrol edin.', consent_required: 'Devam etmek için koşulları kabul edin.', invalid_giver_name: 'Adınız en az 2 harf olmalı.',
        too_many_orders: 'Çok fazla deneme oldu. Biraz sonra tekrar deneyin.', payments_unavailable: 'Kartla ödeme şu anda kullanılamıyor. Daha sonra tekrar deneyin.', generic: 'Ödeme başlatılamadı. Tekrar deneyin.' },
      unavailable: 'Kartla ödeme yakında açılacak.',
      waitT: 'Ödeme onaylanıyor…', waitP: 'Birkaç saniye sürer. Sayfayı kapatmayın.',
      okT: 'Hediyeniz hazır!', okP: 'Kodu kartla birlikte gönderin. Kod e-postanıza da gönderildi.', okPnoMail: 'Kodu kartla birlikte gönderin.',
      copy: 'Kodu kopyala', copied: 'Kopyalandı', share: 'Paylaş', save: 'Resmi indir', wa: 'WhatsApp',
      shareText: '🎁 Sana Anacan Premium hediye ettim ({plan})! Kod: {code}\nEtkinleştirmek için bağlantıyı aç: {link}',
      howToT: 'Hediyeyi alan ne yapmalı?', howTo: ['Anacan uygulamasını indirip giriş yapsın.', 'Profil › Hediye kodu bölümüne kodu yazsın ya da bağlantıyı açsın.', 'Premium hemen başlar.'],
      redeemed: 'Bu kod etkinleştirildi ✓',
      failT: 'Ödeme gerçekleşmedi', failP: 'Kartınızdan para çekilmedi. Tekrar deneyebilirsiniz.', retry: 'Tekrar dene',
      lostT: 'Sipariş bulunamadı', lostP: 'Kod ödemede yazdığınız e-postaya gönderilir. Orada bulabilirsiniz.', back: 'Yeni hediye',
      slowP: 'Onay gecikiyor. Kod hazır olur olmaz e-postanıza gönderilecek; bu sayfayı sonra yenileyebilirsiniz.', newGift: 'Bir hediye daha',
      cardHow: 'Anacan uygulaması › Profil › Hediye kodu', currency: 'AZN'
    }
  };
  var T = COPY[LANG] || COPY.az;
  document.title = T.title;

  var state = { plan: 'yearly', theme: 'coral', to: '', from: '', msg: '', email: '', consent: false, offer: null, busy: false };
  try { var saved = JSON.parse(sessionStorage.getItem('anacan_gift_draft') || 'null'); if (saved) ['plan', 'theme', 'to', 'from', 'msg', 'email'].forEach(function (k) { if (typeof saved[k] === 'string') state[k] = saved[k]; }); } catch (e) {}
  if (state.plan !== 'monthly' && state.plan !== 'yearly') state.plan = 'yearly';
  if (!THEMES[state.theme]) state.theme = 'coral';

  var $ = function (s, r) { return (r || document).querySelector(s); };
  var app = $('#app');
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function fill(s, o) { return String(s).replace(/\{(\w+)\}/g, function (_, k) { return o[k] == null ? '' : o[k]; }); }
  function money(n) { var v = Number(n); return (Math.round(v * 100) / 100).toFixed(2).replace(/\.00$/, ''); }
  function track(name, p) { try { window.anacanAnalytics && window.anacanAnalytics.track(name, Object.assign({ placement: 'premium_gift', lang: LANG }, p || {})); } catch (e) {} }
  function saveDraft() { try { sessionStorage.setItem('anacan_gift_draft', JSON.stringify({ plan: state.plan, theme: state.theme, to: state.to, from: state.from, msg: state.msg, email: state.email })); } catch (e) {} }

  var BOW = '<svg class="bow" viewBox="0 0 120 80" aria-hidden="true"><path d="M60 40C44 14 14 4 8 18c-6 14 22 26 52 22z"/><path d="M60 40c16-26 46-36 52-22 6 14-22 26-52 22z"/>' +
    '<path d="M56 42c-8 12-16 26-22 34l12-2 10-30zM64 42c8 12 16 26 22 34l-12-2-10-30z"/><ellipse class="k" cx="60" cy="40" rx="11" ry="10"/></svg>';

  function cardHtml(o) {
    var to = o.to ? fill(T.forName, { name: esc(o.to) }) : esc(T.forYou);
    var from = o.from ? fill(T.love, { name: esc(o.from) }) : esc(T.loveAnon);
    var plan = o.plan === 'monthly' ? T.plan1 : T.plan12;
    return '<div class="card" data-theme="' + esc(o.theme) + '" role="img" aria-label="' + esc(plan + (o.to ? '. ' + o.to : '')) + '">' +
      '<div class="dots"></div><div class="rib-v"></div><div class="rib-h"></div>' + BOW + '<div class="shine"></div>' +
      '<div class="in"><div class="mark"><img src="' + GLYPH + '" alt=""><span>Anacan <small>Premium</small></span></div>' +
      '<div class="chip">' + esc(plan) + '</div>' +
      '<div class="to">' + to + '</div>' + (o.msg ? '<div class="msg">' + esc(o.msg) + '</div>' : '') +
      '<div class="foot"><div class="from">' + from + '</div><div class="code' + (o.code ? '' : ' blur') + '">' + esc(o.code || 'HEDIYYE-••••••••') + '</div></div></div></div>';
  }

  function header() {
    var opts = [['az', 'Azərbaycanca'], ['en', 'English'], ['ru', 'Русский'], ['tr', 'Türkçe']].map(function (x) {
      return '<option value="' + x[0] + '"' + (x[0] === LANG ? ' selected' : '') + '>' + x[1] + '</option>'; }).join('');
    return '<header class="top"><a class="brand" href="https://anacan.az/"><img src="' + GLYPH + '" alt="">Anacan</a>' +
      '<label class="lang"><span class="sr">' + esc(T.lang) + '</span><select id="lang" aria-label="' + esc(T.lang) + '">' + opts + '</select></label></header>';
  }
  function footer() {
    return '<footer class="foot-site">' + esc(T.footer) + ' · <a href="https://anacan.az/terms" target="_blank" rel="noopener">' + esc(T.terms) + '</a> · <a href="https://anacan.az/privacy" target="_blank" rel="noopener">' + esc(T.privacy) + '</a></footer>';
  }
  function bindLang() {
    var sel = $('#lang'); if (!sel) return;
    sel.addEventListener('change', function (e) { var q = new URLSearchParams(location.search); q.set('lang', e.target.value); location.search = q.toString(); });
  }

  /* ───────── builder ───────── */
  function priceOf(plan) { var p = state.offer && state.offer.prices; return p ? p[plan] : null; }
  function wasOf(plan) { var w = state.offer && state.offer.was; return w ? w[plan] : null; }
  function planBtn(plan) {
    var price = priceOf(plan), was = wasOf(plan), cur = T.currency;
    var per = plan === 'yearly' && price ? '≈ ' + money(price / 12) + ' ' + cur + ' ' + T.perMonth : T.once;
    return '<button type="button" class="plan" role="radio" aria-checked="' + (state.plan === plan) + '" data-plan="' + plan + '">' +
      (plan === 'yearly' ? '<span class="badge">' + esc(T.best) + '</span>' : '') + '<span class="tick"></span>' +
      '<div class="name">' + esc(plan === 'yearly' ? T.yearly : T.monthly) + '</div>' +
      '<div class="price">' + (price ? money(price) + '<small>' + cur + '</small>' : '<span style="color:var(--faint)">—</span>') + (was && price && was > price ? '<span class="was">' + money(was) + ' ' + cur + '</span>' : '') + '</div>' +
      '<div class="per">' + esc(per) + '</div></button>';
  }

  function renderBuilder() {
    var price = priceOf(state.plan);
    var consent = esc(T.consent).replace('{terms}', '<a href="https://anacan.az/terms" target="_blank" rel="noopener">' + esc(T.terms) + '</a>')
      .replace('{privacy}', '<a href="https://anacan.az/privacy" target="_blank" rel="noopener">' + esc(T.privacy) + '</a>');
    app.innerHTML = header() +
      '<section class="hero"><div><span class="eyebrow"><i>🎁</i>' + esc(T.eyebrow) + '</span>' +
      '<h1>' + esc(T.h1a) + ' <em>' + esc(T.h1b) + '</em></h1><p class="lead">' + esc(T.lead) + '</p>' +
      '<ul class="trust">' + T.trust.map(function (x) { return '<li>' + esc(x) + '</li>'; }).join('') + '</ul></div>' +
      '<div class="hero-art" aria-hidden="true"><img class="gifts" src="/website/premium/hediyye/img/gifts.webp" alt="" width="560" height="480">' +
      '<img class="char" src="/website/characters/tumurcuq-welcome.webp" alt="" width="332" height="512">' +
      '<span class="spark" style="right:6%;top:4%">✦</span><span class="spark" style="left:18%;top:0;animation-delay:1.1s">✦</span><span class="spark" style="right:-2%;bottom:30%;animation-delay:2s;font-size:16px">✦</span></div></section>' +
      '<main class="wrap"><div class="builder">' +
      '<form class="panel" id="f" novalidate>' +
      '<div class="sect"><h2 class="step"><b>1</b>' + esc(T.s1) + '</h2><div class="plans" role="radiogroup" aria-label="' + esc(T.s1) + '">' + planBtn('monthly') + planBtn('yearly') + '</div></div>' +
      '<div class="sect"><h2 class="step"><b>2</b>' + esc(T.s2) + '</h2><p class="hint">' + esc(T.s2h) + '</p>' +
      '<div class="row2"><label class="field"><span>' + esc(T.to) + '</span><input id="to" maxlength="40" autocomplete="off" placeholder="' + esc(T.toPh) + '" value="' + esc(state.to) + '"></label>' +
      '<label class="field" id="from-f"><span>' + esc(T.from) + '</span><input id="from" maxlength="40" autocomplete="given-name" placeholder="' + esc(T.fromPh) + '" value="' + esc(state.from) + '"></label></div>' +
      '<label class="field"><span>' + esc(T.msg) + '<em id="cnt">' + state.msg.length + '/240</em></span><textarea id="msg" maxlength="240" placeholder="' + esc(T.msgPh) + '">' + esc(state.msg) + '</textarea></label>' +
      '<div class="ideas">' + T.ideas.map(function (x) { return '<button type="button" data-idea="' + esc(x) + '">' + esc(x) + '</button>'; }).join('') + '</div>' +
      '<div class="themes" role="radiogroup" aria-label="' + esc(T.theme) + '"><span>' + esc(T.theme) + '</span>' + Object.keys(THEMES).map(function (k) {
        var c = THEMES[k]; return '<button type="button" class="sw" role="radio" aria-checked="' + (state.theme === k) + '" data-theme="' + k + '" title="' + esc(T.themeNames[k]) + '" aria-label="' + esc(T.themeNames[k]) + '" style="background:linear-gradient(135deg,' + c[0] + ',' + c[2] + ')"></button>'; }).join('') + '</div></div>' +
      '<div class="sect"><h2 class="step"><b>3</b>' + esc(T.s3) + '</h2>' +
      '<label class="field" id="email-f"><span>' + esc(T.email) + '<em>' + esc(T.emailHint) + '</em></span><input id="email" type="email" inputmode="email" autocomplete="email" maxlength="254" placeholder="' + esc(T.emailPh) + '" value="' + esc(state.email) + '"></label>' +
      '<label class="check" id="consent-f"><input type="checkbox" id="consent"' + (state.consent ? ' checked' : '') + '><span>' + consent + '</span></label>' +
      '<button class="pay" id="pay" type="submit"' + (state.offer && state.offer.ready ? '' : ' disabled') + '>' +
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><rect x="4" y="10" width="16" height="11" rx="3"/><path d="M8 10V7a4 4 0 018 0v3"/></svg>' +
      '<span id="pay-t">' + (state.offer && !state.offer.ready ? esc(T.unavailable) : esc(T.pay) + (price ? ' · ' + money(price) + ' ' + T.currency : '')) + '</span></button>' +
      '<div class="secure">' + esc(T.secure) + '</div><div id="err"></div></div></form>' +
      '<aside class="stage"><p class="label">' + esc(T.preview) + '</p><div id="card">' + cardHtml(state) + '</div><p class="stage-note">' + esc(T.stageNote) + '</p></aside>' +
      '</div>' + infoHtml() + '</main>' + footer();
    bindLang(); bindBuilder();
  }

  function infoHtml() {
    var icons = ['✨', '💞', '🧰', '🌍'];
    return '<div class="info"><section class="how"><h2>' + esc(T.howT) + '</h2><ol class="steps">' + T.how.map(function (s) { return '<li><b>' + esc(s[0]) + '</b>' + esc(s[1]) + '</li>'; }).join('') + '</ol></section>' +
      '<section class="perks"><h2>' + esc(T.perksT) + '</h2><ul>' + T.perks.map(function (p, i) { return '<li><i>' + icons[i] + '</i>' + esc(p) + '</li>'; }).join('') + '</ul></section>' +
      '<section class="faq"><h2>' + esc(T.faqT) + '</h2>' + T.faq.map(function (q) { return '<details><summary>' + esc(q[0]) + '</summary><p>' + esc(q[1]) + '</p></details>'; }).join('') + '</section></div>';
  }

  function updateCard() { $('#card').innerHTML = cardHtml(state); saveDraft(); }
  function updatePay() {
    var t = $('#pay-t'); if (!t) return; var price = priceOf(state.plan);
    if (state.offer && !state.offer.ready) { t.textContent = T.unavailable; return; }
    t.textContent = T.pay + (price ? ' · ' + money(price) + ' ' + T.currency : '');
  }
  function bindBuilder() {
    app.querySelectorAll('.plan').forEach(function (b) { b.addEventListener('click', function () {
      state.plan = b.getAttribute('data-plan'); app.querySelectorAll('.plan').forEach(function (x) { x.setAttribute('aria-checked', String(x === b)); });
      updateCard(); updatePay(); track('gift_plan_selected', { plan: state.plan }); }); });
    app.querySelectorAll('.sw').forEach(function (b) { b.addEventListener('click', function () {
      state.theme = b.getAttribute('data-theme'); app.querySelectorAll('.sw').forEach(function (x) { x.setAttribute('aria-checked', String(x === b)); }); updateCard(); }); });
    ['to', 'from', 'msg', 'email'].forEach(function (id) { $('#' + id).addEventListener('input', function (e) {
      state[id] = e.target.value; if (id === 'msg') $('#cnt').textContent = state.msg.length + '/240'; if (id !== 'email') updateCard(); else saveDraft();
      var f = e.target.closest('.field'); if (f) f.classList.remove('bad'); }); });
    app.querySelectorAll('[data-idea]').forEach(function (b) { b.addEventListener('click', function () {
      state.msg = b.getAttribute('data-idea'); $('#msg').value = state.msg; $('#cnt').textContent = state.msg.length + '/240'; updateCard(); }); });
    $('#consent').addEventListener('change', function (e) { state.consent = e.target.checked; $('#consent-f').classList.remove('bad'); });
    $('#f').addEventListener('submit', submit);
  }

  function showErr(code) { $('#err').innerHTML = '<div class="err" role="alert">' + esc(T.errors[code] || T.errors.generic) + '</div>'; }
  function submit(e) {
    e.preventDefault(); if (state.busy) return;
    $('#err').innerHTML = '';
    var email = state.email.trim();
    if (!/^[^\s@]{1,64}@[^\s@]{1,190}\.[a-z]{2,24}$/i.test(email)) { $('#email-f').classList.add('bad'); $('#email').focus(); return showErr('invalid_email'); }
    if (state.from.trim() && state.from.trim().length < 2) { $('#from-f').classList.add('bad'); $('#from').focus(); return showErr('invalid_giver_name'); }
    if (!state.consent) { $('#consent-f').classList.add('bad'); return showErr('consent_required'); }
    state.busy = true; var btn = $('#pay'); btn.disabled = true;
    track('gift_checkout_started', { plan: state.plan, theme: state.theme, has_message: !!state.msg.trim() });
    fetch(API, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({
      plan: state.plan, email: email, giver_name: state.from.trim(), recipient_name: state.to.trim(), message: state.msg.trim(),
      theme: state.theme, language: LANG, consent: CONSENT }) })
      .then(function (r) { return r.json().catch(function () { return {}; }); })
      .then(function (res) {
        if (!res || !res.checkout_url || !res.order_id || !res.key) throw new Error((res && res.error) || 'generic');
        try { localStorage.setItem('anacan_gift_' + res.order_id, res.key); } catch (x) {}
        location.href = res.checkout_url;
      })
      .catch(function (err) { state.busy = false; btn.disabled = false; showErr(err && err.message); track('gift_checkout_failed', { error: String(err && err.message || 'generic').slice(0, 40) }); });
  }

  /* ───────── after payment ───────── */
  var params = new URLSearchParams(location.search);
  var orderId = params.get('order');

  function shell(inner) { app.innerHTML = header() + '<main class="result">' + inner + '</main>' + footer(); bindLang(); }
  function toast(t) { var el = $('.toast') || document.body.appendChild(Object.assign(document.createElement('div'), { className: 'toast' })); el.textContent = t; el.classList.add('on'); clearTimeout(el._t); el._t = setTimeout(function () { el.classList.remove('on'); }, 1800); }
  function confetti() {
    var box = document.body.appendChild(Object.assign(document.createElement('div'), { className: 'confetti' }));
    var colors = ['#ff5a5f', '#ffb14e', '#5fd3b8', '#8f6ad8', '#ffd0cc'];
    for (var i = 0; i < 90; i++) { var c = document.createElement('i'); c.style.left = Math.random() * 100 + 'vw'; c.style.background = colors[i % colors.length];
      c.style.animationDuration = 2.4 + Math.random() * 2.2 + 's'; c.style.animationDelay = Math.random() * .8 + 's'; c.style.transform = 'rotate(' + Math.random() * 180 + 'deg)'; box.appendChild(c); }
    setTimeout(function () { box.remove(); }, 6000);
  }
  function newGiftUrl() { return location.pathname + '?lang=' + LANG; }

  function renderWait(slow) {
    shell('<div class="spinner" role="status"></div><h1>' + esc(T.waitT) + '</h1><p class="lead">' + esc(slow ? T.slowP : T.waitP) + '</p>');
  }
  function renderFail() {
    shell('<div class="state-ico">💳</div><h1>' + esc(T.failT) + '</h1><p class="lead">' + esc(T.failP) + '</p><a class="btn-line" href="' + newGiftUrl() + '">' + esc(T.retry) + '</a>');
  }
  function renderLost() {
    shell('<div class="state-ico">✉️</div><h1>' + esc(T.lostT) + '</h1><p class="lead">' + esc(T.lostP) + '</p><a class="btn-line" href="' + newGiftUrl() + '">' + esc(T.back) + '</a>');
  }
  function renderDone(o) {
    var data = { plan: o.plan, theme: THEMES[o.theme] ? o.theme : 'coral', to: o.recipient_name || '', from: o.giver_name || '', msg: o.message || '', code: o.code };
    var planName = o.plan === 'monthly' ? T.plan1 : T.plan12;
    var text = fill(T.shareText, { plan: planName, code: o.code, link: o.link });
    shell('<span class="eyebrow"><i>🎁</i>' + esc(planName) + '</span><h1>' + esc(T.okT) + '</h1><p class="lead">' + esc(o.emailed ? T.okP : T.okPnoMail) + '</p>' +
      cardHtml(data) + (o.redeemed ? '<p class="mailnote">' + esc(T.redeemed) + '</p>' : '') +
      '<div class="actions"><button class="primary" id="copy"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><rect x="9" y="9" width="11" height="11" rx="2.5"/><path d="M5 15V6a2 2 0 012-2h9"/></svg>' + esc(T.copy) + '</button>' +
      '<a class="wa" id="wa" href="https://wa.me/?text=' + encodeURIComponent(text) + '" target="_blank" rel="noopener"><svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 2a10 10 0 00-8.6 15.1L2 22l5-1.3A10 10 0 1012 2zm5.3 14.2c-.2.6-1.3 1.2-1.8 1.2-.5.1-1 .2-3.3-.7-2.8-1.1-4.5-4-4.7-4.2-.1-.2-1.1-1.5-1.1-2.9s.7-2 1-2.3c.2-.3.5-.3.7-.3h.5c.2 0 .4 0 .6.5l.8 2c.1.2.1.4 0 .5l-.4.6-.4.4c-.1.1-.3.3-.1.6.2.3.8 1.3 1.7 2.1 1.2 1 2.1 1.3 2.4 1.5.3.1.5.1.6-.1l.9-1c.2-.3.4-.2.6-.1l1.9.9c.3.1.5.2.5.3.1.1.1.6-.1 1.2z"/></svg>' + esc(T.wa) + '</a>' +
      '<button class="soft" id="save"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 4v11m0 0l-4-4m4 4l4-4M5 20h14"/></svg>' + esc(T.save) + '</button>' +
      (navigator.share ? '<button class="soft" id="share" style="grid-column:1/-1"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 15V3m0 0L8 7m4-4l4 4M5 12v7a2 2 0 002 2h10a2 2 0 002-2v-7"/></svg>' + esc(T.share) + '</button>' : '') + '</div>' +
      '<div class="howto"><b>' + esc(T.howToT) + '</b><ol>' + T.howTo.map(function (x) { return '<li>' + esc(x) + '</li>'; }).join('') + '</ol></div>' +
      '<a class="btn-line" href="' + newGiftUrl() + '">' + esc(T.newGift) + '</a>');
    $('#copy').addEventListener('click', function () {
      var done = function () { toast(T.copied); track('gift_code_copied'); };
      if (navigator.clipboard) navigator.clipboard.writeText(o.code).then(done, function () { legacyCopy(o.code); done(); }); else { legacyCopy(o.code); done(); }
    });
    $('#wa').addEventListener('click', function () { track('gift_shared', { via: 'whatsapp' }); });
    $('#save').addEventListener('click', function () { cardPng(data).then(function (blob) { var a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = 'anacan-hediyye-' + o.code + '.png'; document.body.appendChild(a); a.click(); a.remove(); track('gift_card_saved'); }); });
    var sh = $('#share'); if (sh) sh.addEventListener('click', function () {
      cardPng(data).then(function (blob) {
        var file = new File([blob], 'anacan-hediyye.png', { type: 'image/png' });
        var payload = { title: 'Anacan Premium', text: text };
        if (navigator.canShare && navigator.canShare({ files: [file] })) payload.files = [file];
        return navigator.share(payload);
      }).then(function () { track('gift_shared', { via: 'native' }); }, function () {});
    });
  }
  function legacyCopy(t) { var x = document.createElement('textarea'); x.value = t; x.style.position = 'fixed'; x.style.opacity = '0'; document.body.appendChild(x); x.select(); try { document.execCommand('copy'); } catch (e) {} x.remove(); }

  /* The card as a 1080×1350 PNG (fits WhatsApp and Instagram), drawn on a canvas so it needs no extra library. */
  function loadImg(src) { return new Promise(function (ok) { var i = new Image(); i.onload = function () { ok(i); }; i.onerror = function () { ok(null); }; i.src = src; }); }
  function cardPng(d) {
    return Promise.all([loadImg(GLYPH), document.fonts && document.fonts.ready]).then(function (r) {
      var glyph = r[0], W = 1080, H = 1350, cv = document.createElement('canvas'); cv.width = W; cv.height = H; var g = cv.getContext('2d');
      var c = THEMES[d.theme] || THEMES.coral, dark = d.theme === 'gold';
      var bg = g.createLinearGradient(0, 0, W, H); bg.addColorStop(0, '#fff6f2'); bg.addColorStop(1, '#ffe3dc'); g.fillStyle = bg; g.fillRect(0, 0, W, H);
      g.fillStyle = '#ff5a5f'; g.globalAlpha = .08; for (var i = 0; i < 40; i++) { g.beginPath(); g.arc((i * 211) % W, (i * 337) % H, 3 + (i % 5), 0, 7); g.fill(); } g.globalAlpha = 1;
      var x = 90, y = 250, w = 900, h = 570, rad = 54;
      function rr(px, py, pw, ph, pr) { g.beginPath(); g.moveTo(px + pr, py); g.arcTo(px + pw, py, px + pw, py + ph, pr); g.arcTo(px + pw, py + ph, px, py + ph, pr); g.arcTo(px, py + ph, px, py, pr); g.arcTo(px, py, px + pw, py, pr); g.closePath(); }
      g.save(); g.translate(W / 2, y + h / 2); g.rotate(-0.02); g.translate(-W / 2, -(y + h / 2));
      g.shadowColor = 'rgba(160,40,60,.35)'; g.shadowBlur = 60; g.shadowOffsetY = 30; rr(x, y, w, h, rad);
      var cg = g.createLinearGradient(x, y, x + w, y + h); cg.addColorStop(0, c[0]); cg.addColorStop(.48, c[1]); cg.addColorStop(1, c[2]); g.fillStyle = cg; g.fill();
      g.shadowColor = 'transparent'; g.save(); rr(x, y, w, h, rad); g.clip();
      var rib = dark ? ['#ff6f6a', '#e2444f'] : (d.theme === 'night' ? ['#f3d48e', '#cfa452'] : ['#ffe1a6', '#f5c56b']);
      g.fillStyle = rib[0]; g.fillRect(x + w * 0.70, y, w * 0.09, h); g.fillRect(x, y + h * 0.335, w, h * 0.085);
      g.fillStyle = rib[1]; g.fillRect(x + w * 0.70, y, 6, h); g.fillRect(x + w * 0.79 - 6, y, 6, h);
      var bx = x + w * 0.745, by = y + h * 0.377; g.lineWidth = 6; g.strokeStyle = rib[1];
      [[-1, 1], [1, -1]].forEach(function (sd) { g.fillStyle = rib[0]; g.beginPath(); g.moveTo(bx, by); g.lineTo(bx + sd[0] * 46, by + 110); g.lineTo(bx + sd[0] * 18, by + 96); g.closePath(); g.fill(); g.stroke();
        g.beginPath(); g.ellipse(bx + sd[0] * 58, by - 26, 62, 32, sd[1] * -0.5, 0, 7); g.fill(); g.stroke(); });
      g.fillStyle = rib[1]; g.beginPath(); g.ellipse(bx, by, 28, 25, 0, 0, 7); g.fill(); g.restore();
      var ink = dark ? '#3a2a17' : '#ffffff', sub = dark ? 'rgba(58,42,23,.75)' : 'rgba(255,255,255,.85)';
      var px = x + 60, F = 'Jakarta, system-ui, sans-serif';
      if (glyph) { var tc = document.createElement('canvas'); tc.width = 64; tc.height = 64; var tg = tc.getContext('2d'); tg.drawImage(glyph, 0, 0, 64, 64); tg.globalCompositeOperation = 'source-in'; tg.fillStyle = ink; tg.fillRect(0, 0, 64, 64); g.drawImage(tc, px, y + 52, 52, 52); }
      g.fillStyle = ink; g.font = '800 34px ' + F; g.textBaseline = 'middle'; g.fillText('Anacan', px + 66, y + 80);
      var aw = g.measureText('Anacan ').width; g.globalAlpha = .78; g.fillText('Premium', px + 66 + aw, y + 80); g.globalAlpha = 1;
      var plan = (d.plan === 'monthly' ? T.plan1 : T.plan12).toLocaleUpperCase(LANG === 'az' || LANG === 'tr' ? 'tr' : LANG); g.font = '800 22px ' + F; var pw = g.measureText(plan).width + 36;
      g.fillStyle = dark ? 'rgba(58,42,23,.12)' : 'rgba(255,255,255,.22)'; rr(px, y + 128, pw, 44, 22); g.fill(); g.fillStyle = ink; g.fillText(plan, px + 18, y + 151);
      var to = d.to ? fill(T.forName, { name: d.to }) : T.forYou; g.font = '800 66px ' + F; g.textBaseline = 'alphabetic';
      var lines = wrap(g, to, w * 0.56).slice(0, 2), ty = y + 345;
      lines.forEach(function (l, k) { g.fillText(l, px, ty + k * 72); });
      if (d.msg) { g.fillStyle = sub; g.font = 'italic 500 30px JakartaItalic, ' + F; wrap(g, d.msg.replace(/\n+/g, ' '), w * 0.56).slice(0, lines.length > 1 ? 1 : 2).forEach(function (l, k) { g.fillText(l, px, ty + (lines.length - 1) * 72 + 54 + k * 40); }); }
      g.fillStyle = sub; g.font = '700 28px ' + F; g.fillText(d.from ? fill(T.love, { name: d.from }) : T.loveAnon, px, y + h - 58);
      g.font = '800 34px ui-monospace, Menlo, Consolas, monospace'; var code = d.code || '', cw = g.measureText(code).width + 44;
      g.fillStyle = dark ? '#3a2a17' : 'rgba(255,255,255,.96)'; rr(x + w - 60 - cw, y + h - 100, cw, 64, 18); g.fill();
      g.fillStyle = dark ? '#fff3d8' : '#2f2a2c'; g.textBaseline = 'middle'; g.fillText(code, x + w - 60 - cw + 22, y + h - 67);
      g.restore();
      g.textAlign = 'center'; g.textBaseline = 'alphabetic'; g.fillStyle = '#2f2a2c'; g.font = '800 54px ' + F; g.fillText('🎁', W / 2, 150);
      g.font = '800 40px ' + F; g.fillText(d.plan === 'monthly' ? T.plan1 : T.plan12, W / 2, 205);
      g.fillStyle = '#7d7173'; g.font = '600 30px ' + F; g.fillText(T.cardHow, W / 2, 940);
      g.fillStyle = '#2f2a2c'; g.font = '800 46px ui-monospace, Menlo, Consolas, monospace'; g.fillText(code, W / 2, 1010);
      g.fillStyle = '#ff5a5f'; g.font = '700 30px ' + F; g.fillText('app.anacan.az/h/' + code, W / 2, 1075);
      g.fillStyle = '#b3a6a6'; g.font = '600 24px ' + F; g.fillText('anacan.az', W / 2, 1290);
      return new Promise(function (ok) { cv.toBlob(ok, 'image/png'); });
    });
  }
  function wrap(g, text, max) {
    var words = String(text).split(/\s+/), lines = [], cur = '';
    words.forEach(function (wd) { var t = cur ? cur + ' ' + wd : wd; if (g.measureText(t).width > max && cur) { lines.push(cur); cur = wd; } else cur = t; });
    if (cur) lines.push(cur); return lines;
  }

  function poll() {
    var key = null; try { key = localStorage.getItem('anacan_gift_' + orderId); } catch (e) {}
    if (!key || !/^[0-9a-f-]{36}$/i.test(orderId)) return renderLost();
    var started = Date.now(), slow = false;
    renderWait(false);
    (function tick() {
      fetch(API + '?order=' + encodeURIComponent(orderId) + '&k=' + encodeURIComponent(key), { cache: 'no-store' })
        .then(function (r) { if (r.status === 404) return { status: 'lost' }; return r.json(); })
        .then(function (o) {
          if (o.status === 'paid' && o.code) { renderDone(o); confetti(); track('gift_paid_viewed', { plan: o.plan }); return; }
          if (o.status === 'failed') return renderFail();
          if (o.status === 'lost') return renderLost();
          if (Date.now() - started > 120000) return renderWait(true);
          if (!slow && Date.now() - started > 20000) { slow = true; renderWait(true); }
          setTimeout(tick, slow ? 5000 : 2500);
        })
        .catch(function () { if (Date.now() - started > 120000) return renderWait(true); setTimeout(tick, 5000); });
    })();
  }

  if (orderId) {
    if (params.get('odenis') === 'xeta') renderFail(); else poll();
  } else {
    renderBuilder();
    fetch(API, { cache: 'no-store' }).then(function (r) { return r.json(); }).then(function (o) {
      state.offer = o && o.ready ? o : { ready: false }; renderBuilder();
    }, function () { state.offer = { ready: false }; renderBuilder(); });
  }
})();
