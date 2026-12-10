# CLAUDE.md — Single Source of Truth

## Scope lock
- `PRD.md` (v1, frozen) is the only scope. **Reject** any request that falls under its Non-Goals or Future sections, and say why.
- **Zero dead code:** no speculative abstractions, unused parameters, commented-out code or "for later" hooks.
- Build in modules. Do not start the next module until the current one compiles cleanly (`flutter analyze` shows no issues and `flutter test` passes).

## Architecture: vertical feature slices
```
lib/
  core/              shared infrastructure (config, markdown compiler, database, haptics)
  features/
    library/         list of items, paste a new item, delete an item
    reader/          rendered blocks, sentence highlight, auto-scroll, tap to jump
    player/          Kokoro playback, look-ahead cache, media session, interruptions
    markers/         notification marker, notes list, one-line notes
    settings/        voice selection
```
- A feature depends on `core/`. It never imports another feature's internals.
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
