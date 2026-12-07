# Unfold

Your private space to think out loud.

Unfold is a private, open-source, voice-first notebook for iPhone. Record a thought, a journal entry or an idea; Unfold saves it, transcribes it on the device and keeps your words and audio together so you can listen, read along, share an entry or hand the transcript to another tool.

- One tap to record. Recording keeps going in the background, with a Live Activity on the lock screen and in the Dynamic Island.
- On-device transcription with word timings, so the transcript follows along as you listen. Each recording is saved before it is transcribed, and work interrupted by a crash or a closed app resumes on the next launch. Older entries can be re-transcribed.
- Lock screen, Control Center and Dynamic Island playback controls.
- An optional summary of an entry by Apple's on-device model, only when you ask for one. Your transcript is never changed.
- Share an entry through the iOS share sheet as Markdown, optionally with the audio.
- Explore: search every entry for a word, a name or a time ("the garden last spring"). Results are your own passages, each playable from that moment, and are reordered by meaning on the device when Apple's language files are there. Searches aren't saved.
- Face ID lock.

## Privacy

Unfold never sends anything anywhere by itself.

- Recordings, transcripts and summaries are kept in the app's private storage on your iPhone. Like other app data, they are included in your iPhone backups (iCloud or computer), if you use them.
- Transcription uses Apple's on-device speech model. Summaries use Apple's on-device language model (`SystemLanguageModel` in Foundation Models), never Private Cloud Compute or any cloud service.
- Search runs on your iPhone. Its index is a copy of your transcripts' words in the app's Caches folder, with the same file protection as the journal and outside iPhone backups; iOS may clear it, and Unfold rebuilds it from the journal. Deleting or re-transcribing an entry removes its old words from the index's files (if Unfold is interrupted first, at its next launch). Searches aren't saved. Journal text never goes to Spotlight, Siri suggestions or any other system search: results appear only inside Unfold, behind its lock when the lock is on. Unfold allows third-party keyboards: one you've given Full Access can see what you type into search and send it elsewhere, as it can in any app.
- iOS may download Apple's on-device language assets for search, the same way it downloads the speech model. To also search by meaning, Unfold asks iOS for them (`NLContextualEmbedding` in Natural Language) when you open Explore once you have a transcribed entry, and again on later visits until they're there; if they aren't on your iPhone yet, iOS downloads them from Apple. Unfold itself sends nothing, and no journal text is involved in the download. Until they're there, or in a language they don't cover, search falls back to keyword and date search.
- There are no accounts, analytics, servers or third-party dependencies, and no network code. `scripts/check-privacy.sh` fails the tests if known network or cloud APIs appear in the app's code, UnfoldKit's tests or the validation host app (`ValidationHost/`), and CI runs it on every change.
- Unfold itself only sends something when you share an entry through the share sheet.

Once the speech model for your language is installed, Unfold works in Airplane Mode. Search works there too, but falls back to keyword and date search until Apple's language assets for search are on the iPhone.

## Requirements

- Xcode 27 on a Mac.
- An iPhone with iOS 26 or later. Transcription needs the speech model for your language, which iOS downloads on first use. Searching by meaning needs Apple's language assets for search, which iOS downloads when you first open Explore with a transcribed entry; without them, search matches keywords and dates. Summaries need an Apple Intelligence iPhone with Apple Intelligence turned on.
- The iOS Simulator runs the app but can't transcribe: Apple ships no speech model there.

## Build and Run

1. Clone the repository and open `Unfold.xcodeproj`.
2. Select the `Unfold` target, then **Signing & Capabilities**. Choose your own team and change the bundle identifier to one of yours (for example `com.yourname.unfold`). Do the same for the `UnfoldWidgets` target, keeping it under the app's identifier (`com.yourname.unfold.widgets`).
3. Choose your iPhone as the destination and press Run.

A free Apple account works for running on your own iPhone, but the app then stops opening after 7 days until you run it from Xcode again.

## Test

```sh
./scripts/test.sh   # privacy check plus the logic tests, on the Mac (no simulator)
```

All test data is fictional. Checks that need Apple's speech or language models, and when each is required, are in `AGENTS.md` under Verification.

## Layout

- `Unfold/` – the iPhone app: SwiftUI screens, recorder, player
- `UnfoldKit/` – logic and storage as a Swift package (SwiftData, transcription, summaries, search), tested on the Mac
- `UnfoldWidgets/`, `Shared/` – the Live Activity for recording and playback, and the types it shares with the app
- `ValidationHost/` – an empty app, separate from Unfold, that only hosts UnfoldKit's research tests on a physical iPhone (`docs/research/iphone-validation.md`)
- `scripts/` – `test.sh`, the privacy check `check-privacy.sh`, and `iphone-validation.sh`
- `docs/BRIEF.md` – product direction, scope and decisions
- `docs/research/` – research notes, including the journal memory benchmark (`evaluation.md`)
- `AGENTS.md` – rules for anyone, person or coding agent, changing the code

## About This Project

Unfold is a personal open-source project, built around my own needs and shared in case it's useful to someone else. You're welcome to read it, build it and adapt it for yourself.

Contributions aren't expected, and there's no commitment to take feature requests, review pull requests or publish releases on any schedule. If you find a security or privacy problem, please report it privately through GitHub's **Report a vulnerability** button on the Security tab.

## License

MIT. See `LICENSE`. Parts adapted from DailyVox are credited in `THIRD_PARTY_NOTICES.md`.
