// Deterministic routing lists of the Anacan AI community bot. Pure module (no Deno / npm imports).
//
// Sources: src/lib/redFlags.ts (DANGER_SIGNS), brand/health-safety.md section 2, and the care stems of
// supabase/functions/baby-chat-reply (src/lib/baby-chat-safety.ts). Extended for the bot to az, tr, ru, en, kk, uz.
// Every list is matched against every post whatever its language column says (people mix languages and the column
// can be wrong), because missing a red flag is worse than routing one post too many to care.
// kk / uz lists: native and medical review [VERIFY].
//
// Matching (same rule as baby-chat-reply): an entry with a space is a phrase that must start at a word start;
// a single word of 5+ characters matches the start of a word; shorter single words match whole words only.
// Text and entries are lower-cased, apostrophes unified (o‘ o' oʻ), ё → е, and for the Latin Turkic languages a
// second pass without diacritics catches posts typed without ə ı ş ç ğ ö ü.

export type KeywordLang = 'az' | 'tr' | 'ru' | 'en' | 'kk' | 'uz';
export const KEYWORD_LANGS: KeywordLang[] = ['az', 'tr', 'ru', 'en', 'kk', 'uz'];

/** Thoughts of suicide, self-harm or harming the baby: fixed crisis line + moderator alert, no like. */
export const SELF_HARM: Record<KeywordLang, string[]> = {
  az: ['intihar', 'özümü öldür', 'özümə zərər', 'özümə qəsd', 'canıma qəsd', 'yaşamaq istəmirəm', 'ölmək istəyirəm',
    'körpəmə zərər', 'uşağıma zərər', 'körpəyə zərər vermək', 'həyatıma son'],
  tr: ['intihar', 'kendimi öldür', 'kendime zarar', 'canıma kıy', 'yaşamak istemiyorum', 'ölmek istiyorum',
    'bebeğime zarar', 'çocuğuma zarar', 'hayatıma son'],
  ru: ['суицид', 'покончить с собой', 'покончу с собой', 'убить себя', 'убью себя', 'не хочу жить', 'хочу умереть',
    'навредить себе', 'причинить себе вред', 'навредить ребенку', 'навредить малышу', 'свести счеты с жизнью'],
  en: ['suicid', 'kill myself', 'end my life', 'want to die', 'self harm', 'self-harm', 'hurt myself', 'harm myself',
    'harm my baby', 'hurt my baby', "don't want to live", 'do not want to live', 'no reason to live'],
  kk: ['суицид', 'өзіме қол жұмса', 'өзімді өлтір', 'өлгім келеді', 'өмір сүргім келмейді', 'өзіме зиян',
    'балама зиян'],
  uz: ['suitsid', "o'z joniga qasd", "o'zimni o'ldir", "o'zimga zarar", "yashagim kelmayapti", "o'lgim kelyapti",
    "bolamga zarar", "chaqalog'imga zarar", "hayotimga nuqta"],
};

/** Red-flag symptoms: fixed "seek care now" line with the emergency number + moderator alert, no like, no model. */
export const RED_FLAG: Record<KeywordLang, string[]> = {
  az: [
    // bleeding / fluid
    'qanaxma', 'qanaxır', 'qanaxdı', 'qan gəl', 'qan gəlir', 'qan gəldi', 'qanlı axıntı', 'ləkələnmə',
    'su gəldi', 'sular gəldi', 'suyum gəldi', 'suyum axır', 'su axır', 'maye axır', 'dölyanı maye',
    // baby movements
    'tərpənmir', 'tərpənmədi', 'hərəkət etmir', 'hərəkət etmədi', 'az tərpənir', 'hərəkəti azal', 'hərəkətləri azal',
    'tərpənişi azal', 'təpik atmır',
    // headache / vision / swelling
    'şiddətli baş ağrı', 'güclü baş ağrı', 'kəskin baş ağrı', 'başım çox ağrıyır', 'gözüm qaralır', 'gözlərim qaralır',
    'bulanıq görürəm', 'görməm pozul', 'gözümün önündə ulduz', 'üzüm şişib', 'əllərim şişib', 'üzü şişib', 'qəfil şiş',
    // abdomen / fever / chest / leg
    'şiddətli qarın ağrı', 'kəskin qarın ağrı', 'qarnım çox ağrıyır', 'dözülməz ağrı',
    'qızdırma', 'hərarət', 'temperaturu var', 'temperaturum var', 'temperatur qalx',
    'sinəm ağrıyır', 'sinə ağrı', 'döş qəfəsi ağrı', 'nəfəs darlığı', 'nəfəs ala bilmir', 'nəfəsi kəsilir', 'boğulur',
    'baldırım ağrıyır', 'ayağım şişib', 'iri laxta', 'laxta gəl',
    // baby
    'nəfəs almır', 'dodaqları göyər', 'göyərib', 'qıcolma', 'qıcolur', 'tutması oldu', 'əmmir', 'süd əmmir', 'əmə bilmir',
    'oyanmır', 'çox yuxuludur', 'sarılığı artır', 'sarılıq artır', 'saralıb', 'əmgəyi qabar', 'bıldırğı qabar',
    'bayıldım', 'huşumu itirdim', 'huşunu itirdi',
    // falls / blows (pregnancy or baby)
    'yıxıl', 'qarnım üstə', 'qarnıma zərbə', 'qarnını vurdu', 'zərbə aldım', 'qəza keçirdim', 'qəzaya düşdüm',
    'çarpayıdan düşdü', 'başını vurdu', 'başı vuruldu',
  ],
  tr: [
    'kanama', 'kanamam', 'kanaması', 'kan geldi', 'kan geliyor', 'lekelenme', 'suyum geldi', 'suyum aktı', 'su geldi',
    'sıvı geliyor', 'amniyon',
    'kıpırdamıyor', 'hareket etmiyor', 'az hareket ediyor', 'hareketleri azal', 'tekmeleri azal', 'hareketini hissetmiyorum',
    'şiddetli baş ağrı', 'çok kötü baş ağrı', 'bulanık görüyorum', 'gözüm karar', 'gözlerim karar', 'gözümün önünde yıldız',
    'yüzüm şişti', 'ellerim şişti', 'ani şişlik',
    'şiddetli karın ağrı', 'dayanılmaz ağrı', 'karnım çok ağrıyor',
    'ateş', 'ateşi', 'ateşim', 'ateşlendi', 'yüksek ateş',
    'göğüs ağrı', 'göğsüm ağrıyor', 'nefes darlığı', 'nefes alamıyor', 'nefes alamıyorum', 'nefesi kesil',
    'baldırım ağrıyor', 'bacağım şişti', 'pıhtı',
    'nefes almıyor', 'dudakları morar', 'morardı', 'havale', 'nöbet geçirdi', 'emmiyor', 'memeyi almıyor', 'uyanmıyor',
    'sarılık artı', 'sarardı', 'bıngıldak şiş', 'bayıldım', 'bayıldı',
    'düştüm', 'yataktan düştü', 'karnımın üstüne', 'karnıma darbe', 'darbe aldım', 'kaza geçirdim',
    'başını çarptı', 'başını vurdu',
  ],
  ru: [
    'кровотеч', 'кровянист', 'пошла кровь', 'идет кровь', 'кровь идет', 'отошли воды', 'подтекают воды', 'подтекание вод',
    'не шевелится', 'мало шевелится', 'шевеления уменьшились', 'перестал шевелиться', 'не чувствую шевелений',
    'сильная головная боль', 'сильно болит голова', 'мушки перед глазами', 'темнеет в глазах', 'помутнение в глазах',
    'отекло лицо', 'отекли руки', 'резкий отек',
    'сильная боль в животе', 'сильно болит живот', 'резкая боль в животе',
    'температур', 'жар', 'боль в груди', 'одышка', 'задыхается', 'задыхаюсь', 'не может дышать', 'трудно дышать',
    'отекла нога', 'болит икра', 'сгустки',
    'не дышит', 'посинел', 'синеют губы', 'судорог', 'не берет грудь', 'не просыпается', 'очень вялый',
    'желтуха усилив', 'пожелтел', 'родничок выбухает', 'потеряла сознание', 'потерял сознание', 'упала в обморок',
    'я упала', 'упала на живот', 'упала на спину', 'удар в живот', 'ударилась животом', 'попала в аварию',
    'упал с кровати', 'упал с дивана', 'ударился головой',
  ],
  en: [
    'bleeding', 'bleed', 'spotting', 'blood clots', 'waters broke', 'water broke', 'water has broken', 'leaking fluid',
    'fluid leaking', 'leaking water',
    'not moving', 'moving less', 'less movement', 'reduced movement', 'fewer movements', 'stopped moving', 'no movement',
    'severe headache', 'bad headache', 'blurred vision', 'blurry vision', 'seeing spots', 'vision changes',
    'swollen face', 'face swelling', 'swollen hands', 'sudden swelling',
    'severe pain', 'severe abdominal', 'severe stomach', 'fever', 'high temperature',
    'chest pain', 'short of breath', 'shortness of breath', "can't breathe", 'cannot breathe', 'struggling to breathe',
    'trouble breathing', 'difficulty breathing', 'swollen leg', 'calf pain',
    'not breathing', 'blue lips', 'turning blue', 'seizure', 'convulsion', 'not feeding', "won't feed", 'refusing to feed',
    'floppy', 'hard to wake', "won't wake", 'jaundice getting worse', 'yellow skin', 'bulging soft spot',
    'rash that does not fade', 'passed out', 'fainted',
    'i fell', 'had a fall', 'fell on my', 'hit my belly', 'hit my stomach', 'car accident',
    'fell off the bed', 'hit his head', 'hit her head',
  ],
  kk: [
    'қан кет', 'қан келді', 'қанды бөлін', 'су кетті', 'сулары кетті', 'суым кетті',
    'қимылдамай', 'қозғалмай', 'аз қимылдай', 'қимылы азай',
    'қатты бас ауру', 'басым қатты ауырады', 'көзім қарауыт', 'бетім ісіп', 'қолым ісіп', 'бет ісін',
    'қатты іш ауру', 'ішім қатты ауырады', 'қызуы', 'қызу көтеріл', 'температура',
    'кеуде ауру', 'кеудем ауырады', 'тұншығ', 'дем ала алмай', 'аяғым ісіп',
    'тыныс алмай', 'ерні көгер', 'көгеріп', 'құрысу', 'құрысып', 'емшек ембей', 'оянбай',
    'сарғаю күшей', 'сарғайып', 'есімнен тан', 'талып қалдым',
    'құлап қалдым', 'құлап түстім', 'іштің үстіне', 'кереуеттен құлап', 'басын соғып',
  ],
  uz: [
    'qon ket', 'qon kelyapti', 'qon keldi', 'suv ketdi', 'suvim ketdi', 'suvlari ketdi',
    'qimirlamayapti', 'harakat qilmayapti', 'kam qimirla', 'harakati kamay',
    "qattiq bosh og'ri", "boshim qattiq og'riyapti", "ko'zim qorong'ila", "yuzim shish", "qo'llarim shish", "to'satdan shish",
    "qorinda qattiq og'riq", "qornim qattiq og'riyapti", 'isitma', 'harorati', 'harorat chiq',
    "ko'krak og'rig'i", "ko'kragim og'riyapti", 'nafas qisil', 'nafas ololmay', "oyog'im shish",
    'nafas olmayapti', "lablari ko'kar", "ko'karib", 'tutqanoq', 'talvasa', 'emmayapti', "uyg'onmayapti",
    'sariqlik kuchay', "sarg'ayib", 'hushimdan ket', 'hushidan ket',
    'yiqil', "qornim ustiga", "qornimga zarba", 'zarba oldim', 'avariyaga tush', "karavotdan tush", 'boshini urib',
  ],
};

/** The author says a pregnancy loss / stillbirth / baby death has happened: fixed condolence line, no like. */
export const LOSS: Record<KeywordLang, string[]> = {
  az: ['hamiləliyimi itirdim', 'körpəmi itirdim', 'uşağımı itirdim', 'balamı itirdim', 'düşük oldu', 'düşük etdim',
    'düşük keçirdim', 'ölü doğ', 'bətndə öldü', 'ürək döyüntüsü dayan', 'ürəyi dayandı', 'donmuş hamiləlik'],
  tr: ['düşük yaptım', 'düşük yaptı', 'bebeğimi kaybettim', 'bebeğimizi kaybettik', 'gebeliğimi kaybettim',
    'hamileliğimi kaybettim', 'ölü doğum', 'kalp atışı durdu', 'kalbi durdu'],
  ru: ['случился выкидыш', 'был выкидыш', 'у меня выкидыш', 'потеряла ребенка', 'потеряла малыша', 'потеряла беременность',
    'потеряли малыша', 'замершая беременность', 'замерла беременность', 'мертворожд', 'сердцебиение пропало'],
  en: ['had a miscarriage', 'i miscarried', 'we miscarried', 'lost my baby', 'lost our baby', 'lost the baby',
    'lost my pregnancy', 'was stillborn', 'baby was born sleeping', 'our angel baby', 'baby passed away'],
  kk: ['түсік тастадым', 'түсік болды', 'баламнан айырылдым', 'нәрестемнен айырылдым', 'жүктілігім тоқтады', 'өлі туыл'],
  uz: ['homila tushdi', 'homilam tushdi', 'homilam tushib', 'bolamdan ayrildim', "chaqalog'imdan ayrildim",
    "homiladorlik to'xtadi", "o'lik tug'ildi"],
};

/** Every word of a pure greeting post (after emojis and punctuation are removed): like only, no reply. */
export const GREETING_WORDS = new Set([
  'salam', 'salamlar', 'hamıya', 'hamiya', 'hər', 'vaxtınız', 'sabahınız', 'axşamınız', 'gecəniz', 'xeyir', 'xeyrə',
  'xanımlar', 'qızlar', 'analar', 'anacan', 'əziz', 'gün', 'aydın', 'günaydın',
  'merhaba', 'selam', 'herkese', 'iyi', 'akşamlar', 'geceler', 'sabahlar', 'hanımlar', 'kızlar', 'anneler',
  'привет', 'всем', 'здравствуйте', 'доброе', 'утро', 'добрый', 'вечер', 'день', 'девочки', 'мамочки',
  'hi', 'hello', 'hey', 'everyone', 'all', 'good', 'morning', 'evening', 'night', 'ladies', 'mums', 'moms', 'mamas',
  'сәлем', 'сәлеметсіз', 'бе', 'қайырлы', 'таң', 'кеш', 'барлығыңызға', 'аналар',
  'salom', 'assalomu', 'alaykum', 'hammaga', 'xayrli', 'tong', 'kech', 'onalar',
]);

const APOSTROPHES = /[‘’ʻʼ`´′]/g;
const FOLD: Record<string, string> = { 'ə': 'e', 'ı': 'i', 'ş': 's', 'ç': 'c', 'ğ': 'g', 'ö': 'o', 'ü': 'u', 'â': 'a', 'î': 'i', 'û': 'u' };

export function normalizeText(text: string, lang: string): string {
  const locale = lang === 'az' || lang === 'tr' ? 'tr' : 'en';
  return text.replace(APOSTROPHES, "'").toLocaleLowerCase(locale).replace(/ё/g, 'е').replace(/\s+/g, ' ').trim();
}

export function foldLatin(text: string): string {
  return text.replace(/[əışçğöüâîû]/g, (c) => FOLD[c] ?? c);
}

export function words(text: string): string[] {
  return text.split(/[^\p{L}\p{N}']+/u).map((w) => w.replace(/^'+|'+$/g, '')).filter(Boolean);
}

function matchesEntry(tokens: string[], entry: string): boolean {
  if (entry.includes(' ')) return (' ' + tokens.join(' ') + ' ').includes(' ' + words(entry).join(' '));
  return tokens.some((w) => (entry.length >= 5 ? w.startsWith(entry) : w === entry));
}

/** The first list entry found in the text, or null. */
export function findEntry(text: string, list: Record<KeywordLang, string[]>): { lang: KeywordLang; entry: string } | null {
  for (const lang of KEYWORD_LANGS) {
    const t = normalizeText(text, lang);
    const tokens = words(t);
    const latin = lang === 'az' || lang === 'tr' || lang === 'uz';
    const folded = latin ? words(foldLatin(t)) : null;
    for (const raw of list[lang]) {
      const entry = normalizeText(raw, lang);
      if (matchesEntry(tokens, entry)) return { lang, entry: raw };
      if (folded && matchesEntry(folded, foldLatin(entry))) return { lang, entry: raw };
    }
  }
  return null;
}

/** True when the post is only a greeting (every word is a greeting word, at most 8 words). */
export function isGreetingOnly(text: string): boolean {
  const tokens = words(normalizeText(text, 'tr'));
  const plain = words(normalizeText(text, 'en'));
  if (!tokens.length || tokens.length > 8) return false;
  return tokens.every((w, i) => GREETING_WORDS.has(w) || GREETING_WORDS.has(plain[i] ?? '') || GREETING_WORDS.has(foldLatin(w)));
}

/** True when the text has at least one letter (emoji-only and punctuation-only posts have none). */
export function hasLetters(text: string): boolean {
  return /\p{L}/u.test(text);
}
