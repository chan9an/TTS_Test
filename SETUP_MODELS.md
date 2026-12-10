# Kokoro-82M model setup

The app runs Kokoro-82M on the phone through **sherpa-onnx**, using the
`kokoro-multi-lang-v1_0` export: 54 speakers, 24 kHz. The model files aren't
bundled in the APK (about 350 MB). You copy them to the phone once.

## 1. Download (on your computer)

```bash
curl -LO https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-multi-lang-v1_0.tar.bz2
tar xf kokoro-multi-lang-v1_0.tar.bz2
```

## 2. Push to the phone

The app reads from its **app-specific external storage**. `adb` can write
there, and the app needs no storage permission:

```
/sdcard/Android/data/dev.local.tts/files/kokoro/
```

Install and open the app once, so Android creates `files/`. Then run:

```bash
adb shell mkdir -p /sdcard/Android/data/dev.local.tts/files/kokoro
cd kokoro-multi-lang-v1_0
adb push model.onnx voices.bin tokens.txt lexicon-us-en.txt lexicon-gb-en.txt \
  /sdcard/Android/data/dev.local.tts/files/kokoro/
adb push espeak-ng-data /sdcard/Android/data/dev.local.tts/files/kokoro/
```

## 3. Exact paths the app expects

| Path under `.../files/kokoro/` | Used for |
|---|---|
| `model.onnx` | Kokoro-82M acoustic model |
| `voices.bin` | The 54 voice style vectors, in speaker-id order (see `KokoroVoiceCatalog`) |
| `tokens.txt` | Phoneme token table |
| `espeak-ng-data/` | Phonemizer data (whole directory) |
| `lexicon-us-en.txt` | Lexicon for every voice except British |
| `lexicon-gb-en.txt` | Lexicon for British (`bf_*`, `bm_*`) voices |

`KokoroModelFiles.missing()` reports any missing entry. When a file is
missing, the player shows an error naming it. It never skips text.

The other files in the archive (`lexicon-zh.txt`, `dict/`, `*.fst`) aren't
used. This app reads English summaries.

## Voices

`af_heart` (sid 3) is the default. The full speaker-id order is in
`lib/core/audio/kokoro_voice_catalog.dart`. It must match `voices.bin` from
this exact release. Note that `em_santa` is sid 53, the last one.

## Changing the application id

If you change `applicationId` in `android/app/build.gradle.kts`, replace
`dev.local.tts` in the paths above.
