# PRD — Offline Markdown Listener (v1, FROZEN)

**Status:** Signed off · v1 scope frozen · Changes require a new PRD version.

## 1. Product

- **Platform:** Android only, built with **Flutter**.
- **Connectivity:** Fully offline. No network calls at runtime.
- **Audience:** A personal tool for one user. No accounts, no sync, no sharing.

## 2. Core Function

Read and listen to pasted, AI-written **Markdown summaries** (each ≤ 10 minutes of speech).

| Requirement | Detail |
|---|---|
| TTS engine | On-device **Kokoro-82M** |
| Voices | **54** selectable Kokoro voices |
| Live highlight | The sentence being spoken is highlighted in the reader |
| Auto-scroll | The reader follows playback. **Manual scrolling never moves playback.** |
| Tap to jump | Tapping a sentence moves playback to that sentence |
| Shared cursor | One cursor per item (`sentenceIndex`) is shared by the reader and the player |
| Persistence | `sentenceIndex` is saved **on every change** and survives an app kill or a reboot |

## 3. Controls

- Play / pause.
- **Previous sentence:** if playback is mid-sentence, restart the current sentence. A quick double-tap goes back one more sentence.
- **Next sentence.**
- **Previous / next section:** jump between headings. Both are **disabled when the item has no headings**.
- **Heading jump list:** pick any heading to jump there.
- **Speed:** pitch is preserved.
- **Voice volume:** adjusts only the speech volume.
- **Background and screen-off playback.**
- **Earphone and lock-screen media controls.**

## 4. Interruptions and Audio Coexistence

- When a phone call or other audio interruption starts, playback pauses. When it ends, playback resumes from the **previous sentence**.
- **Brave (browser) music keeps playing untouched** while speech plays. The app never ducks, pauses or stops other apps' audio.

## 5. Markers

- A **one-tap button in the media notification** saves a marker at the current sentence. No typing is needed.
- An **in-app notes list** shows the markers. Tapping a marker jumps playback to it.
- Each marker can have an optional **one-line typed note**, which can be added or edited.

## 6. Audio Pipeline

- Speech is generated **ahead of playback** and cached on the phone as **compressed audio**.
- If generation falls behind playback, playback pauses briefly and shows **"buffering"**. Text is **never skipped**.
- Markdown symbols (`#`, `**`, `*`, bullets, `[label](url)` link syntax) are **never spoken**.
- **Deleting an item** removes its text, cached audio, saved position and markers.

## 7. Strict Non-Goals (v1)

- No built-in music, and no audio mixing.
- No editing of items after they are pasted.
- No voice notes.
- No search.
- No folders or tags.
- No server-side or cloud voices.
- No iOS and no web.

## 8. Future

Anything not listed above is **out of scope** for v1.
