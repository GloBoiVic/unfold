# Unfold

Your private space to think out loud.

Unfold is a private, open-source, voice-first notebook for iPhone. Record a thought, a journal entry or an idea; Unfold saves it, transcribes it on the device and keeps your words and audio together so you can listen, read along, share an entry or hand the transcript to another tool.

- One tap to record. Recording keeps going in the background, with a Live Activity on the lock screen and in the Dynamic Island.
- On-device transcription with word timings, so the transcript follows along as you listen.
- Lock screen, Control Center and Dynamic Island playback controls.
- An optional summary of an entry by Apple's on-device model, only when you ask for one. Your transcript is never changed.
- Share an entry through the iOS share sheet as Markdown, optionally with the audio.
- Face ID lock.

## Privacy

Unfold never sends anything anywhere by itself.

- Recordings, transcripts and summaries are kept in the app's private storage on your iPhone. Like other app data, they are included in your iPhone backups (iCloud or computer), if you use them.
- Transcription uses Apple's on-device speech model. Summaries use Apple's on-device language model (`SystemLanguageModel` in Foundation Models), never Private Cloud Compute or any cloud service.
- There are no accounts, analytics, servers or third-party dependencies, and no network code. `scripts/check-privacy.sh` fails the tests if known network or cloud APIs appear in the app's code, and CI runs it on every change.
- Unfold itself only sends something when you share an entry through the share sheet.

Once the speech model for your language is installed, Unfold works in Airplane Mode.

## Requirements

- Xcode 27 on a Mac.
- An iPhone with iOS 26 or later. Transcription needs the speech model for your language, which iOS downloads on first use. Summaries need an Apple Intelligence iPhone with Apple Intelligence turned on.
- The iOS Simulator runs the app but can't transcribe: Apple ships no speech model there.

## Build and Run

1. Clone the repository and open `Unfold.xcodeproj`.
2. Select the `Unfold` target, then **Signing & Capabilities**. Choose your own team and change the bundle identifier to one of yours (for example `com.yourname.unfold`). Do the same for the `UnfoldWidgets` target, keeping it under the app's identifier (`com.yourname.unfold.widgets`).
3. Choose your iPhone as the destination and press Run.

A free Apple account works for running on your own iPhone, but the app then stops opening after 7 days until you run it from Xcode again.

## Test

```sh
./scripts/test.sh                          # privacy check plus the logic tests (runs on the Mac, no simulator)
UNFOLD_SPEECH_TESTS=1 ./scripts/test.sh    # also runs Apple's speech model on fictional audio
UNFOLD_SUMMARY_EVAL=1 ./scripts/test.sh    # also writes summaries of fictional entries with the on-device model
```

The summary evaluation needs Apple Intelligence turned on for the Mac. All test data is fictional.

## Layout

- `Unfold/` – the iPhone app: SwiftUI screens, recorder, player
- `UnfoldKit/` – logic and storage as a Swift package, tested on the Mac
- `UnfoldWidgets/`, `Shared/` – the Live Activity for recording and playback
- `scripts/` – the test runner and the privacy check
- `docs/BRIEF.md` – what Unfold is, its scope and the product decisions so far
- `AGENTS.md` – rules for anyone, person or coding agent, changing the code

## About This Project

Unfold is a personal open-source project, built around my own needs and shared in case it's useful to someone else. You're welcome to read it, build it and adapt it for yourself.

Contributions aren't expected, and there's no commitment to take feature requests, review pull requests or publish releases on any schedule. If you find a security or privacy problem, please report it privately through GitHub's **Report a vulnerability** button on the Security tab.

## License

MIT. See `LICENSE`. Parts adapted from DailyVox are credited in `THIRD_PARTY_NOTICES.md`.
