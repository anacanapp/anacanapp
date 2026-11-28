# analyze-cry deploy: audio format (m4a/Ogg/WebM), 2026-11-28

Mənbə: `claude/blissful-sagan-lqhvv9`, commit `7a6cdde9`. Image-ə yalnız iki fayl girib:

- `supabase/functions/analyze-cry/index.ts` (sha256 `628e29b0ce4c7d375116e7c696ac1ebe188efda6f84378fc0463a0ba1e9a8dac`)
- `supabase/functions/analyze-cry/audio-mime.ts` (yeni fayl)

Canlı image-dəki əvvəlki `analyze-cry/index.ts` commit-in əsası (`7a6cdde9^`) ilə byte-byte eyni idi
(`430975797a9d…`), ona görə heç bir canlı dəyişiklik itməyib. Başqa funksiyaya toxunulmayıb.

## Image-lər

| | Image |
|---|---|
| Yeni (canlı) | `europe-west1-docker.pkg.dev/ninth-park-492111-m4/anacan-runtime/functions@sha256:a84916a95e7a6509d3a0781fc7da6215a29de06e2f75188de45ccdfe33349cf4` (tag `fn-analyzecry-202611280830`) |
| Əvvəlki (rollback) | `europe-west1-docker.pkg.dev/ninth-park-492111-m4/anacan-runtime/functions@sha256:224e5c1981ef18df841d15faa6f63d0d229295e2c84cabf65d84063fc944e7ad` |

- Build: Cloud Build, `FROM` əvvəlki canlı digest + iki faylın `COPY`-si. Build zamanı fayl hash-ləri və
  `catalog.mjs`-də `qaygicash-premium`, `cake-checkout`, `partner-conversion`, `analyze-cry` route-ları yoxlanıb.
- Deploy skripti: `/root/functions-analyzecry.py` (`/root/functions-p5audit.py` əsasında). Pre-flight canlı
  konteynerin əvvəlki image-də olduğunu, env label-ini, host konfiqurasiyasını və `ENABLED_FUNCTIONS`-da
  `analyze-cry`, `qaygicash-premium`, `cake-checkout`, `partner-conversion`-ın olduğunu yoxlayır. Xəta olarsa köhnə
  konteyneri, env-i və gateway upstream-ini avtomatik bərpa edir.
- Env faylı dəyişməyib: `functions.env` və snapshot `functions.env.before-analyzecry` eyni hash.
- Nəticə: `passed: true`, `rolledBack: false`, `labelMatches: true`. Köhnə konteyner
  `anacan-functions-before-analyzecry-1795854725` adı ilə dayandırılmış saxlanılır.
- Gateway, veb sayt, 8 timer və admission-a toxunulmayıb.

## Yoxlamalar (canlı API, 2026-11-28)

Test hesabı: adi qeydiyyatla açılmış sintetik hesab `diag_cry_1795854811167@anacan-test.dev`
(`fd452047-5830-4472-8b92-f2b567f656f5`). Real istifadəçinin limiti xərclənməyib. Səs: 4 saniyəlik sintetik ton
(WebM/Opus və M4A/AAC).

| # | Sorğu | Nəticə |
|---|---|---|
| 1 | `mimeType` yoxdur, WebM (köhnə tətbiqlər) | 200, `success: true`, `analysis` qaytarıldı |
| 2 | `mimeType: "audio/mp4"`, m4a | 200, `success: true`, `analysis` qaytarıldı |
| 3 | `mimeType: "video/mp4"` | Rədd edildi: funksiya `Error: Unsupported audio format` (log, `index.ts:286`), model çağırılmadı; gateway cavabı 502 `function_upstream_failed` |

Qeyd: dəstəklənməyən formatda funksiya 500 qaytarır (mövcud ümumi `catch`), gateway bunu 502 kimi göstərir.
Tətbiq tərəfi xətanı ümumi xəta kimi göstərir. Ayrıca 400 kodu lazımdırsa, bu ayrıca kod dəyişikliyidir.

## Rollback

`/root/functions-analyzecry.py`-dəki `IMAGE` və `OLD_IMAGE` yerlərini dəyişib eyni skriptlə yenidən yaratmaq,
və ya dayandırılmış `anacan-functions-before-analyzecry-1795854725` konteynerini geri adlandırmaq
(skriptin `rollback()` addımları).
