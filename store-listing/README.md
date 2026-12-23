# Store listing texts (App Store + Google Play), 25 languages

One file per app language: `ios` (name 30, subtitle 30, promotional text 170, keywords 100,
description 4000, what's new) and `android` (title 30, short description 80, full description 4000,
release notes 500). Screenshots: `scripts/store-screenshots/out` (iOS 1290×2796) and `out-android`
(1080×1920 + 1024×500 feature graphic).

Languages: ar az de en es et fr hi id ja ka kk ko ky nl pl pt ru sv tk tr uk uz vi zh.

- App Store Connect offers no Azerbaijani, Kazakh, Uzbek, Georgian, Kyrgyz, Turkmen or Estonian
  listing locale (Apple's "App Store localizations" reference, checked December 2026); those `ios`
  texts are reference copies. Ukrainian (`uk`) is an App Store locale. Apple adds locales from time
  to time, so check App Store Connect before each release.
- Google Play's store listing languages include az-AZ, kk, ka-GE, et, ky-KG and uk. Turkmen (`tk`)
  and Uzbek (`uz`) were not in Play's list of listing languages when checked (December 2026); check
  in Play Console, and keep those texts as reference copies if they are still missing.
- `pt` is written in Brazilian Portuguese (store locale pt-BR).
- Legal links in descriptions: https://anacan.az/terms and https://anacan.az/privacy.
