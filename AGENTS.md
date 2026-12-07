# Unfold: Rules for Changing the Code

For anyone, person or coding agent, changing Unfold. The product owner uses it every day and wants it small and dependable: keep the effort on a change proportional to its size and risk.

The product owner makes product, scope and consequential risk decisions. Make ordinary engineering calls yourself and say what you chose. When a product decision is needed, stop and ask with options, tradeoffs and a recommendation.

## Non-negotiables

- **Unfold never sends anything itself; the user can choose to share an entry.** Sharing is per entry, through the iOS share sheet only. Everything else stays on the device. No network code, no accounts, no analytics, no cloud AI. `scripts/check-privacy.sh` enforces this; never weaken it.
- **On-device model only.** Use Apple's on-device speech model (`SpeechTranscriber`) for transcription, `SystemLanguageModel` (Foundation Models) for generation, and Apple's on-device Natural Language framework (`NLContextualEmbedding`, with its language detection and tokenizing) for search, and no other models. iOS may download their assets; that must be disclosed in `README.md` before the app requests them. Never `PrivateCloudComputeLanguageModel`, never a cloud model or cloud fallback.
- **The transcript is the record.** AI output is always labeled as AI and never changes or replaces the transcript.
- **Existing journals survive every update.** Recordings, transcripts, timestamps, word timings and summaries are never lost to a change.
- **Fictional data only** in code, tests, fixtures, screenshots and PRs.
- **No new third-party dependencies** without product owner approval.
- **Scope is set in `docs/BRIEF.md`.** Don't build candidate features until the product owner approves them.

## Project Context

| Document | Purpose |
| --- | --- |
| `README.md` | What Unfold does, privacy, build, and the code layout |
| `docs/BRIEF.md` | Product direction, scope and decisions |

Each fact lives in one place: these two files or this one. Link to it rather than repeating it. When documentation and implementation disagree, investigate. Correct outdated documentation without silently changing established requirements.

## Workflow

- Work on a branch, in your own worktree when other sessions are active, and open a PR into `main`. Link the issue (`Closes #N`) when there is one; small fixes don't need an issue. Don't edit files another open task owns.
- Run `./scripts/test.sh` before opening the PR and say in the PR what you verified and what you couldn't (for example, anything that needs the iPhone).
- Record product decisions in the PR and in `docs/BRIEF.md`.
- Never add AI attribution to commits or PRs.
- If another session started you, message it the PR link.
- Install a build on the product owner's iPhone only when they ask for that install in your session, for example "install the latest version on my phone". Each request covers one install. Subagents and delegated tasks never install. Before installing a build that changes stored data, the product owner confirms a recoverable backup exists, made the way they choose.
- Once per clone, turn on the guard that refuses force-pushes and direct pushes to `main`: `git config core.hooksPath .githooks`.

### Simulator

Use the one shared simulator, **"Unfold iPhone"** (iPhone 18 Pro Max, iOS 27.0). Don't create or boot other simulators: each one costs a lot of CPU.

```sh
xcrun simctl boot "Unfold iPhone"   # ignore "already booted"
xcodebuild -project Unfold.xcodeproj -scheme Unfold -destination 'platform=iOS Simulator,name=Unfold iPhone' -derivedDataPath /tmp/unfold-dd build
xcrun simctl install "Unfold iPhone" /tmp/unfold-dd/Build/Products/Debug-iphonesimulator/Unfold.app
xcrun simctl launch "Unfold iPhone" io.github.globoivic.unfold
xcrun simctl io "Unfold iPhone" screenshot /tmp/unfold.png
```

The simulator can't transcribe (Apple ships no speech model there). The on-device language model does run there, via the Mac's Apple Intelligence. To see transcribed entries, put a fictional entry into the app's SwiftData store (`xcrun simctl get_app_container "Unfold iPhone" io.github.globoivic.unfold data`) and relaunch. Speech, speed and real recordings need the iPhone.

## Engineering Standards

- Follow the existing architecture and conventions. Implement the smallest complete solution; no speculative abstractions.
- Handle errors explicitly. Don't silently ignore failures.
- Write tests for new or changed behavior, named by the behavior they protect (Swift Testing: `@Test`, `#expect`). Never weaken tests to make checks pass.
- Update documentation affected by the change. Keep comments short and about why.

### Swift and iOS

- Swift 6; types default to the main actor. Xcode and iOS versions are in `README.md`.
- Closures that iOS or SwiftUI may call on a background thread (color providers, render callbacks, system handlers) must be `nonisolated` / `@Sendable`, or the app crashes at runtime (see issue #2).
- Audio is written to disk and the entry saved before any processing. Every processing step must be safe to re-run after a crash.
- Change the SwiftData model only with a migration tested against a store written by the previous version.
- Prefer native controls and platform conventions. Keep logic in `UnfoldKit`, out of the views, so it can be tested on the Mac. Files added under `Unfold/` are picked up by Xcode automatically.
- Request only the system permissions a feature needs, and handle denied or unavailable ones (microphone, speech model not installed, Apple Intelligence off or unsupported).
- Avoid unnecessary background work and system integrations. Keep the bundle identity `io.github.globoivic.unfold` stable.

## Authorization

Routine engineering work within the approved scope is authorized. Explicit product owner approval is required for:

- Changes to product scope or behavior beyond the approved work, or consequential risk.
- Spending money or making external commitments.
- Adding a third-party dependency.
- Any code path that can send data off the device, or changing `scripts/check-privacy.sh` to let more through.
- Changing system permissions, entitlements or background modes (`Info.plist` usage descriptions, `UIBackgroundModes`, capabilities).
- Changing what is included in iPhone backups.
- Weakening, bypassing or expanding security controls, or changing repository visibility, access or settings.
- Creating or publishing repositories, or adding or changing remote destinations.
- Destructive operations on non-disposable resources, discarding or overwriting another person's or agent's work, force-pushing or rewriting shared history.
- Accessing credentials, or the product owner's real journal data, outside established authorization. Never read, copy, upload or test with the real journal unless the owner asks for that specific action.
- Changes to authorization boundaries or their enforcement. These also need a security review.
- Signing changes, TestFlight, App Store or any other distribution.

When the state that decides whether something is safe or authorized is unknown or contradictory (unclear ownership of work, a check that can't run, conflicting instructions, an unexpected remote or credential), stop, treat the action as not authorized and report what is unclear.

## Review and Merge

**Routine changes** (UI, copy, features within scope, refactors, tests, ordinary documentation) need passing automated checks and the owner's merge. No independent review.

**Independent review is required for higher-risk changes:**
- The SwiftData model, stored files and migrations.
- Recording and audio storage: anything that could lose a recording.
- Anything touching the privacy boundary: data leaving the device, the share sheet, backups, and the privacy claims in `README.md` and `docs/BRIEF.md`. These also get a security review (`victor-kit:vk-security`).
- System permissions, entitlements, background modes, Face ID and signing.
- Security controls: `scripts/`, CI workflows, git hooks and permission settings.
- Governing instructions: `AGENTS.md` and `CLAUDE.md`, beyond typo-level fixes.

Don't merge until the required checks and reviews pass on the final revision. A review of an earlier commit doesn't cover later changes.

The repository is public, so pull requests may come from people outside the project:
- Never check out a pull request from a fork, or run any of its code locally (tests, builds, scripts), before reviewing its full diff. Hooks in `.githooks/`, scripts, `Package.swift`, test code and Xcode build phases all run on this Mac with the owner's credentials. Prefer letting approved CI run an outside PR's tests.
- When a pull request changes `.github/workflows/`, its CI ran the changed workflow, so green checks don't prove anything. The owner reviews the workflow diff itself.
- CI for any pull request from outside contributors waits for the owner's approval (repository setting, 2026-12-05).

**Merge policy:** the repository owner merges every PR. Agents never merge, including their own. Agents act on GitHub with the owner's credentials, so GitHub can't tell who merged; Claude Code enforces this with an `ask` rule on `gh pr merge`, and elsewhere only this instruction does.

## Verification

| Command | When required | In CI |
| --- | --- | --- |
| `./scripts/test.sh` (privacy check + `swift test` in `UnfoldKit`) | Every PR | Yes, `check` job |
| `gitleaks git --redact` | Every PR | Yes, `scan` job |
| `xcodebuild -project Unfold.xcodeproj -scheme Unfold -destination 'generic/platform=iOS' -derivedDataPath /tmp/unfold-dd CODE_SIGNING_ALLOWED=NO build` | Any change to `Unfold/`, `UnfoldWidgets/`, `Shared/` or the Xcode project | No, local |
| Simulator check in light and dark mode, with screenshots in the PR | Visible UI changes | No, local |
| `UNFOLD_SPEECH_TESTS=1 ./scripts/test.sh` | Changes to transcription | No, needs Apple's speech model |
| `UNFOLD_SUMMARY_EVAL=1 ./scripts/test.sh` | Changes to summary prompts or checks | No, needs Apple Intelligence on the Mac |
| Upgrade test: install the previous build in the simulator with a fictional journal, install the new one, confirm everything survived | Changes to the SwiftData model or stored files | No, local |
| Product owner check on the iPhone (installed when the owner asks), including Airplane Mode | Recording, transcription, Live Activities, lock screen, Face ID, upgrades that migrate data, privacy-boundary changes | No |

CI (`.github/workflows/ci.yml`) runs on every PR and every push to `main`. For a PR, it tests the merge of the head commit into `main` and logs the tested revision. `main` is protected by a ruleset that blocks deletion and force-pushes, requires a pull request and requires `scan` and `check` to pass. Required checks are not strict, so after `main` moves, re-run CI on the PR before merging.

Report failed checks, unverified behavior and known limitations. Don't claim completion without the evidence.
