# Store screenshots v2 (2026-11-16)

Conversion-focused set: one continuous coral panorama sliced into 9 slides, big Plus Jakarta Sans 800 headlines with a
butter-yellow highlight word, real app screens (`../shots/<lang>/`, from `../real-app/capture.sh`) in a phone frame,
white stat chips whose numbers match the screen shown, and Nano Banana Pro art in `art/` (mother and newborn, Baku
skyline, clay objects cut out from a flat coral background).

    node scripts/store-screenshots/v2/render.mjs az                  # 9 × 1290×2796 → v2/out/az/
    FORMAT=android node scripts/store-screenshots/v2/render.mjs az   # 9 × 1080×1920 → v2/out-android/az/

Order follows the store rule that most visitors only see the first 2-3 images: value promise, then the two most
searched features (pregnancy week, AI), then the rest; slide 1 and 9 carry the "Pulsuz yüklə" call to action.
Texts: `copy/<lang>.json` (keep chip numbers equal to what the screen shows; no ratings or user counts we cannot prove).
Fonts: Plus Jakarta Sans (OFL) TTFs in `fonts/`.

## New design (Flutter v4, 2026-12-23)

The phone screens now come from the Flutter app, rendered by a widget test in every app language
(`app/test/store_shots/store_shots_test.dart`, demo names/posts/AI chat from `../real-app/demo/<lang>.json`, live
pregnancy and baby content rows saved next to the test). Host fonts: `apt-get install fonts-noto-core fonts-noto-cjk`.

    cd app
    STORE_SKIP_FONTS=Nunito STORE_LANG=en flutter test test/store_shots/store_shots_test.dart --update-goldens
    # ja zh ko hi ka ar: STORE_SKIP_FONTS=Nunito,Inter (a Noto script font takes the Inter slot)
    cd ..
    COPY=cpp-all SHOTS_DIR=app/test/store_shots/out/en node scripts/store-screenshots/v2/render.mjs en
    FORMAT=android COPY=cpp-all SHOTS_DIR=app/test/store_shots/out/en node scripts/store-screenshots/v2/render.mjs en

The `*-cpp-all` copy matches those screens (week 24 day 2, 109 days to go, corn; baby day 192).
