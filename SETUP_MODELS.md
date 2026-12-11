# Kokoro-82M model setup

The app runs Kokoro-82M on the phone through **sherpa-onnx 1.13.8**, using the
`kokoro-multi-lang-v1_0` export: 54 speakers, 24 kHz. The model is not
bundled in the APK. You put the extracted folder anywhere in the phone's
shared storage, and the app imports it into its own private storage. This
needs no adb, no laptop at import time and no storage permission, and works
on Android 11–16.

## 1. Download and extract

- Archive (334 MiB):
  https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-multi-lang-v1_0.tar.bz2
- Release page: https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models

On a laptop, run:
```bash
curl -LO https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-multi-lang-v1_0.tar.bz2
tar xf kokoro-multi-lang-v1_0.tar.bz2      # creates kokoro-multi-lang-v1_0/
```

You can also extract it on the phone with any archive app that handles `.tar.bz2`.
The app can't import the archive itself.

## 2. Put the folder on the phone

Any folder in shared storage works, for example
`/storage/emulated/0/My github/kokoro-multi-lang-v1_0` or
`Download/kokoro-multi-lang-v1_0`. Copy it over USB, or extract it there.

## 3. Import in the app

1. Open the app. The Library shows **Voice model not installed**, with one
   line per missing or damaged file.
2. Use either button:
   - **Import Kokoro folder** opens the system folder picker. Browse to
     `kokoro-multi-lang-v1_0`.
   - **Enter folder path**: type the path, for example
     `/storage/emulated/0/My github/kokoro-multi-lang-v1_0`, and tap **Open**.
     The picker opens inside that folder.
3. Tap **Use this folder**, then **Allow**.
   - Android doesn't allow choosing the root of `Download` or anything under
     `Android/`. Choose the `kokoro-multi-lang-v1_0` folder itself.
4. Wait while about 385 MB is copied. When "Voice model installed" appears, the
   banner goes away.

Afterwards you can delete the shared copy. The app keeps its own copy in
`/data/data/dev.local.tts/files/kokoro/`.

The import copies everything into a staging folder first, so an interrupted
import leaves nothing half-copied. Run it again if it was interrupted.

**Why a typed path still shows the picker:** since Android 11, an app can read
files in shared storage only through the system picker, unless you grant it
"All files access". The picker route needs no permission at all.

## 4. What the app reads, and the checks it runs

| File | Check | Used for |
|---|---|---|
| `model.onnx` | ≥ 325,560,556 bytes | Kokoro-82M acoustic model |
| `voices.bin` | exactly 28,200,960 bytes (54 voices) | Voice style vectors, in speaker-id order (see `KokoroVoiceCatalog`) |
| `tokens.txt` | exactly 687 bytes, SHA-256 | Phoneme token table |
| `lexicon-us-en.txt` | ≥ 1 MB | Pronunciations for every voice except British |
| `lexicon-gb-en.txt` | ≥ 1 MB | Pronunciations for British (`bf_*`, `bm_*`) voices |
| `espeak-ng-data/` | ≥ 355 files; `phontab`, `phonindex`, `phondata`, `intonations`, `en_dict`, `lang/gmw/en`, `lang/gmw/en-US` by exact size and SHA-256 | Pronunciation of words not in the lexicon, including numbers |

`KokoroModelFiles.problems()` runs these checks before sherpa-onnx loads anything.
- A truncated `model.onnx` would otherwise fail with only *"Failed to create
  offline tts. Please check your config"*.
- A wrong-size `voices.bin` would otherwise crash the app natively.
- A missing `espeak-ng-data/` would otherwise fail with the same message.
- A damaged `tokens.txt` or espeak phoneme file would otherwise close the app
  with no message at all. A file with the right size but wrong contents shows
  as *"right size but damaged contents"*: extract the archive again.

The app doesn't need the rest of the archive (`lexicon-zh.txt`, `*.fst`,
`dict/`: Chinese text processing).

The app stays on sherpa-onnx 1.13.8 on purpose: 2.x dropped espeak-ng and
silently skips every word that isn't in the lexicon, including numbers.

If every check passes and loading still fails, the player names the folder.

If the voice engine closes the app anyway, reopen it. The Library then shows
**The voice engine closed the app**, with what the engine was doing (loading
the model, or which sentence it was speaking) and the app's recent engine log
lines. Tap **Copy report** and paste it wherever you're reporting the
problem. No adb is needed.

## Alternative: adb

If the internal folder is unusable and a complete set exists in app-specific
external storage, the app uses that set instead:

```bash
adb shell mkdir -p /sdcard/Android/data/dev.local.tts/files/kokoro
cd kokoro-multi-lang-v1_0
adb push model.onnx voices.bin tokens.txt lexicon-us-en.txt lexicon-gb-en.txt espeak-ng-data \
  /sdcard/Android/data/dev.local.tts/files/kokoro/
```

Restart the app after pushing. The folder is chosen at startup.

## Voices

`af_heart` (sid 3) is the default. The full speaker-id order is in
`lib/core/audio/kokoro_voice_catalog.dart`. It must match `voices.bin` from
this exact release. Note that `em_santa` is sid 53, the last one.

Only one model instance is kept in memory. Switching between a British and a
non-British voice reloads the model, which takes a few seconds.

## Changing the application id

If you change `applicationId` in `android/app/build.gradle.kts`, replace
`dev.local.tts` in the paths above.
