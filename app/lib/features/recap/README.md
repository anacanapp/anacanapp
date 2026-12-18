# Recap feature (`registerRecapFeature`)

| React | Dart |
|---|---|
| components/recap/RecapScreen.tsx | recap_screen.dart (`RecapScreen`, `RecapFramePainter`) |
| hooks/useRecap.ts, RecapEntry.tsx `useRecapProfileRow` | use_recap.dart (`recapQuery`, `recapProvider`, `recapProfileRowFromRecapProvider`, `RecapHomeYearNotifier`) |
| lib/recap/render.ts | recap_render.dart (`renderRecapFrame`, `sceneIndexAt`, `summaryStillTime`) on recap_canvas.dart (Canvas 2D subset over dart:ui) |
| lib/recap/anim.ts | recap_anim.dart |
| lib/recap/export.ts | recap_export.dart (assets, grain, PNG, share, `RecapVideoEncoder` seam) |
| export.ts `recordRecapVideo` (MediaRecorder) | recap_video.dart (`NativeRecapVideoEncoder`, channel `anacan/recap_video`) |
| lib/recap/fonts.ts, font-loader.ts | recap_fonts.dart (families + `recapTextSample`; no FontFace step) |
| lib/recap/recap-i18n.ts | recap_i18n.dart (`rt`) |
| RecapScreen `<audio>` | recap_audio.dart (`RecapAudio` seam, silent default) |
| model / numbers / pace / persona / types / copy / window | already in `lib/domain/recap/` |

Registered: screen `recap`. Analytics: `recap_opened`, `recap_completed`, `recap_exported`, `recap_shared` via `analyticsSinkProvider`.
Query key: `['anacan-recap', backendUrl, uid, year]` (React). Label queries use own keys
`['recap-tool-labels', lang]` / `['recap-symptom-labels', lang]`; milestones reuse the baby feature's `['baby-milestones-db', lang]`.

Tests: `test/features/recap/` (`recap_video_test.dart` covers the encoder channel protocol with a mocked channel). `render_log.json.gz` holds the drawing calls of the TypeScript renderer for 89 frames
(regenerate with `npx tsx app/test/features/recap/fixtures/gen_render_log.ts` from the repo root).

## Needed outside this folder
- Bundled already (pubspec): `assets/recap/recap-2026.mp3`, `assets/images/recap/brand-mark-white.png`, the coral mark
  (`assets/images/profile/brand-mark-coral.png`) and the recap fonts (`assets/fonts/recap/`).
- `just_audio` for a real `RecapAudio`.

## Video export (MP4)
`recapVideoEncoderProvider` is `NativeRecapVideoEncoder` on Android and iOS (`UnsupportedRecapVideoEncoder` elsewhere
and in widget tests unless a test passes an encoder), so the screen shows "Download" / "Share" (video) with
"Share as image" as the secondary option. Dart renders every frame (30 fps over `model.duration`) with
`renderRecapFrame` at 720×1280 and sends straight RGBA to the platform; the native side encodes and muxes:
- Protocol (`anacan/recap_video`): `begin {width, height, fps, audioPath?, fadeStart, duration}`, `frame {index, rgba}`
  (one frame in flight; each reply is the back pressure), `finish` → MP4 path (Dart reads and deletes it), `cancel`.
  Errors: `RECORDER` / `EMPTY` → `RecapExportError`; abort → `cancel` + `ABORTED`; backgrounding → `INTERRUPTED`.
- Android: `android/app/src/main/kotlin/com/atlasoon/anacan/RecapVideoPlugin.kt` (registered in `MainActivity`):
  MediaCodec AVC (YUV420Flexible input image, BT.709 limited) + MediaMuxer; the mp3 is decoded with
  MediaExtractor + MediaCodec, faded and cut in PCM, encoded to AAC LC up front and interleaved into the muxer.
- iOS: `ios/Runner/RecapVideoChannel.swift` (registered in `AppDelegate`, in the Runner target's Sources):
  AVAssetWriter H.264 via a BGRA pixel buffer adaptor + AAC input fed by `AVAssetReaderAudioMixOutput` with a
  volume ramp.
- If the music cannot be read or encoded, the MP4 is written without sound. Not yet verified on devices: check
  the colours, A/V sync and the fade on a real Android phone and iPhone.
