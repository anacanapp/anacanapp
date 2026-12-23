# Anacan memarlığı

Qısa xəritə: nə harada yaşayır, məlumat necə axır, nəyə toxunmaq təhlükəlidir.
Əməliyyat təfərrüatları (VM, DNS, backup, cutover) üçün [APPLICATION_BASELINE.md](APPLICATION_BASELINE.md).

## 1. Ümumi baxış

```
 iOS / Android (Capacitor WebView)      Veb (app.anacan.az)       Admin paneli (/admin)
            \                                  |                        /
             +---------- React + Vite SPA (src/) -----------------------+
                                   |
                     HTTPS  api.anacan.az  (Google Cloud gateway)
                     /            |                 \
          PostgREST + Auth    Edge functions        Storage
           (RLS ilə)        (supabase/functions,    (media)
                |            Deno, 55 funksiya)
                +--------- PostgreSQL (supabase/migrations) ---------+
                                   |
      Kənar xidmətlər: RevenueCat, Epoint, Dodo (ödəniş) · Firebase (FCM push, Analytics,
      Crashlytics, Remote Config) · Mixpanel · Customer.io · Gemini / Vertex AI · Meta, TikTok
```

Bir kod bazası hər üç səthə xidmət edir: native tətbiq, veb tətbiq və admin paneli.
Flutter ilə yeni tətbiq ayrıca budaqda (`claude/flutter-yeni-dizayn`, `app/`) hazırlanır.

## 2. Kataloqlar

| Yol | Nə var |
|---|---|
| `src/main.tsx`, `src/bootstrap-app.tsx` | Başlanğıc: backend qəbulu (admission), sessiyanın bərpası, dil, crash reporter, Remote Config |
| `src/pages/`, `src/components/` | Ekranlar və UI. `components/admin/` admin paneli, `components/onboarding/`, `components/paywall/` |
| `src/lib/` | Biznes məntiqi (tsikl proqnozu, consent, analytics, ödəniş, i18n, native körpülər) |
| `src/hooks/`, `src/store/`, `src/contexts/` | React Query hook-ları, Zustand store-ları, Auth konteksti |
| `src/integrations/supabase/` | API klienti və backend konfiqurasiyası |
| `src/locales/`, `src/lib/i18n*` | UI tərcümələri (21+ dil) |
| `src/website/`, `src/brand-portal/` | Marketinq saytı və brend portalı (native paketə düşmür) |
| `supabase/functions/` | Edge functions (Deno). `_shared/` ortaq auth, CORS, AI yardımçıları |
| `supabase/migrations/` | Verilənlər bazası sxemi, RLS siyasətləri, RPC-lər (ardıcıl, yalnız əlavə) |
| `android/`, `ios/` | Capacitor native layihələr. `ios/App/CapApp-SPM` `cap sync` ilə yaranır |
| `packages/` | Öz Capacitor plaginlərimiz (Customer.io Data In, TikTok Events) |
| `scripts/` | Build, i18n, məzmun və CI skriptləri (`scripts/ci`, `scripts/codemagic`) |
| `docs/` | Sənədlər. Buraxılış tarixçəsi `CHANGELOG.md` |
| `data/` | Məzmun idxalı üçün xam CSV-lər |
| `mommy-simulator/`, `startup-io/`, `prototype/`, `designs/` | Ayrı oyun və dizayn layihələri, əsas tətbiqə bağlı deyil |

## 3. Əsas axınlar

**Başlanğıc.** `main.tsx` əvvəlcə backend qəbulunu yoxlayır (`backend-bootstrap.ts`), sonra
`bootstrap-app.tsx` sessiyanı bərpa edir, dili hazırlayır, crash reporter, Crashlytics və
Remote Config-i işə salır, sonra React-i mount edir.

**Giriş.** E-poçt, Google və Apple. Native-də `@capacitor-firebase/authentication`, sonra
backend sessiyası. Sessiya native Preferences-də saxlanır (`session-persistence.ts`).

**Razılıq.** İki qat: hüquqi razılıqlar (şərtlər, sağlamlıq məlumatı, 16+, marketinq) serverdə
yalnız əlavə edilən cədvəldə (`consentGate.ts`, [CONSENT_GATE.md](CONSENT_GATE.md)); analitika
və reklam razılığı cihazda (`privacyConsent.ts`). Razılıq olmadan Firebase Analytics,
Crashlytics və reklam identifikatorları söndürülüb qalır (Info.plist / AndroidManifest).

**Ödəniş.** Native: RevenueCat (`useInAppPurchase`, `PaywallCore`). Veb və Azərbaycan kartları:
Epoint, Dodo. Hüquq (entitlement) həmişə serverdə yoxlanır (`revenuecat-webhook`,
`sync-revenuecat-entitlement`, `validate-purchase`).

**AI.** `dr-anacan-chat` və analiz funksiyaları Gemini / Vertex AI-yə serverdən gedir. API
açarları heç vaxt klientdə olmur.

**Analitika.** `src/lib/analytics.ts` hadisəni Firebase, Mixpanel və daxili cədvələ göndərir
(razılıqdan asılı). Server tərəfdə anonim funnel sayğacları (`premium-funnel.ts`).

**Xətalar.** `crashReporter.ts` JS xətalarını `crash_reports` cədvəlinə yazır və native-də
Crashlytics-ə non-fatal kimi göndərir (`crashlytics.ts`). Native çökmələri Crashlytics SDK tutur.

**Feature flag / A/B.** `remoteConfig.ts`, [EXPERIMENTS.md](EXPERIMENTS.md).

## 4. Təhlükəsizlik prinsipləri

- Hər cədvəldə RLS. Admin əməliyyatları yalnız serverdə, admin rolu yoxlanaraq.
- Gizli açarlar (service role, ödəniş, AI) yalnız serverdə və CI secret-lərində. `.env`-də
  yalnız publik (publishable) dəyərlər.
- Sağlamlıq məlumatları (tsikl, hamiləlik, körpə) xüsusi kateqoriyalı məlumatdır (GDPR
  maddə 9): açıq razılıq, ixrac və silinmə imkanı.

## 5. Build və buraxılış

- CI: `.github/workflows/ci.yml` (typecheck, lint ratchet, vitest).
- Native: Codemagic `ios-store`, `android-store` (əl ilə başladılır, əvvəlcə test qapısı).
  Təfərrüat: [CODEMAGIC.md](CODEMAGIC.md).
- Veb və backend deploy: Google Cloud alətləri, [GOOGLE_CLOUD_MIGRATION.md](GOOGLE_CLOUD_MIGRATION.md).
