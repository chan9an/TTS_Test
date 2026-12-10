# Kokoro-82M model setup

The app runs Kokoro-82M on the phone through **sherpa-onnx**, using the
`kokoro-multi-lang-v1_0` export: 54 speakers, 24 kHz. The model is not
bundled in the APK. You copy it onto the phone once, and the app imports it
into its own private storage. This needs no adb and no storage permission,
and works on Android 11–16.

## 1. Download and extract (on your laptop)

- Archive (334 MiB):
  https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-multi-lang-v1_0.tar.bz2
- Release page: https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models

```bash
curl -LO https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-multi-lang-v1_0.tar.bz2
tar xf kokoro-multi-lang-v1_0.tar.bz2      # creates kokoro-multi-lang-v1_0/
```

The app can't import the `.tar.bz2` file itself. Extract it first: on Windows,
use 7-Zip, and on macOS, Archive Utility opens `.tar.bz2`.

## 2. Copy the folder to the phone's Download folder

Connect the phone over USB and choose **File transfer**. Then copy the whole
`kokoro-multi-lang-v1_0` folder into the phone's **Download** folder, so you
end up with:

```
Download/kokoro-multi-lang-v1_0/model.onnx
Download/kokoro-multi-lang-v1_0/voices.bin
Download/kokoro-multi-lang-v1_0/espeak-ng-data/...
```

You can copy just the six entries listed in step 4 to save space. The import
ignores everything else in the folder.

## 3. Import in the app

1. Open the app. The Library shows **Voice model not installed**.
2. Tap **Import Kokoro folder**.
3. In the system picker, open **Download**, select **`kokoro-multi-lang-v1_0`**
   and tap **Use this folder**, then **Allow**.
   - Android won't let you pick **Download** itself. Pick the folder inside it.
4. Wait while about 350 MB is copied. When "Voice model installed" appears,
   the banner goes away.

Afterwards you can delete `Download/kokoro-multi-lang-v1_0` from the phone.
The app keeps its own copy.

If the copy is interrupted, nothing half-copied is kept. Run the import again.
If the picked folder lacks some files, the banner lists what is still missing.

## 4. What the app reads

The app copies these entries into its internal folder
`<app support dir>/kokoro/` (`/data/data/dev.local.tts/files/kokoro/`):

| Entry | Used for |
|---|---|
| `model.onnx` | Kokoro-82M acoustic model |
| `voices.bin` | The 54 voice style vectors, in speaker-id order (see `KokoroVoiceCatalog`) |
| `tokens.txt` | Phoneme token table |
| `espeak-ng-data/` | Phonemizer data (whole directory) |
| `lexicon-us-en.txt` | Lexicon for every voice except British |
| `lexicon-gb-en.txt` | Lexicon for British (`bf_*`, `bm_*`) voices |

The app doesn't use the other files in the archive (`lexicon-zh.txt`, `dict/`,
`*.fst`). It reads English summaries.

`KokoroModelFiles.missing()` reports any missing entry. When an entry is
missing, the player shows an error naming it. It never skips text.

## Alternative: adb (still supported)

If the internal folder is incomplete and a complete set exists in
app-specific external storage, the app uses that set instead:

```bash
adb shell mkdir -p /sdcard/Android/data/dev.local.tts/files/kokoro
cd kokoro-multi-lang-v1_0
adb push model.onnx voices.bin tokens.txt lexicon-us-en.txt lexicon-gb-en.txt \
  /sdcard/Android/data/dev.local.tts/files/kokoro/
adb push espeak-ng-data /sdcard/Android/data/dev.local.tts/files/kokoro/
```

Restart the app after pushing. The folder is chosen at startup.

## Voices

`af_heart` (sid 3) is the default. The full speaker-id order is in
`lib/core/audio/kokoro_voice_catalog.dart`. It must match `voices.bin` from
this exact release. Note that `em_santa` is sid 53, the last one.

## Changing the application id

If you change `applicationId` in `android/app/build.gradle.kts`, replace
`dev.local.tts` in the adb paths above.
