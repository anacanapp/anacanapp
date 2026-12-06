// Fixed lines of the Anacan AI community bot (no model text). Pure module.
// Medical reviewer and native sign-off per language is required before going live [VERIFY].

/**
 * Red-flag line. az is the owner's wording; tr, ru, en, kk, uz carry the same meaning ("just in case, do not
 * wait: call your doctor now or emergency services ({n})"). Other languages use the app's own reviewed
 * rf_urgent_guidance_n line (scripts/i18n/<lang>.seed.json) without the warning emoji.
 */
export const RED_FLAG_LINE: Record<string, string> = {
  az: 'Hər ehtimala qarşı, gözləməyin: dərhal həkiminizə zəng edin və ya təcili yardıma ({n}) müraciət edin.',
  tr: 'Her ihtimale karşı, beklemeyin: hemen doktorunuzu arayın veya acil yardımı ({n}) arayın.',
  ru: 'На всякий случай, не ждите: немедленно позвоните врачу или в скорую помощь ({n}).',
  en: "Just in case, please don't wait: call your doctor now or contact emergency services ({n}).",
  kk: 'Сақтық үшін, күтпеңіз: дереу дәрігеріңізге қоңырау шалыңыз немесе жедел жәрдемге ({n}) хабарласыңыз.',
  uz: "Har ehtimolga qarshi, kutmang: darhol shifokoringizga qo'ng'iroq qiling yoki tez yordamga ({n}) murojaat qiling.",
  // rf_urgent_guidance_n (app copy)
  ar: 'لا تنتظري: اتصلي بطبيبكِ فورًا أو بخدمات الطوارئ على ({n}).',
  de: 'Warte nicht: Ruf sofort deinen Arzt an oder wähle den Notruf ({n}).',
  es: 'No esperes: llama de inmediato a tu médico o contacta con los servicios de emergencia ({n}).',
  et: 'Ära oota: helista kohe oma arstile või võta ühendust hädaabiteenistusega ({n}).',
  fr: 'N’attendez pas : appelez immédiatement votre médecin ou contactez les services d’urgence ({n}).',
  hi: 'इंतज़ार न करें: तुरंत अपने डॉक्टर को कॉल करें या आपातकालीन सेवाओं ({n}) से संपर्क करें।',
  id: 'Jangan menunggu: segera hubungi dokter Anda atau layanan darurat ({n}).',
  ja: '待たずに、直ちに医師へ電話するか、救急サービス（{n}）へ連絡してください。',
  ka: 'ნუ დაელოდებით: დაუყოვნებლივ დაურეკეთ თქვენს ექიმს ან მიმართეთ გადაუდებელ დახმარებას ({n}).',
  ko: '기다리지 말고 즉시 의사에게 전화하거나 응급 서비스({n})에 연락하세요.',
  ky: 'Күтпөңүз: дарыгериңизге тезинен чалыңыз же тез жардам кызматына ({n}) кайрылыңыз.',
  nl: 'Wacht niet: bel onmiddellijk je arts of neem contact op met de hulpdiensten ({n}).',
  pl: 'Nie czekaj: natychmiast zadzwoń do lekarza lub skontaktuj się ze służbami ratunkowymi ({n}).',
  pt: 'Não espere: ligue imediatamente ao seu médico ou contacte os serviços de emergência ({n}).',
  sv: 'Vänta inte: ring din läkare genast eller kontakta akutsjukvården ({n}).',
  tk: 'Garaşmaň: derrew lukmanyňyza jaň ediň ýa-da gyssagly kömek gullugy bilen habarlaşyň ({n}).',
  uk: 'Не чекайте: негайно зателефонуйте лікарю або в екстрені служби ({n}).',
  vi: 'Đừng chờ đợi: hãy gọi ngay cho bác sĩ hoặc liên hệ dịch vụ cấp cứu ({n}).',
  zh: '不要等待：立即致电医生或联系紧急救援服务（{n}）。',
};

/**
 * Self-harm / crisis line: from the app's rf_mental_desc ("this is not your fault, help exists, tell someone close")
 * plus the emergency number. Dedicated crisis hotlines are [NEEDED] for most markets in brand/health-safety.md, so
 * none are invented. Languages without a line here fall back to RED_FLAG_LINE (still routes to care).
 */
export const CRISIS_LINE: Record<string, string> = {
  az: 'Bu sizin günahınız deyil, kömək mövcuddur. Zəhmət olmasa, dərhal yaxınınıza deyin və təcili yardıma ({n}) müraciət edin.',
  tr: 'Bu sizin suçunuz değil, yardım mevcut. Lütfen hemen bir yakınınıza söyleyin ve acil yardımı ({n}) arayın.',
  ru: 'Это не ваша вина, помощь существует. Пожалуйста, сразу скажите близкому человеку и позвоните в скорую помощь ({n}).',
  en: 'This is not your fault, and help is available. Please tell someone close to you right now and call emergency services ({n}).',
  kk: 'Бұл Сіздің кінәңіз емес, көмек бар. Өтінеміз, дереу жақыныңызға айтып, жедел жәрдемге ({n}) хабарласыңыз.',
  uz: "Bu sizning aybingiz emas, yordam bor. Iltimos, darhol yaqiningizga ayting va tez yordamga ({n}) murojaat qiling.",
};

/** Pregnancy / baby loss: short, gentle, no emoji, no advice, no product. Other languages: skip (no like). */
export const LOSS_LINE: Record<string, string> = {
  az: 'Çox təəssüf edirik. Bu ağır günlərdə yanınızdayıq, özünüzə qarşı mehriban olun.',
  tr: 'Kaybınız için çok üzgünüz. Bu zor günlerde yanınızdayız, kendinize nazik davranın.',
  ru: 'Нам очень жаль. В эти тяжелые дни мы рядом с вами, будьте бережны к себе.',
  en: 'We are so sorry for your loss. We are thinking of you, please be gentle with yourself.',
  kk: 'Қайғыңызға ортақпыз. Осы ауыр күндері біз жаныңыздамыз, өзіңізге мейірімді болыңыз.',
  uz: "Yo'qotishingizdan juda afsusdamiz. Bu og'ir kunlarda yoningizdamiz, o'zingizga mehribon bo'ling.",
};

/**
 * Ambulance numbers by country, copied from src/lib/emergency.ts (policy_test.ts keeps them equal).
 * 112 for EU/EEA countries and for an unknown country.
 */
const EU_112 = ['DE', 'FR', 'IT', 'ES', 'PT', 'NL', 'BE', 'LU', 'AT', 'CH', 'LI', 'GR', 'CY', 'MT', 'PL', 'CZ', 'SK', 'HU',
  'SI', 'HR', 'RO', 'BG', 'EE', 'LV', 'LT', 'FI', 'SE', 'DK', 'NO', 'IS', 'IE', 'MC', 'AD', 'SM'];
export const AMBULANCE: Record<string, string> = {
  AZ: '103', TR: '112', RU: '103', BY: '103', UA: '103',
  KZ: '103', KG: '103', UZ: '103', TJ: '103', GE: '112', AM: '103', MD: '112',
  GB: '999', US: '911', CA: '911', AU: '000', NZ: '111',
  MX: '911', BR: '192', AR: '107', CL: '131', CO: '123', PE: '106',
  CN: '120', JP: '119', KR: '119', TW: '119', HK: '999', SG: '995',
  MY: '999', TH: '1669', VN: '115', PH: '911', ID: '118', IN: '112',
  PK: '1122', BD: '999', LK: '1990', NP: '102',
  IR: '115', IQ: '122', SA: '997', AE: '998', QA: '999', KW: '112',
  BH: '999', OM: '9999', JO: '911', LB: '140', IL: '101',
  EG: '123', MA: '150', TN: '190', ZA: '10177', NG: '112', KE: '999',
};
for (const c of EU_112) AMBULANCE[c] = AMBULANCE[c] || '112';
export const FALLBACK_EMERGENCY_NUMBER = '112';

export function emergencyNumber(countryCode?: string | null): string {
  if (typeof countryCode !== 'string' || !/^[a-z]{2}$/i.test(countryCode.trim())) return FALLBACK_EMERGENCY_NUMBER;
  return AMBULANCE[countryCode.trim().toUpperCase()] || FALLBACK_EMERGENCY_NUMBER;
}

export type TemplateKind = 'red_flag' | 'crisis' | 'loss';

/** The fixed line for a kind and language with {n} filled, or null when there is none for that language. */
export function templateLine(kind: TemplateKind, language: string, countryCode?: string | null): string | null {
  const table = kind === 'loss' ? LOSS_LINE : kind === 'crisis' ? CRISIS_LINE : RED_FLAG_LINE;
  const line = table[language] ?? (kind === 'crisis' ? RED_FLAG_LINE[language] : undefined);
  return line ? line.replace('{n}', emergencyNumber(countryCode)) : null;
}
