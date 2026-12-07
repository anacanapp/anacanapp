import { WEBSITE_LANGUAGE_CODES_ALL, isWebsiteLanguage, type WebsiteLanguageCode } from '../lib/app-languages.ts';
import detailRoutes from './detail-routes.json' with {type:'json'};
import { findNews, isNewsLanguage, NEWS_LANGUAGES, newsIn, newsTranslation, type NewsLanguage } from './news';
import { isToolPage, resolveToolRoute, toolAlternatePath, toolSitePath, type ToolPage } from './tools/tool-routes';

export const WEBSITE_ORIGIN = 'https://anacan.az';
export const WEBSITE_PREVIEW_PREFIX = '/site';
export const APP_STORE_URL = 'https://apps.apple.com/us/app/anacan/id6758301924';
export const GOOGLE_PLAY_URL = 'https://play.google.com/store/apps/details?id=com.atlasoon.anacan';
export const DETAIL_PAGES=['cycle','pregnancy','motherhood','partner','memories','ai','community','health'] as const;
export type DetailPage=typeof DETAIL_PAGES[number];
/** Azerbaijani-only shop pages (PDF books, cakes); they exist only under /az/. */
export const SHOP_PAGES=['books','cakes'] as const;
export type ShopPage=typeof SHOP_PAGES[number];
export const SHOP_SLUGS: Record<ShopPage,string> = { books:'kitablar', cakes:'tortlar' };
export const isShopPage=(kind:string):kind is ShopPage=>(SHOP_PAGES as readonly string[]).includes(kind);
/** Azerbaijani-only corporate page for employers (Anacan iş yerində): /az/biznes/. */
export const BUSINESS_SLUG='biznes';
/** The business page exists in az, ru and en only (/az/biznes/, /ru/biznes/, /en/business/). */
export const BUSINESS_SLUGS={az:'biznes',ru:'biznes',en:'business'} as const;
export type BusinessLanguage=keyof typeof BUSINESS_SLUGS;
export const isBusinessLanguage=(language:string):language is BusinessLanguage=>Object.prototype.hasOwnProperty.call(BUSINESS_SLUGS,language);
export const businessLanguage=(language:string):BusinessLanguage=>isBusinessLanguage(language)?language:'az';
/** Employee page under the business page: "Suggest Anacan to your employer" (/az/biznes/sirketinize-teklif-edin/ …). */
export const BUSINESS_ASK_SLUGS={az:'sirketinize-teklif-edin',ru:'predlozhite-kompanii',en:'suggest-to-your-employer'} as const;
export type BusinessPage='business'|'businessAsk';
export const isBusinessPage=(kind:string):kind is BusinessPage=>kind==='business'||kind==='businessAsk';
/** News in az and en (data in news.ts): list /az/xeberler/ and /en/news/, detail /<lang>/<list>/<localized-slug>/.
 * Other languages have no news pages; an item without a translation exists only in Azerbaijani. */
export const NEWS_SLUG='xeberler';
export const NEWS_SLUGS: Record<NewsLanguage,string> = { az:NEWS_SLUG, en:'news' };
export type NewsPage='news'|'newsArticle';
export const isNewsPage=(kind:string):kind is NewsPage=>kind==='news'||kind==='newsArticle';
/** Pages that exist only under /az/ (no other-language alternates): the shop and the business page. */
export const isAzOnlyPage=(kind:string)=>isShopPage(kind);
const newsLanguage=(language:WebsiteLanguageCode):NewsLanguage=>isNewsLanguage(language)?language:'az';
/** News alternates: the list in every news language, an item only in the languages it is translated into. */
function newsAlternate(route: WebsiteRoute, language: WebsiteLanguageCode): string | undefined {
  if (!isNewsLanguage(language)) return undefined;
  if (route.kind === 'news') return sitePath(language, 'news');
  const item = isNewsLanguage(route.language) ? findNews(route.slug, route.language) : undefined;
  const target = item && newsTranslation(item, language);
  return target ? sitePath(language, 'newsArticle', target.slug) : undefined;
}
/** Sitemap rows for the news pages, shaped like toolSitemapEntries(); x-default is the Azerbaijani page. */
export function newsSitemapEntries() {
  const entries: Array<{language:NewsLanguage;path:string;updated:string;alternates:Array<{code:string;path:string}>}> = [];
  const add = (route: WebsiteRoute, updated: string) => {
    const alternates = NEWS_LANGUAGES.flatMap(code => { const path = newsAlternate(route, code); return path ? [{code, path}] : []; });
    const xDefault = alternates.find(item => item.code === 'az');
    entries.push({language:route.language as NewsLanguage, path:routePath(route), updated, alternates:[...alternates, ...(xDefault ? [{code:'x-default', path:xDefault.path}] : [])]});
  };
  for (const language of NEWS_LANGUAGES) {
    const items = newsIn(language);
    if (!items.length) continue;
    add({language, kind:'news'}, items[0].date);
    for (const item of items) add({language, kind:'newsArticle', slug:item.slug}, item.date);
  }
  return entries;
}
/** Tool pages (baby names in enabled languages, AZ dekret calculator): see tools/tool-routes.ts. */
export { isToolPage, type ToolPage };
/** Free health calculators in every website language (texts in calc-content/, never copy JSON keys). */
export const CALC_PAGES=['pregnancyWeight','conception','periodCalendar','babyGrowth'] as const;
export type CalcPage=typeof CALC_PAGES[number];
export const isCalcPage=(kind:string):kind is CalcPage=>(CALC_PAGES as readonly string[]).includes(kind);
export type WebsitePage = ShopPage | BusinessPage | NewsPage | ToolPage | CalcPage | 'home' | 'journal' | 'tools' | 'ovulation' | 'dueDate' | 'symptoms' | 'features' | 'faq' | 'editorial' | 'contact' | 'download' | 'privacy' | 'terms' | 'simulator' | 'article' | 'notFound' | DetailPage;
export type StaticPage = Exclude<WebsitePage, 'home' | 'article' | 'notFound' | ShopPage | BusinessPage | NewsPage | ToolPage>;
type CoreStaticPage=Exclude<StaticPage,DetailPage|CalcPage>;

/** Public URLs are a published contract, independent of translated UI copy. */
const CORE_PAGE_SLUGS: Record<WebsiteLanguageCode, Record<CoreStaticPage, string>> = {
  az: { editorial:'redaksiya',journal:'jurnal',tools:'kalkulyatorlar',ovulation:'ovulyasiya-kalkulyatoru',dueDate:'dogus-tarixi-kalkulyatoru',symptoms:'hamilelik-elametleri',features:'anacan-tetbiqi',faq:'tez-tez-verilen-suallar',contact:'elaqe',download:'yukle',privacy:'mexfilik-siyaseti',terms:'istifade-sertleri',simulator:'ata-simulyatoru' },
  en: { editorial:'editorial-team',journal:'journal',tools:'calculators',ovulation:'ovulation-calculator',dueDate:'due-date-calculator',symptoms:'pregnancy-symptoms',features:'anacan-app',faq:'frequently-asked-questions',contact:'contact',download:'download',privacy:'privacy-policy',terms:'terms-of-use',simulator:'partner-readiness-quiz' },
  tr: { editorial:'editoryal-ekip',journal:'gunluk',tools:'hesaplayicilar',ovulation:'yumurtlama-hesaplayici',dueDate:'dogum-tarihi-hesaplayici',symptoms:'hamilelik-belirtileri',features:'anacan-uygulamasi',faq:'sik-sorulan-sorular',contact:'iletisim',download:'indir',privacy:'gizlilik-politikasi',terms:'kullanim-kosullari',simulator:'babaliga-hazirlik-testi' },
  ru: { editorial:'редакция',journal:'журнал',tools:'калькуляторы',ovulation:'калькулятор-овуляции',dueDate:'калькулятор-даты-родов',symptoms:'симптомы-беременности',features:'приложение-anacan',faq:'частые-вопросы',contact:'контакты',download:'скачать',privacy:'политика-конфиденциальности',terms:'условия-использования',simulator:'тест-готовности-партнёра' },
  de: { editorial:'redaktion',journal:'magazin',tools:'rechner',ovulation:'eisprungrechner',dueDate:'geburtsterminrechner',symptoms:'schwangerschaftsanzeichen',features:'anacan-anwendung',faq:'haeufige-fragen',contact:'kontakt',download:'herunterladen',privacy:'datenschutzerklaerung',terms:'nutzungsbedingungen',simulator:'partner-vorbereitungstest' },
  ar: { editorial:'فريق-التحرير',journal:'المجلة',tools:'الحاسبات',ovulation:'حاسبة-التبويض',dueDate:'حاسبة-موعد-الولادة',symptoms:'أعراض-الحمل',features:'تطبيق-anacan',faq:'الأسئلة-الشائعة',contact:'تواصل-معنا',download:'تحميل',privacy:'سياسة-الخصوصية',terms:'شروط-الاستخدام',simulator:'اختبار-استعداد-الشريك' },
  ka: { editorial:'რედაქცია',journal:'ჟურნალი',tools:'კალკულატორები',ovulation:'ოვულაციის-კალკულატორი',dueDate:'მშობიარობის-თარიღის-კალკულატორი',symptoms:'ორსულობის-სიმპტომები',features:'anacan-აპლიკაცია',faq:'ხშირად-დასმული-კითხვები',contact:'კონტაქტი',download:'ჩამოტვირთვა',privacy:'კონფიდენციალურობის-პოლიტიკა',terms:'გამოყენების-პირობები',simulator:'პარტნიორის-მზადყოფნის-ტესტი' },
  kk: { editorial:'редакция',journal:'журнал',tools:'калькуляторлар',ovulation:'овуляция-калькуляторы',dueDate:'босану-күнінің-калькуляторы',symptoms:'жүктілік-белгілері',features:'anacan-қосымшасы',faq:'жиі-қойылатын-сұрақтар',contact:'байланыс',download:'жүктеу',privacy:'құпиялық-саясаты',terms:'пайдалану-шарттары',simulator:'серіктестің-дайындығын-тексеру' },
  uz: { editorial:'tahririyat',journal:'jurnal',tools:'kalkulyatorlar',ovulation:'ovulyatsiya-kalkulyatori',dueDate:'tugruq-sanasi-kalkulyatori',symptoms:'homiladorlik-belgilari',features:'anacan-ilovasi',faq:'kop-soraladigan-savollar',contact:'aloqa',download:'yuklab-olish',privacy:'maxfiylik-siyosati',terms:'foydalanish-shartlari',simulator:'sherik-tayyorgarligi-testi' },
  zh: { editorial:'编辑团队',journal:'健康杂志',tools:'计算工具',ovulation:'排卵期计算器',dueDate:'预产期计算器',symptoms:'怀孕症状',features:'anacan应用',faq:'常见问题',contact:'联系我们',download:'下载应用',privacy:'隐私政策',terms:'使用条款',simulator:'伴侣准备测试' },
  id: { editorial:'tim-redaksi',journal:'jurnal',tools:'kalkulator',ovulation:'kalkulator-ovulasi',dueDate:'kalkulator-tanggal-persalinan',symptoms:'gejala-kehamilan',features:'aplikasi-anacan',faq:'pertanyaan-umum',contact:'hubungi-kami',download:'unduh',privacy:'kebijakan-privasi',terms:'syarat-penggunaan',simulator:'kuis-kesiapan-pasangan' },
  fr: { editorial:'equipe-editoriale',journal:'journal',tools:'calculateurs',ovulation:'calculateur-ovulation',dueDate:'calculateur-date-accouchement',symptoms:'symptomes-grossesse',features:'application-anacan',faq:'questions-frequentes',contact:'nous-contacter',download:'telecharger',privacy:'politique-confidentialite',terms:'conditions-utilisation',simulator:'quiz-preparation-partenaire' },
  es: { editorial:'equipo-editorial',journal:'revista',tools:'calculadoras',ovulation:'calculadora-ovulacion',dueDate:'calculadora-fecha-parto',symptoms:'sintomas-embarazo',features:'aplicacion-anacan',faq:'preguntas-frecuentes',contact:'contacto',download:'descargar',privacy:'politica-privacidad',terms:'condiciones-uso',simulator:'test-preparacion-pareja' },
  pt: { editorial:'equipe-editorial',journal:'revista',tools:'calculadoras',ovulation:'calculadora-ovulacao',dueDate:'calculadora-data-parto',symptoms:'sintomas-gravidez',features:'aplicacao-anacan',faq:'perguntas-frequentes',contact:'contactos',download:'descarregar',privacy:'politica-privacidade',terms:'termos-utilizacao',simulator:'teste-preparacao-parceiro' },
  vi: { editorial:'ban-bien-tap',journal:'tap-chi',tools:'cong-cu-tinh',ovulation:'tinh-ngay-rung-trung',dueDate:'tinh-ngay-du-sinh',symptoms:'dau-hieu-mang-thai',features:'ung-dung-anacan',faq:'cau-hoi-thuong-gap',contact:'lien-he',download:'tai-ung-dung',privacy:'chinh-sach-bao-mat',terms:'dieu-khoan-su-dung',simulator:'kiem-tra-san-sang-lam-cha' },
  hi: { editorial:'संपादकीय-टीम',journal:'पत्रिका',tools:'कैलकुलेटर',ovulation:'ओव्यूलेशन-कैलकुलेटर',dueDate:'प्रसव-तिथि-कैलकुलेटर',symptoms:'गर्भावस्था-के-लक्षण',features:'anacan-ऐप',faq:'अक्सर-पूछे-जाने-वाले-सवाल',contact:'संपर्क',download:'डाउनलोड',privacy:'गोपनीयता-नीति',terms:'उपयोग-की-शर्तें',simulator:'साथी-की-तैयारी-क्विज़' },
  ja: { editorial:'編集部',journal:'ジャーナル',tools:'計算ツール',ovulation:'排卵日計算',dueDate:'出産予定日計算',symptoms:'妊娠の兆候',features:'anacanアプリ',faq:'よくある質問',contact:'お問い合わせ',download:'ダウンロード',privacy:'プライバシーポリシー',terms:'利用規約',simulator:'パートナー準備クイズ' },
  ko: { editorial:'편집팀',journal:'저널',tools:'계산기',ovulation:'배란일-계산기',dueDate:'출산예정일-계산기',symptoms:'임신-증상',features:'anacan-앱',faq:'자주-묻는-질문',contact:'문의하기',download:'다운로드',privacy:'개인정보-처리방침',terms:'이용약관',simulator:'파트너-준비-퀴즈' },
  pl: { editorial:'redakcja',journal:'poradnik',tools:'kalkulatory',ovulation:'kalkulator-owulacji',dueDate:'kalkulator-terminu-porodu',symptoms:'objawy-ciazy',features:'aplikacja-anacan',faq:'czesto-zadawane-pytania',contact:'kontakt',download:'pobierz',privacy:'polityka-prywatnosci',terms:'warunki-korzystania',simulator:'test-gotowosci-partnera' },
  nl: { editorial:'redactie',journal:'magazine',tools:'rekentools',ovulation:'ovulatiecalculator',dueDate:'uitgerekende-datum-berekenen',symptoms:'zwangerschapssymptomen',features:'anacan-applicatie',faq:'veelgestelde-vragen',contact:'contact',download:'downloaden',privacy:'privacybeleid',terms:'gebruiksvoorwaarden',simulator:'partner-voorbereidingsquiz' },
  sv: { editorial:'redaktion',journal:'magasin',tools:'kalkylatorer',ovulation:'agglossningskalkylator',dueDate:'berakna-forlossningsdatum',symptoms:'graviditetssymtom',features:'anacan-appen',faq:'vanliga-fragor',contact:'kontakt',download:'ladda-ner',privacy:'integritetspolicy',terms:'anvandarvillkor',simulator:'partnerforberedelse-test' },
};
/** Published ASCII URLs of the free calculators added on 2026-11-10; keep them stable. */
const CALC_PAGE_SLUGS: Record<WebsiteLanguageCode, Record<CalcPage, string>> = {
  az: { pregnancyWeight:'hamilelikde-ceki-artimi-kalkulyatoru',conception:'mayalanma-tarixi-kalkulyatoru',periodCalendar:'aybasi-teqvimi',babyGrowth:'korpe-boy-ceki-persentili' },
  en: { pregnancyWeight:'pregnancy-weight-gain-calculator',conception:'conception-date-calculator',periodCalendar:'period-calendar',babyGrowth:'baby-growth-percentile-calculator' },
  tr: { pregnancyWeight:'hamilelikte-kilo-alma-hesaplayici',conception:'dollenme-tarihi-hesaplayici',periodCalendar:'adet-takvimi',babyGrowth:'bebek-persentil-hesaplayici' },
  ru: { pregnancyWeight:'kalkulyator-nabora-vesa-pri-beremennosti',conception:'kalkulyator-daty-zachatiya',periodCalendar:'kalendar-menstruatsiy',babyGrowth:'kalkulyator-percentiley-rebenka' },
  de: { pregnancyWeight:'gewichtszunahme-schwangerschaft-rechner',conception:'empfaengnisrechner',periodCalendar:'periodenkalender',babyGrowth:'perzentilenrechner-baby' },
  ar: { pregnancyWeight:'hasibat-ziyadat-alwazn-fi-alhaml',conception:'hasibat-tarikh-alikhsab',periodCalendar:'taqwim-aldawra-alshahriya',babyGrowth:'hasibat-numuw-altifl' },
  ka: { pregnancyWeight:'orsulobisas-tsonis-matebis-kalkulatori',conception:'chasakhvis-tarighis-kalkulatori',periodCalendar:'menstruatsiis-kalendari',babyGrowth:'bavshvis-zrdis-pertsentili' },
  kk: { pregnancyWeight:'zhuktilik-kezindegi-salmak-kalkulyatory',conception:'uryktanu-kunin-kalkulyatory',periodCalendar:'etekkir-kuntizbesi',babyGrowth:'bala-osuinin-percentil-kalkulyatory' },
  uz: { pregnancyWeight:'homiladorlikda-vazn-ortishi-kalkulyatori',conception:'uruglanish-sanasi-kalkulyatori',periodCalendar:'hayz-taqvimi',babyGrowth:'chaqaloq-osish-persentili-kalkulyatori' },
  zh: { pregnancyWeight:'yunqi-tizhong-zengzhang-jisuanqi',conception:'shouyun-riqi-jisuanqi',periodCalendar:'yuejing-zhouqi-rili',babyGrowth:'yinger-shengzhang-baifenwei-jisuanqi' },
  id: { pregnancyWeight:'kalkulator-kenaikan-berat-badan-hamil',conception:'kalkulator-tanggal-pembuahan',periodCalendar:'kalender-menstruasi',babyGrowth:'kalkulator-persentil-pertumbuhan-bayi' },
  fr: { pregnancyWeight:'calculateur-prise-de-poids-grossesse',conception:'calculateur-date-conception',periodCalendar:'calendrier-regles',babyGrowth:'calculateur-percentile-croissance-bebe' },
  es: { pregnancyWeight:'calculadora-aumento-peso-embarazo',conception:'calculadora-fecha-concepcion',periodCalendar:'calendario-menstrual',babyGrowth:'calculadora-percentiles-bebe' },
  pt: { pregnancyWeight:'calculadora-aumento-peso-gravidez',conception:'calculadora-data-concecao',periodCalendar:'calendario-menstrual',babyGrowth:'calculadora-percentis-bebe' },
  vi: { pregnancyWeight:'tinh-tang-can-khi-mang-thai',conception:'tinh-ngay-thu-thai',periodCalendar:'lich-kinh-nguyet',babyGrowth:'tinh-bach-phan-vi-tang-truong-cua-be' },
  hi: { pregnancyWeight:'garbhavastha-vajan-badhne-ka-calculator',conception:'garbhadharan-tithi-calculator',periodCalendar:'period-calendar',babyGrowth:'shishu-vikas-percentile-calculator' },
  ja: { pregnancyWeight:'ninshin-taiju-zoka-keisan',conception:'jutaibi-keisan',periodCalendar:'seiribi-calendar',babyGrowth:'akachan-seicho-percentile-keisan' },
  ko: { pregnancyWeight:'imsin-chejung-jeungga-gyesangi',conception:'sujeongil-gyesangi',periodCalendar:'saengri-jugi-dallyeok',babyGrowth:'agi-seongjang-baekbunwi-gyesangi' },
  pl: { pregnancyWeight:'kalkulator-przyrostu-masy-ciala-w-ciazy',conception:'kalkulator-daty-poczecia',periodCalendar:'kalendarz-miesiaczkowy',babyGrowth:'kalkulator-centyli-dziecka' },
  nl: { pregnancyWeight:'gewichtstoename-zwangerschap-berekenen',conception:'conceptiedatum-berekenen',periodCalendar:'menstruatiekalender',babyGrowth:'groeipercentiel-baby-berekenen' },
  sv: { pregnancyWeight:'viktokning-graviditet-kalkylator',conception:'befruktningsdatum-kalkylator',periodCalendar:'menskalender',babyGrowth:'tillvaxtpercentil-barn-kalkylator' },
};
export const PAGE_SLUGS=Object.fromEntries(WEBSITE_LANGUAGE_CODES_ALL.map(code=>[code,{...CORE_PAGE_SLUGS[code],...detailRoutes[code],...CALC_PAGE_SLUGS[code]}])) as Record<WebsiteLanguageCode,Record<StaticPage,string>>;

export interface ArticleRoute { id: string; legacySlug: string; slugs: Partial<Record<WebsiteLanguageCode, string>> }
export interface WebsiteRoute { language: WebsiteLanguageCode; kind: WebsitePage; articleId?: string; slug?: string; page?: number }
export function sitePath(language: WebsiteLanguageCode, kind: WebsitePage = 'home', slug?: string, page = 1): string {
  if (kind === 'home') return `/${language}/`;
  if (kind === 'article') {
    if (!validWebsiteSlug(slug)) throw new Error('WEBSITE_ARTICLE_SLUG_REQUIRED');
    return `/${language}/${encodeURIComponent(slug)}/`;
  }
  if (kind === 'notFound') return `/${language}/404/`;
  if (isShopPage(kind)) return `/az/${SHOP_SLUGS[kind]}/`;
  if (kind === 'business') { const code = businessLanguage(language); return `/${code}/${BUSINESS_SLUGS[code]}/`; }
  if (kind === 'businessAsk') { const code = businessLanguage(language); return `/${code}/${BUSINESS_SLUGS[code]}/${BUSINESS_ASK_SLUGS[code]}/`; }
  if (kind === 'news') { const code = newsLanguage(language); return `/${code}/${NEWS_SLUGS[code]}/`; }
  if (kind === 'newsArticle') {
    if (!validWebsiteSlug(slug)) throw new Error('WEBSITE_NEWS_SLUG_REQUIRED');
    const code = newsLanguage(language);
    return `/${code}/${NEWS_SLUGS[code]}/${encodeURIComponent(slug)}/`;
  }
  if (isToolPage(kind)) return toolSitePath(language, kind, slug);
  const segment = encodeURIComponent(PAGE_SLUGS[language][kind]);
  return `/${language}/${segment}/${kind === 'journal' && page > 1 ? page + '/' : ''}`;
}
export function validWebsiteSlug(value: unknown): value is string {
  return typeof value === 'string' && !!value.length && value.length <= 220 && value !== '.' && value !== '..'
    && !/[\s/\\\u0000-\u001f<>?#]/u.test(value);
}
export function localizedSlug(title: string): string {
  const normalized=title.normalize('NFKD').toLowerCase().replace(/(\p{Script=Latin})\p{M}+/gu, '$1')
    .replace(/[ə]/g, 'e').replace(/[ı]/g, 'i').replace(/[ß]/g, 'ss').replace(/[’'`]/g, '')
    .replace(/[^\p{L}\p{M}\p{N}]+/gu, '-').replace(/^-+|-+$/g, '').normalize('NFC');
  const encoder=new TextEncoder();let slug='',bytes=0;
  for(const character of normalized){const size=encoder.encode(character).length;if(bytes+size>180)break;slug+=character;bytes+=size;}
  if(slug.length<normalized.length&&slug.lastIndexOf('-')>slug.length*.65)slug=slug.slice(0,slug.lastIndexOf('-'));
  return slug.replace(/-+$/g,'');
}
export function routePath(route: WebsiteRoute) { return sitePath(route.language, route.kind, route.slug, route.page); }
export function alternateRoute(route: WebsiteRoute, language: WebsiteLanguageCode, article?: ArticleRoute): string | undefined {
  if (route.kind === 'article') return article?.slugs[language] ? sitePath(language, 'article', article.slugs[language]) : undefined;
  if (isNewsPage(route.kind)) return newsAlternate(route, language);
  if (isAzOnlyPage(route.kind)) return language === 'az' ? sitePath('az', route.kind, route.slug) : undefined;
  if (isBusinessPage(route.kind)) return isBusinessLanguage(language) ? sitePath(language, route.kind) : undefined;
  if (isToolPage(route.kind)) return toolAlternatePath(route, language);
  return sitePath(language, route.kind, undefined, route.page);
}
export function previewPrefix(pathname: string): string { return /^\/site(?:\/|$)/.test(pathname) ? WEBSITE_PREVIEW_PREFIX : ''; }
export function resolveWebsiteRoute(pathname: string, articles: readonly ArticleRoute[] = []): { route: WebsiteRoute; redirect?: string } {
  const prefix = previewPrefix(pathname);
  const raw = pathname.slice(prefix.length) || '/';
  let segments: string[];
  try { segments = raw.split('/').filter(Boolean).map(value => decodeURIComponent(value)); }
  catch { return { route: { language:'az', kind:'notFound' } }; }
  if (!segments.length) return { route:{ language:'az', kind:'home' }, redirect:sitePath('az') };
  const oldPage: Record<string, StaticPage> = { blog:'journal',contact:'contact',faq:'faq',privacy:'privacy',terms:'terms',app:'download',
    'ovulyasiya-kalkulyatoru':'ovulation','hamilelik-elamtleri':'symptoms','hamilelik-elametleri':'symptoms','ata-simulyatoru':'simulator',
    'due-date-calculator':'dueDate','ovulation-calculator':'ovulation','pregnancy-symptoms':'symptoms' };
  let language: WebsiteLanguageCode = isWebsiteLanguage(segments[0]) ? segments[0] : 'az';
  const hasLanguage = isWebsiteLanguage(segments[0]);
  const rest = hasLanguage ? segments.slice(1) : segments;
  // Both historical layouts are durable aliases: /blog/en/slug and /en/blog/slug.
  if (rest[0] === 'blog') {
    const offset = isWebsiteLanguage(rest[1]) ? 2 : 1;
    if (offset === 2) language = rest[1] as WebsiteLanguageCode;
    if (rest.length === offset) return { route:{language,kind:'journal'}, redirect:sitePath(language,'journal') };
    if (rest.length !== offset + 1) return { route:{language,kind:'notFound'} };
    const article = articles.find(item => item.legacySlug === rest[offset] || Object.values(item.slugs).includes(rest[offset]));
    if (article?.slugs[language]) return { route:{language,kind:'article',slug:article.slugs[language],articleId:article.id}, redirect:sitePath(language,'article',article.slugs[language]) };
    return { route:{language,kind:'notFound'} };
  }
  if (!hasLanguage) {
    if (rest.length === 1 && oldPage[rest[0]]) return { route:{language,kind:oldPage[rest[0]]}, redirect:sitePath(language,oldPage[rest[0]]) };
    return { route:{language,kind:'notFound'} };
  }
  if (!rest.length) return { route:{language,kind:'home'}, ...(!raw.endsWith('/') ? {redirect:sitePath(language)} : {}) };
  const shop = language === 'az' && rest.length === 1 ? SHOP_PAGES.find(item => SHOP_SLUGS[item] === rest[0]) : undefined;
  if (shop) return {route:{language,kind:shop},...(!raw.endsWith('/') ? {redirect:sitePath('az',shop)} : {})};
  if (isBusinessLanguage(language) && rest.length === 1 && rest[0] === BUSINESS_SLUGS[language]) return {route:{language,kind:'business'},...(!raw.endsWith('/') ? {redirect:sitePath(language,'business')} : {})};
  if (isBusinessLanguage(language) && rest.length === 2 && rest[0] === BUSINESS_SLUGS[language] && rest[1] === BUSINESS_ASK_SLUGS[language]) return {route:{language,kind:'businessAsk'},...(!raw.endsWith('/') ? {redirect:sitePath(language,'businessAsk')} : {})};
  if (isNewsLanguage(language) && rest[0] === NEWS_SLUGS[language] && rest.length <= 2) {
    if (rest.length === 1) return {route:{language,kind:'news'},...(!raw.endsWith('/') ? {redirect:sitePath(language,'news')} : {})};
    const item = findNews(rest[1], language);
    if (!item) return {route:{language,kind:'notFound'}};
    return {route:{language,kind:'newsArticle',slug:item.slug},...(!raw.endsWith('/') ? {redirect:sitePath(language,'newsArticle',item.slug)} : {})};
  }
  const tool = resolveToolRoute(language, rest);
  if (tool) return tool.kind === 'notFound' ? {route:{language,kind:'notFound'}}
    : {route:{language,kind:tool.kind,...(tool.slug ? {slug:tool.slug} : {})},...(!raw.endsWith('/') ? {redirect:sitePath(language,tool.kind,tool.slug)} : {})};
  const kind = (Object.entries(PAGE_SLUGS[language]) as Array<[StaticPage,string]>).find(([, slug]) => slug === rest[0])?.[0];
  if (kind && (rest.length === 1 || kind === 'journal' && rest.length === 2 && /^[1-9]\d*$/.test(rest[1]))) {
    const page = kind === 'journal' && rest[1] ? Number(rest[1]) : 1;
    const route: WebsiteRoute = {language,kind,page};
    const canonical = routePath(route);
    return {route,...(raw !== canonical && raw !== decodeURIComponent(canonical) ? {redirect:canonical} : {})};
  }
  if (rest.length === 1) {
    const article = articles.find(item => item.slugs[language] === rest[0]);
    if (article) {
      const route: WebsiteRoute = {language,kind:'article',articleId:article.id,slug:rest[0]};
      const canonical = routePath(route);
      return {route,...(!raw.endsWith('/') ? {redirect:canonical} : {})};
    }
    const oldKind = oldPage[rest[0]];
    if (oldKind) return {route:{language,kind:oldKind},redirect:sitePath(language,oldKind)};
  }
  return {route:{language,kind:'notFound'}};
}
export const WEBSITE_LANGUAGE_CODES = WEBSITE_LANGUAGE_CODES_ALL;
