# Architecture

This describes what is in the repo today. The scope is `PRD.md` v1 and the rules are in `CLAUDE.md`.
Dart status: `flutter analyze` is clean and `flutter test` passes (50 tests). The Kotlin side is built only in CI, and it hasn't been verified on a device (see the checklist at the end).

## 1. System overview and data flow

```
 Paste (AddItemScreen)
        │  markdown, optional title
        ▼
 MarkdownCompiler (core/markdown)            same input ⇒ same indices
   block_parser → inline_cleaner → sentence_splitter
        │  CompiledDocument { DisplayBlock[], SentenceSegment[] }
        ▼
 ItemRepository.create  ── one transaction ──▶  SQLite app.db
   items · segments · playback_state(sentence_index = 0)
        │
        ▼
 PlaybackController (features/player)  ◀── the only state machine
   │  shared cursor: playback_state.sentence_index, saved on every change
   │
   ├──▶ LookAheadAudioCache: one worker, cursor … cursor+8, lowest missing index first
   │       KokoroEngine: background isolate, sherpa_onnx OfflineTts, 2 threads
   │         text ──▶ <i>.pcm (PCM16 mono, 24 kHz)
   │       AudioEncoder ─ MethodChannel tts/encoder ─▶ M4aEncoder.kt (MediaCodec AAC-LC 64 kbps)
   │         <i>.pcm ──▶ <i>_<voice>.m4a (written as .tmp, then renamed); .pcm deleted
   │       ItemRepository.setCachedAudioPath(item, i, path)
   │
   ├──▶ MediaSessionBridge ─ MethodChannel tts/player ─▶ PlayerChannel.kt ─▶ PlayerHub.player (ExoPlayer)
   │       setSource / enqueue (up to queueLead ready segments) / buffer / speed (pitch 1.0) / volume
   │
   │    PlaybackService.kt (Media3 MediaSessionService, foreground, mediaPlayback)
   │      ExoPlayer: USAGE_MEDIA + CONTENT_TYPE_SPEECH, handleAudioFocus = false
   │        ⇒ never ducks or pauses other apps (Brave keeps playing)
   │      setHandleAudioBecomingNoisy(true): unplugging earphones pauses playback
   │      DartControlledPlayer: notification, lock-screen and earphone commands ─▶ Dart
   │      "Save marker" CommandButton (custom SessionCommand) ─▶ Dart
   │      CallMonitor: AudioManager mode (API 31+) / PhoneStateListener (older)
   │
   ◀── EventChannel tts/player/events (PlayerEventForwarder + PlayerHub.emit)
         segmentStarted · ended · playing · command · interruption · error
   │
   │    Interruption: when it starts, pause and move the cursor back one sentence;
   │                  when it ends, resume if it was playing
   │    Cache behind playback: status "buffering" + PlayerHub.holding keeps the service in the foreground; no text is skipped
   ▼
 ReaderScreen (features/reader)
   SyncedReader: highlights the active sentence and auto-scrolls to it; a manual scroll
                 pauses auto-scroll and shows a "Sync to Voice" pill; tap a sentence ⇒ jumpTo
   PlayerControls · HeadingSheet · SaveMarkerButton · MarkersSheet
        │
        ▼
 HapticService ─ MethodChannel tts/haptics ─▶ HapticChannel.kt
   lowTick / click / thud / doublePulse
   Composition primitive → createPredefined (API 29) → one-shot; does nothing if system haptics are off
```

**Process model.** `TtsApplication` creates one `FlutterEngine`, registers the player, encoder and haptics channels and caches the engine. `MainActivity` reuses that engine and never destroys it. It also registers `tts/model_import`, because the folder picker needs an activity. Dart therefore keeps running with the screen off and after the activity has closed.

**Model files.** `KokoroModelFiles.locate()` runs at startup and picks a folder:
- `<applicationSupport>/kokoro/` (internal, no permission) if it is usable;
- otherwise the adb fallback `<externalFiles>/kokoro/` if *that* is usable;
- otherwise the internal folder, which is where an import lands.

"Usable" means `KokoroModelFiles.problems()` is empty. That method checks:
- `model.onnx` must be at least 325,560,556 bytes;
- `voices.bin` must be exactly 54 × 522,240 bytes;
- the two lexicons must not be truncated;
- `tokens.txt` must match its exact size and SHA-256;
- `espeak-ng-data/` must exist and hold at least 355 files (counted recursively). `phontab`, `phonindex`, `phondata`, `intonations`, `en_dict`, `lang/gmw/en` and `lang/gmw/en-US` must match their exact sizes and SHA-256 (`releaseChecksums`).

These checks exist because sherpa-onnx reports a damaged `model.onnx` only as *"Failed to create offline tts"*, and a wrong-size `voices.bin` aborts the process natively (both reproduced against 2.0.4). Damaged small files are worse: sherpa-onnx calls `exit()` on a malformed `tokens.txt`, and with 1.13.8 a zeroed `phontab` of the right size killed the process on the first sentence (`Unknown phoneme table: 'en-us'`). A size check alone can't catch that, hence the checksums. Hashing costs about 80 ms per check.

sherpa_onnx is pinned to **1.13.8**, the last release with espeak-ng. Known words come from the lexicon passed to the engine. Every other word, including numbers, goes to espeak-ng through `dataDir = espeak-ng-data/`. 2.x removed espeak-ng and silently skips such words, which breaks "text is never skipped". 1.13.8 refuses to start without `dataDir` ("Please provide --kokoro-data-dir").

The banner has two import buttons, **Import Kokoro folder** and **Enter folder path**. Both call `KokoroModelImporter`, which uses the `tts/model_import` channel to reach `ModelImportChannel.kt`.
- The class opens `ACTION_OPEN_DOCUMENT_TREE`. A typed path is mapped to `EXTRA_INITIAL_URI` (`primary:<rel>` or `<VOLUME-ID>:<rel>`), so the picker opens inside that folder. Reading the path directly would need All-files access.
- It copies the five files and the whole `espeak-ng-data/` tree (recursively) through `DocumentsContract` into `<dest>.import/`. Only when every copy has finished are they moved into `<dest>/`.

`KokoroEngine` checks `problems()` lazily on its first request, so it picks up imported files without a restart. Its isolate holds **one** `OfflineTts` at a time: each instance loads the full 325 MB model, so switching between the US and GB lexicons frees the old instance first. If creation still fails, the error names the folder and points to `adb logcat -s sherpa-onnx`.

**Engine crash report.** A native `exit()` or abort skips every Dart handler, so the worker writes `<model folder>/.engine-step` before each sherpa-onnx call (loading the model, or speaking a given sentence) and deletes it once the call returns. If the file is still there at the next start, the Library shows `EngineCrashCard` with that step. It also shows the app's own recent `sherpa-onnx`, `libc`, `DEBUG`, `AndroidRuntime` and `lowmemorykiller` logcat lines, which it reads through `nativeLog` on `tts/model_import` (an app may read its own UID's log with no permission). **Copy report** puts both on the clipboard; **Dismiss** deletes the file. espeak-ng writes its own messages to stderr, not logcat, so for an espeak failure the step is the main evidence.

**Composition root.** `lib/app_services.dart` builds every long-lived service once and passes it down through constructors.

## 2. SQLite schema and file lifecycle

`core/database/app_database.dart` defines schema version 1 in a single file, `app.db`. `PRAGMA foreign_keys = ON` runs in `onConfigure`.

| Table | Key | Columns | FK |
|---|---|---|---|
| `items` | `id` autoinc | `title`, `markdown` (original paste), `created_at` | — |
| `segments` | (`item_id`, `segment_index`) | `block_index`, `heading_level`, `section_index`, `spoken_text`, `cached_audio_path` (nullable) | `item_id → items.id ON DELETE CASCADE` |
| `playback_state` | `item_id` | `sentence_index` (default 0), `speed` (1.0), `volume` (1.0) | `item_id → items.id ON DELETE CASCADE` |
| `markers` | `id` autoinc | `item_id`, `sentence_index`, `note` (nullable, one line), `created_at`; index `idx_markers_item(item_id, sentence_index)` | `item_id → items.id ON DELETE CASCADE` |
| `settings` | `key` | `value` (stores the selected Kokoro voice) | — |

Display blocks are not stored. They are recompiled from `items.markdown`, which works because the compiler is deterministic.

**Audio cache files.** Each segment's audio is stored at `<applicationSupport>/audio/<itemId>/<index>_<voiceId>.m4a`.
- A cached file counts as reusable only if its name ends in `_<currentVoice>.m4a` and it still exists on disk.
- When a segment is regenerated in another voice, the old file is deleted.
- `<index>.pcm` is temporary and is deleted after encoding, whether encoding succeeds or fails.

**Deleting an item** (`ItemRepository.delete`) runs in this order:
1. Read the item's non-null `cached_audio_path` values.
2. `DELETE FROM items`. The cascade removes the segments, playback state and markers.
3. Delete those `.m4a` files (`AudioFileDeleter`, which tests inject).

Known gap: the empty `audio/<itemId>/` directory is left behind.

## 3. Module map

**Module 1: core data and the Markdown compiler**
```
lib/core/config/app_config.dart          AppConfig.appName (branding, 1 of 2)
lib/core/markdown/markdown.dart          barrel
lib/core/markdown/block_parser.dart      headings, paragraphs, lists, quotes, code
lib/core/markdown/inline_cleaner.dart    strips **, *, `, [label](url) and similar
lib/core/markdown/sentence_splitter.dart
lib/core/markdown/compiled_document.dart DisplayBlock, SentenceSegment, headings
lib/core/markdown/markdown_compiler.dart
lib/core/database/database.dart          barrel
lib/core/database/app_database.dart      schema
lib/core/database/item_repository.dart   create, list, get, segments, delete
lib/core/database/playback_state_repository.dart
lib/core/database/marker_repository.dart
lib/core/database/settings_repository.dart
test/markdown_compiler_test.dart, test/database_test.dart
```

**Module 2: Kokoro, the look-ahead cache, playback and the media session**
```
lib/core/audio/kokoro_engine.dart        isolate + sherpa_onnx OfflineTts
lib/core/audio/kokoro_model_files.dart   internal <support>/kokoro/ with adb fallback, problems() size checks
lib/core/audio/kokoro_voice_catalog.dart 54 voices, sid order = voices.bin
lib/core/audio/audio_encoder.dart        tts/encoder channel
lib/features/player/look_ahead_audio_cache.dart
lib/features/player/media_session_bridge.dart   tts/player + events, PlayerEvent types
lib/features/player/playback_controller.dart    cursor, buffering, interruptions, markers
android/app/src/main/kotlin/dev/local/tts/
  TtsApplication.kt  MainActivity.kt  PlaybackService.kt  DartControlledPlayer.kt
  PlayerChannel.kt   PlayerHub.kt     PlayerEventForwarder.kt
  CallMonitor.kt     EncoderChannel.kt  M4aEncoder.kt
android/app/src/main/res/drawable/ic_marker.xml
android/app/src/main/res/values/strings.xml     app_name (branding, 2 of 2), action_save_marker
SETUP_MODELS.md                                  adb push of the Kokoro model (not bundled)
test/playback_controller_test.dart, test/fakes.dart
```

**Module 3: UI, reader, markers, settings and haptics**
```
lib/main.dart, lib/app_services.dart     entry point, DynamicColorBuilder, composition root
lib/core/ui/app_theme.dart               M3 light/dark from dynamic color
lib/core/ui/motion.dart                  spring press scale (0.97)
lib/core/ui/tabular.dart                 tabular figures for counters
lib/core/haptics/haptic_service.dart     tts/haptics channel
android/.../HapticChannel.kt
lib/core/audio/kokoro_model_importer.dart tts/model_import channel (SAF folder import, optional start path)
android/.../ModelImportChannel.kt, MainActivity.kt (registers it, forwards onActivityResult)
lib/features/library/  library_screen.dart  add_item_screen.dart  model_setup_banner.dart
lib/features/reader/   reader_screen.dart  synced_reader.dart  heading_sheet.dart
lib/features/player/   player_controls.dart
lib/features/markers/  markers_sheet.dart  note_dialog.dart  save_marker_button.dart
lib/features/settings/ settings_screen.dart  (voice picker; calls reloadVoice)
test/ui_test.dart, test/kokoro_model_files_test.dart
```

**Dependencies between features.** These are deliberate, and `CLAUDE.md` permits them:
- `PlaybackController` (player) is the public API for markers, reader and settings.
- `library` navigates to `reader` and `settings` by importing their screens.
- `reader` composes `markers` and `player` widgets.

## 4. Native verification checklist

This container has no JDK and no Android SDK, so native code is built only in CI.
- CI run 48602743644 built a release APK from commit `1647006`. That build predates `ModelImportChannel.kt`.
- No one has yet confirmed that the app's Kotlin classes are actually in that APK, or that it runs on a device.
- `.github/workflows/build-android.yml` is manual-only (`workflow_dispatch`). Build locally, or run it from the Actions tab.

Treat every item below as unverified until it has been checked on a device.

**Build configuration**
- [ ] `settings.gradle.kts`: AGP `9.3.1` and Kotlin `2.4.20` with `android.builtInKotlin=false` / `android.newDsl=false`. The app module applies no `kotlin-android` plugin id, so check that the `.kt` sources get compiled at all.
- [ ] Gradle wrapper `9.5.0`. `gradlew` and `gradle-wrapper.jar` are gitignored. The Flutter tool should regenerate them.
- [ ] `androidx.media3:media3-exoplayer:1.8.0` and `media3-session:1.8.0`. Guava (`ListenableFuture`, `Futures`, `ImmutableList`) and `androidx.core` (`ContextCompat`) are used without being declared, so they must come in transitively.
- [ ] Plugin native libraries resolve: `sherpa_onnx` 1.13.8 (ONNX Runtime `.so` for arm64), `sqflite`, `path_provider` and `dynamic_color`.

**Media3 APIs used** (`PlaybackService.kt`, `PlayerChannel.kt`, `DartControlledPlayer.kt`, `PlayerEventForwarder.kt`, `PlayerHub.kt`)
- [ ] `ExoPlayer.Builder.setAudioAttributes(attrs, handleAudioFocus = false)`, `setHandleAudioBecomingNoisy`, `setWakeMode(C.WAKE_MODE_LOCAL)`
- [ ] `MediaSession.Builder.setMediaButtonPreferences(...)` (newer API, replaces `setCustomLayout`) and `setSessionActivity`
- [ ] `CommandButton.Builder(CommandButton.ICON_UNDEFINED)` + `setCustomIconResId`
- [ ] `MediaSession.ConnectionResult.AcceptedResultBuilder`, `DEFAULT_SESSION_COMMANDS`, `onCustomCommand`
- [ ] `MediaSessionService.onUpdateNotification(session, startInForegroundRequired)` override
- [ ] `ForwardingPlayer` overrides (`play`, `pause`, `setPlayWhenReady`, `seekTo{Next,Previous}[MediaItem]`, `getAvailableCommands`, `isCommandAvailable`) under `@OptIn(UnstableApi::class)`
- [ ] `MediaController.Builder(...).buildAsync()` + `SessionToken`

**Platform APIs**
- [ ] `HapticChannel.kt`: `VibrationEffect.Composition.PRIMITIVE_{CLICK,THUD,LOW_TICK}`, `areAllPrimitivesSupported`, `VibratorManager` (API 31) and `Settings.System.HAPTIC_FEEDBACK_ENABLED`. Check that the `when` branch on `@Suppress` compiles.
- [ ] `CallMonitor.kt`: `AudioManager.addOnModeChangedListener` (API 31) and the deprecated `PhoneStateListener` / `LISTEN_CALL_STATE` (no permission declared; fine below API 31)
- [ ] `M4aEncoder.kt`: `MediaCodec` AAC encoder + `MediaMuxer` MPEG-4. Check that the `.m4a` files play back in ExoPlayer.
- [ ] `ModelImportChannel.kt`:
  - `ACTION_OPEN_DOCUMENT_TREE` via `startActivityForResult`, with `EXTRA_INITIAL_URI` from `DocumentsContract.buildDocumentUri("com.android.externalstorage.documents", …)`
  - `DocumentsContract.getTreeDocumentId` / `buildChildDocumentsUriUsingTree` / `buildDocumentUriUsingTree`
  - the staging folder followed by rename
  - `MainActivity`'s `configureFlutterEngine` / `cleanUpFlutterEngine` overrides with a cached engine
- [ ] `TtsApplication.kt`: `FlutterEngineCache` plus `MainActivity.getCachedEngineId` / `shouldDestroyEngineWithHost`

**Dart ↔ native contracts that only a device can exercise**
- [ ] `sherpa_onnx` API in the isolate: `initBindings()`, `OfflineTtsKokoroModelConfig(model, voices, tokens, lexicon, dataDir)`, `generate(text, sid)`, `free()`. Verified on Linux aarch64 with sherpa-onnx 1.13.8 and the real `kokoro-multi-lang-v1_0`: US → GB → US switching works, "In 2026, revenue grew 14% to $3.5M on Kubernetes." is spoken in full, and a truncated `model.onnx` gives the new diagnostic. Still to measure: the real-time factor on the phone with 2 threads.
- [ ] Channel names and argument keys match on both sides: `tts/player`, `tts/player/events`, `tts/encoder`, `tts/haptics`, `tts/model_import`.
- [ ] On-device PRD checks:
  - Brave keeps playing while the app speaks.
  - During a call playback pauses, and after the call it resumes one sentence back.
  - Notification "Save marker" works.
  - Importing works on Android 11+, both by picking the folder and by typing a path (for example `/storage/emulated/0/My github/kokoro-multi-lang-v1_0`).
  - Playback continues with the screen off.
  - The cursor survives killing the app.
