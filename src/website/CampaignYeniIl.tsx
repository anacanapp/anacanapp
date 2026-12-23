import { useWebsite } from './context';
import ALT from './campaign-yeniil-alt.json';
import './campaign-mercan.css';

// Yeni il sehri banners on the website (same creatives as the in-app banners, scripts/banners/yeni-il). The page has
// az, en, ru and tr; Kazakh, Uzbek and Kyrgyz visitors get Russian, every other language English. Coral design above
// the home hero, peach design above the journal list. Wide creative from 720 px up and the app creative on phones.
// Hidden outside the campaign window (Baku 22 Dec to 7 Jan).
export const YENIIL_STARTS_AT = Date.parse('2026-12-21T20:00:00Z');
export const YENIIL_ENDS_AT = Date.parse('2027-01-07T19:59:59Z');
const ALT_TEXT = ALT as Record<string, string>;
const DESIGN = { home: 'coral', journal: 'peach' } as const;
type Slot = keyof typeof DESIGN;

export function yeniIlLanguage(language: string): string {
  if (ALT_TEXT[language]) return language;
  return ['kk', 'uz', 'ky'].includes(language) ? 'ru' : 'en';
}
export function yeniIlActive(now = Date.now()) {
  return now >= YENIIL_STARTS_AT && now < YENIIL_ENDS_AT;
}

function track(slot: Slot, language: string) {
  try {
    (window as unknown as { anacanAnalytics?: { track: (name: string, params: object) => void } }).anacanAnalytics
      ?.track('select_promotion', { promotion_id: 'premium-yeniil-2027', promotion_name: 'Premium Yeni il sehri', creative_slot: slot, language });
  } catch { /* analytics never blocks navigation */ }
}

export default function CampaignYeniIlBanner({ slot = 'home' }: { slot?: Slot }) {
  const { route } = useWebsite();
  if (!yeniIlActive()) return null;
  const lang = yeniIlLanguage(route.language);
  const design = DESIGN[slot];
  const href = `/website/premium/yeni-il/index.html?lang=${lang}&utm_source=website&utm_medium=banner&utm_campaign=yeniil&utm_content=${slot}`;
  return <a className={`cm-banner cm-${slot}`} href={href} onClick={() => track(slot, route.language)}>
    <picture>
      <source media="(min-width: 720px)" srcSet={`/website/premium/yeni-il/banners/${design}-${lang}-wide.webp`} width="2240" height="320"/>
      <img src={`/website/premium/yeni-il/banners/${design}-${lang}.webp`} width="1200" height="500" alt={ALT_TEXT[lang]}
        loading={slot === 'home' ? 'eager' : 'lazy'} decoding="async" lang={lang}/>
    </picture>
  </a>;
}
