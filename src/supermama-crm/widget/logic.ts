// Pure parts of the website request form (tested in widget.test.ts).

export type WidgetLang = 'az' | 'ru' | 'en';

type WidgetKeys = 'title' | 'intro' | 'name' | 'phone' | 'email' | 'service' | 'any_service' | 'contact' | 'call' | 'whatsapp' | 'time'
  | 'morning' | 'afternoon' | 'evening' | 'any' | 'message' | 'consent' | 'send' | 'sending' | 'done' | 'disclaimer'
  | 'err_phone' | 'err_name' | 'err_email' | 'err_consent' | 'err_rate' | 'err_off' | 'err_generic' | 'err_frame' | 'powered';
export type WidgetText = Record<WidgetKeys, string>;

export const WIDGET_TEXT: Record<WidgetLang, WidgetText> = {
  az: {
    title: 'Supermama-ya müraciət', intro: 'Nömrənizi yazın, komandamız sizə zəng edəcək və ya WhatsApp-da yazacaq.',
    name: 'Adınız', phone: 'Telefon', email: 'E-poçt (istəyə görə)', service: 'Xidmət', any_service: 'Hələ bilmirəm',
    contact: 'Necə əlaqə saxlayaq?', call: 'Zəng', whatsapp: 'WhatsApp', time: 'Rahat vaxt',
    morning: 'Səhər', afternoon: 'Gündüz', evening: 'Axşam', any: 'Fərq etməz', message: 'Qısa qeyd (istəyə görə)',
    consent: 'Adımın və telefon nömrəmin bu müraciətə cavab vermək üçün Supermama-ya ötürülməsinə razıyam. Məlumatlar Anacan tətbiqində saxlanılır.',
    send: 'Göndər', sending: 'Göndərilir…', done: 'Təşəkkür edirik! Supermama komandası tezliklə sizinlə əlaqə saxlayacaq.',
    disclaimer: 'Bu forma tibbi yardım üçün deyil. Təcili halda 103 və ya 112 nömrəsinə zəng edin.',
    err_phone: 'Telefon nömrəsini yoxlayın.', err_name: 'Adınızı yazın.', err_email: 'E-poçtu yoxlayın.', err_consent: 'Razılıq qutusunu işarələyin.',
    err_rate: 'Çox sayda müraciət göndərilib. Bir az sonra yenidən cəhd edin.', err_off: 'Forma hazırda bağlıdır. Supermama ilə telefonla əlaqə saxlayın.',
    err_generic: 'Göndərilmədi. Yenidən cəhd edin.', err_frame: 'Bu forma yalnız Supermama saytında işləyir.', powered: 'Anacan ilə',
  },
  ru: {
    title: 'Заявка в Supermama', intro: 'Оставьте номер: команда перезвонит или напишет в WhatsApp.',
    name: 'Имя', phone: 'Телефон', email: 'E-mail (необязательно)', service: 'Услуга', any_service: 'Пока не знаю',
    contact: 'Как с вами связаться?', call: 'Звонок', whatsapp: 'WhatsApp', time: 'Удобное время',
    morning: 'Утро', afternoon: 'День', evening: 'Вечер', any: 'Не важно', message: 'Комментарий (необязательно)',
    consent: 'Даю согласие на передачу имени и номера телефона в Supermama для ответа на эту заявку. Данные хранятся в приложении Anacan.',
    send: 'Отправить', sending: 'Отправка…', done: 'Спасибо! Команда Supermama скоро свяжется с вами.',
    disclaimer: 'Эта форма не для медицинской помощи. В экстренном случае звоните 103 или 112.',
    err_phone: 'Проверьте номер телефона.', err_name: 'Укажите имя.', err_email: 'Проверьте e-mail.', err_consent: 'Отметьте согласие.',
    err_rate: 'Слишком много заявок. Попробуйте позже.', err_off: 'Форма сейчас недоступна. Позвоните в Supermama.',
    err_generic: 'Не удалось отправить. Попробуйте ещё раз.', err_frame: 'Эта форма работает только на сайте Supermama.', powered: 'с Anacan',
  },
  en: {
    title: 'Request a call from Supermama', intro: 'Leave your number and the team will call you or message you on WhatsApp.',
    name: 'Your name', phone: 'Phone', email: 'Email (optional)', service: 'Service', any_service: 'Not sure yet',
    contact: 'How should we contact you?', call: 'Call', whatsapp: 'WhatsApp', time: 'Best time',
    morning: 'Morning', afternoon: 'Afternoon', evening: 'Evening', any: 'Any time', message: 'Short note (optional)',
    consent: 'I agree that my name and phone number are passed to Supermama to answer this request. The data is stored by the Anacan app.',
    send: 'Send', sending: 'Sending…', done: 'Thank you! The Supermama team will contact you soon.',
    disclaimer: 'This form is not for medical help. In an emergency call 103 or 112.',
    err_phone: 'Please check the phone number.', err_name: 'Please enter your name.', err_email: 'Please check the email.', err_consent: 'Please tick the consent box.',
    err_rate: 'Too many requests. Please try again later.', err_off: 'The form is closed right now. Please call Supermama.',
    err_generic: 'Could not send. Please try again.', err_frame: 'This form only works on the Supermama website.', powered: 'with Anacan',
  },
};

export function widgetLang(search: string): WidgetLang {
  const lang = new URLSearchParams(search).get('lang');
  return lang === 'ru' || lang === 'en' ? lang : 'az';
}

/** The page that frames the form must be one of the partner's saved sites (or super.anacan.az itself). */
export function framingAllowed(parentOrigin: string | null, isTop: boolean, allowed: readonly string[], self = 'https://super.anacan.az'): boolean {
  if (isTop) return true;
  if (!parentOrigin) return false;
  return parentOrigin === self || allowed.includes(parentOrigin);
}

/** Origin of the framing page: ancestorOrigins where the browser has it, else the referrer's origin. */
export function parentOriginOf(ancestorOrigins: ArrayLike<string> | undefined, referrer: string): string | null {
  if (ancestorOrigins && ancestorOrigins.length > 0) return ancestorOrigins[0];
  try { return referrer ? new URL(referrer).origin : null; } catch { return null; }
}

export function widgetErrorText(code: string | undefined, t: WidgetText): string {
  switch (code) {
    case 'phone': return t.err_phone;
    case 'name': return t.err_name;
    case 'email': return t.err_email;
    case 'consent': return t.err_consent;
    case 'rate_limited': return t.err_rate;
    case 'off': return t.err_off;
    default: return t.err_generic;
  }
}
