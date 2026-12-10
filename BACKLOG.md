# Backlog

These items are **not in v1**. `PRD.md` v1 is frozen, and its §8 "Future" has no list: it says only that anything not in the PRD is out of scope. The items below were proposed later, and none of them is planned for v1.

Most of them contradict a v1 Non-Goal (§7). Building any of them needs a **new PRD version** first. Until then, `CLAUDE.md` requires that requests for them be rejected.

| # | Item | v1 status |
|---|---|---|
| 1 | In-item search | Non-Goal: "No search." |
| 2 | Server GPU voices, with offline download | Non-Goal: "No server-side or cloud voices." Also conflicts with "no network calls at runtime." |
| 3 | On-device ML that detects climaxes or emotion and adapts background audio to it | Non-Goal: "No built-in music, and no audio mixing." |
| 4 | iOS, multi-device sync | Non-Goal: "No iOS and no web." §1: "No accounts, no sync." |
| 5 | Pronunciation dictionary | Not listed, so out of scope under §8 |
| 6 | Item editing | Non-Goal: "No editing of items after they are pasted." |

## Release chore: final brand name

The working title is `Listen`, and the package id is the placeholder `dev.local.tts`. This chore is in scope at any time:

1. `lib/core/config/app_config.dart`: `AppConfig.appName`
2. `android/app/src/main/res/values/strings.xml`: `app_name`
3. `android/app/build.gradle.kts`: `applicationId`.
   - If it changes, the model folder path changes with it: update `SETUP_MODELS.md`, and push the model files again.
   - `namespace` and the Kotlin package `dev.local.tts` can stay as they are.
