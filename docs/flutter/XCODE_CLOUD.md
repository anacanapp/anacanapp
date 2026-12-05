# Xcode Cloud: Flutter iOS build-i (TestFlight)

Xcode Cloud Anacan-ın Flutter iOS tətbiqini (`app/ios`) Apple-ın buludunda yığır və TestFlight-a göndərir. Mac lazım
deyil (məhsul əvvəldən yaradılıbsa). Android build-i Codemagic-də qalır (`android-flutter-store`).

Xcode Cloud Flutter-i tanımır. Bunu `app/ios/ci_scripts/ci_post_clone.sh` həll edir. Xcode Cloud bu skripti hər build-də,
repo klonlanandan sonra özü işlədir. Skript Codemagic-in `ios-flutter-store` hazırlığının eynisini edir:

1. Flutter 3.50.1 və Node 22 qurur.
2. `flutter pub get` edir.
3. `check_env.mjs ios`, `write_dart_defines.mjs` və `apply_native_config.mjs ios` işlədir. Bunlar workflow-dakı gizli
   dəyişənlərdən istifadə edir.
4. `check_pbxproj.mjs` ilə layihə strukturunu yoxlayır.
5. `flutter build ios --release --config-only` ilə `Generated.xcconfig` faylını yazır.
6. Swift paketlərini həll edir (`xcodebuild -resolvePackageDependencies`). Repoda `Package.resolved` yoxdur, Xcode Cloud
   isə onu tələb edir.

Archive-i, imzalamanı və TestFlight-a yükləməni sonra Xcode Cloud özü edir.

## Bir dəfəlik qurulum (App Store Connect, brauzerdə)

1. App Store Connect → Apps → Anacan → **Xcode Cloud**.
   - Məhsul görünmürsə, ilk qurulum bir dəfə Xcode-da edilir (Mac): `app/ios/Runner.xcworkspace` → Product → Xcode
     Cloud → Create Workflow.
2. **Settings → Repositories**: `anacanapp/anacanapp` bağlı olmalıdır. Bağlı deyilsə, GitHub icazəsini yenidən ver.
3. **Settings → Build Number**: növbəti build nömrəsini **100** et.
   - Xcode Cloud build nömrəsini özü verir (1, 2, 3...).
   - TestFlight-da artıq `60.0.x` build-ləri var. Apple nömrələri hissə-hissə müqayisə edir, ona görə `100 > 60.0.x`
     olur, amma `5 < 60.0.x`. 100-dən aşağı nömrə ilə yükləmə rədd olunur.
4. **Manage Workflows → Create Workflow** (və ya köhnə workflow-u redaktə et):
   - **General:** ad `iOS Flutter TestFlight`. Repository `anacanapp/anacanapp`. Project or Workspace
     `app/ios/Runner.xcworkspace`. Köhnə Capacitor workflow-u `ios/App/App.xcworkspace` göstərirsə və saytda
     dəyişmirsə, yeni workflow yarat.
   - **Environment:** Xcode "Latest Release", macOS "Latest Release". Aşağıdakı **Environment Variables**-ı əlavə et.
   - **Start Conditions:** "Manual Start" (Codemagic-dəki kimi əl ilə). İstəsən `claude/flutter-yeni-dizayn` budağı üçün
     "Branch Changes".
   - **Actions:** Archive → Platform iOS → Scheme **Runner** → Deployment Preparation **TestFlight (Internal Testing
     Only)**. Mağazaya da göndərmək üçün: "TestFlight and App Store".
   - **Post-Actions:** TestFlight Internal Testing → testçi qrupu (məs. "Komanda").
5. **Save** → **Start Build** → budaq seç.

## Environment Variables

Hamısı Codemagic-in `anacan_native` qrupundakı adlarla eynidir. Gizli olanlarda **Secret** işarəsini qoy. Real dəyərlər
və haradan alındığı: `docs/CODEMAGIC.md` (anacan_native cədvəli).

| Dəyişən | Secret |
|---|---|
| `VITE_SUPABASE_URL` | yox |
| `VITE_SUPABASE_PUBLISHABLE_KEY` | bəli |
| `VITE_SOURCE_SUPABASE_PUBLISHABLE_KEY` | bəli |
| `VITE_INITIAL_MANAGED_ADMISSION` | yox |
| `VITE_BACKEND_BOOTSTRAP`, `VITE_AUTH_CUTOVER` | yox |
| `VITE_AZURE_PARTNER_PAIRING`, `VITE_AZURE_GOOGLE_OAUTH_ENABLED`, `VITE_AZURE_APPLE_OAUTH_ENABLED`, `VITE_AZURE_REVENUECAT_ENABLED` | yox |
| `VITE_ADMOB_IOS_APP_ID` | yox |
| `VITE_CUSTOMERIO_ENABLED`, `VITE_CUSTOMERIO_ENVIRONMENT`, `VITE_CUSTOMERIO_REGION`, `VITE_CUSTOMERIO_WORKSPACE_ID`, `VITE_CUSTOMERIO_SOURCE_ID` | yox |
| `VITE_CUSTOMERIO_CDP_WRITE_KEY` | bəli |
| `TIKTOK_IOS_APP_ID`, `TIKTOK_IOS_TT_APP_ID`, `TIKTOK_IOS_APP_SECRET` (üçü birlikdə və ya heç biri) | bəli |
| `FACEBOOK_APP_ID`, `FACEBOOK_CLIENT_TOKEN` | bəli |
| `APP_VERSION` (məs. `60.0`; verilməsə 60.0) | yox |

Lazım deyil: `APP_STORE_CONNECT_*`, `CERTIFICATE_PRIVATE_KEY`. Xcode Cloud sertifikat və profilləri özü idarə edir.
Layihədə hər üç target üçün `CODE_SIGN_STYLE = Automatic`, `DEVELOPMENT_TEAM = 8B6976J8H7` yazılıb: Runner,
AnacanTimerWidgetExtExtension, AnacanNotificationService.

`VITE_CUSTOMERIO_ENABLED=true` olanda `VITE_CUSTOMERIO_CDP_WRITE_KEY` mütləqdir, yoxsa `check_env` build-i dayandırır.

## Problemlər

| Log-da | Səbəb və həll |
|---|---|
| `check_env` xətası | Dəyişən əskikdir və ya dəyəri səhvdir. Ad log-da yazılır, Environment Variables-a əlavə et |
| `check_pbxproj` xətası | Yeni Swift faylı və ya paket `project.pbxproj`-a əlavə olunmayıb. Codemagic-də iOS build-i bir dəfə işlət (`add_extensions.rb`) və ya Mac-da `ruby app/tool/ios/add_extensions.rb` et, nəticəni commit et |
| `a resolved file is required` | Swift paket addımı alınmayıb. Skriptin "Swift packages" hissəsinin log-una bax |
| "The bundle version must be higher" | Settings → Build Number-u artır (3-cü addım) |
| Signing / provisioning xətası | App Store Connect-də `com.atlasoon.anacan.AnacanNotificationService` App ID-nin olduğunu yoxla (Codemagic onu yaradıb) |

## Pulsuz limit

Apple Developer Program üzvlüyünə ayda müəyyən pulsuz Xcode Cloud saatı daxildir. İstifadəni App Store Connect → Xcode
Cloud → Usage bölməsində izlə.
