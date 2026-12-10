# CLAUDE.md — Single Source of Truth

## Scope lock
- `PRD.md` (v1, frozen) is the only scope. **Reject** any request that falls under its Non-Goals or Future sections, and say why.
- **Zero dead code:** no speculative abstractions, unused parameters, commented-out code or "for later" hooks.
- Build in modules. Do not start the next module until the current one compiles cleanly (`flutter analyze` shows no issues and `flutter test` passes).

## Architecture: vertical feature slices
```
lib/
  main.dart          entry point, dynamic-color MaterialApp
  app_services.dart  composition root (builds every long-lived service once)
  core/              shared infrastructure
    config/          AppConfig (branding)
    markdown/        deterministic Markdown → blocks + sentence segments
    database/        SQLite schema + repositories
    audio/           KokoroEngine isolate, model files + in-app import, voice catalog, m4a encoder channel
    haptics/         HapticService (tts/haptics channel)
    ui/              theme, motion, tabular figures
  features/
    library/         list of items, paste a new item, delete an item
    reader/          rendered blocks, sentence highlight, auto-scroll, tap to jump
    player/          playback controller, look-ahead cache, media session bridge, controls
    markers/         notes list, one-line notes, in-app save button
    settings/        voice selection
android/app/src/main/kotlin/dev/local/tts/   Media3 service, channels, encoder, haptics, call monitor
test/                compiler, database, controller and widget tests
```
- A feature depends on `core/`. It never imports another feature's internals; it may use another feature's public entry point (`PlaybackController`, a screen, a top-level widget).
- See `ARCHITECTURE.md` for data flow, schema and the native verification checklist; `BACKLOG.md` for out-of-scope items.
- One shared cursor: `playback_state.sentence_index`, persisted on every change.

## Branding (keep it loosely coupled)
- The app title lives **only** in `AppConfig.appName` (`lib/core/config/app_config.dart`) and in `android/app/src/main/res/values/strings.xml` (`app_name`).
- Never hardcode the title anywhere else. A rebrand must be one edit in each of those two files.

## UI
- Follow `.claude/skills/android-craft-ui/SKILL.md` for every UI change.

## Environment (ARM64 Linux container, non-root `node`, `cap_drop: ALL`)
- **No `sudo` and no `apt`.** Use only user-space toolchains under `/home/node` (Flutter SDK: `/home/node/flutter`).
- Keep every project file inside `/workspace/TTS`. Put scratch output in the session scratchpad, never in `/tmp`.
- Verify changes with `flutter analyze` and `flutter test`.
