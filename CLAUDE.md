# Unfold

A private voice journal for iPhone. Capture freely. Organize automatically. Reflect when you choose.

The product owner makes product, scope and architecture decisions. Make ordinary engineering calls yourself and say what you chose. When a product decision is needed, stop and ask with options, tradeoffs and a recommendation.

## Non-negotiables

- **Unfold never sends anything itself; the user can choose to share an entry.** Sharing is per entry, through the iOS share sheet only. Everything else stays on the device. No network code, no accounts, no analytics, no cloud AI. `scripts/check-privacy.sh` enforces this; never weaken it.
- **On-device model only.** Use `SystemLanguageModel.default` (Foundation Models). Never `PrivateCloudComputeLanguageModel`, never a cloud fallback.
- **Fictional data only** in code, tests, fixtures, screenshots and PRs.
- **No new third-party dependencies** without product owner approval.
- **MVP scope is fixed.** Out of scope: prompts, mood, streaks, reminders, health, cloud sync, subscriptions, chat, "digital twin" ideas, psychological judgments or advice.

## What the AI organizes

Labels for passages (not every passage needs one):
- **Observation:** something experienced, noticed or considered.
- **Intention:** something the speaker might want to do.
- **Commitment:** something the speaker has decided to do.
- **Reported action:** something the speaker says they have actually done.
- **Theme:** a subject that emerges within or across entries.

Classify by meaning, not exact phrases or tense. Validate conservatively: every result must point to an exact quote from the transcript, and when evidence is weak, leave the passage unlabeled. An intention is linked to a later reported action only with supporting quotes; otherwise it stays unconfirmed. Recurring themes and connected thoughts matter as much as intention tracking.

## Layout

- `Unfold/` – the iPhone app: SwiftUI screens, recorder, player. Files added here are picked up by Xcode automatically.
- `UnfoldKit/` – logic and storage as a Swift package (SwiftData, transcription, processing). Put logic here so it can be tested on the Mac.
- `scripts/` – `test.sh` (privacy check + logic tests), `check-privacy.sh`.

## Commands

```sh
./scripts/test.sh                              # must pass before every PR
UNFOLD_SPEECH_TESTS=1 ./scripts/test.sh        # also runs Apple's speech model on fictional audio
xcodebuild -project Unfold.xcodeproj -scheme Unfold -destination 'generic/platform=iOS' -derivedDataPath /tmp/unfold-dd CODE_SIGNING_ALLOWED=NO build   # compile check, no signing
```

Only the coordinator session installs builds on the product owner's iPhone.

### Simulator

Use the one shared simulator, **"Unfold iPhone"** (iPhone 18 Pro Max, iOS 27.0). Don't create or boot other simulators: each one costs a lot of CPU.

```sh
xcrun simctl boot "Unfold iPhone"   # ignore "already booted"
xcodebuild -project Unfold.xcodeproj -scheme Unfold -destination 'platform=iOS Simulator,name=Unfold iPhone' -derivedDataPath /tmp/unfold-dd build
xcrun simctl install "Unfold iPhone" /tmp/unfold-dd/Build/Products/Debug-iphonesimulator/Unfold.app
xcrun simctl launch "Unfold iPhone" io.github.globoivic.unfold
xcrun simctl io "Unfold iPhone" screenshot /tmp/unfold.png
```

Use it to check screens, layout and dark mode before a PR. The simulator can't transcribe (Apple ships no speech model there; entries fail with "language isn't supported"). The on-device language model does run there, via the Mac's Apple Intelligence. To see organized entries, put a fictional transcript into an entry in the simulator app's SwiftData store (`xcrun simctl get_app_container "Unfold iPhone" io.github.globoivic.unfold data`), set it to transcribed with analysis pending, and relaunch. Speech, speed and real recordings still need the iPhone.

## Code conventions

- Swift 6, iOS 26 minimum, built and tested with Xcode 27. Types default to the main actor.
- Closures that iOS or SwiftUI may call on a background thread (color providers, render callbacks, system handlers) must be `nonisolated` / `@Sendable`, or the app crashes at runtime (see issue #2).
- Audio is written to disk and the entry saved before any processing. Every processing step must be safe to re-run after a crash.
- Use Swift Testing (`@Test`, `#expect`). Name tests by the behavior they protect.
- Keep comments short and about why, not what.

## Workflow

- Work in your own worktree and branch. Don't edit files another open task owns.
- One GitHub issue per task. Open a PR into `main` whose description says `Closes #N`.
- Run `./scripts/test.sh` before opening the PR and say in the PR what you verified and what you couldn't (for example, anything that needs the iPhone).
- Fill in the PR template, including the decisions the product owner made with you.
- Never merge your own PR. Never add AI attribution to commits or PRs.
- When you open the PR, message the session that started you with the link.

Tracking: project board https://github.com/users/GloBoiVic/projects/4 (Now, In review, Next, Later, Done).
