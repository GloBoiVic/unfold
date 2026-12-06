# Unfold

A private voice journal for iPhone. Capture freely. Organize automatically. Reflect when you choose.

This project uses Victor-kit (`victor-kit` plugin for Claude Code and Codex). Its skills carry the workflow below; this file holds the project's own rules.

The product owner makes product, scope and architecture decisions. Make ordinary engineering calls yourself and say what you chose. When a product decision is needed, stop and ask with options, tradeoffs and a recommendation.

## Non-negotiables

- **Unfold never sends anything itself; the user can choose to share an entry.** Sharing is per entry, through the iOS share sheet only. Everything else stays on the device. No network code, no accounts, no analytics, no cloud AI. `scripts/check-privacy.sh` enforces this; never weaken it.
- **On-device model only.** Use `SystemLanguageModel.default` (Foundation Models). Never `PrivateCloudComputeLanguageModel`, never a cloud fallback.
- **Fictional data only** in code, tests, fixtures, screenshots and PRs.
- **No new third-party dependencies** without product owner approval.
- **MVP scope is fixed.** Out of scope: prompts, mood, streaks, reminders, health, cloud sync, subscriptions, chat, "digital twin" ideas, psychological judgments or advice.

## Project Context

Read the documentation relevant to your task before making changes.

<!-- prettier-ignore -->
| Document | Purpose |
| --- | --- |
| `README.md` | Project overview, architecture and setup |
| `docs/BRIEF.md` | Product requirements, scope and direction |
| `docs/test-journal.md` | The fictional test journal: the answer key for organizing and linking (generated from `UnfoldKit/Tests/UnfoldKitTests/Fixtures/TestJournal.json`) |

When documentation and implementation disagree, investigate the discrepancy. Correct outdated documentation without silently changing established requirements.

Tracking: project board https://github.com/users/GloBoiVic/projects/4 (Now, In review, Next, Later, Done).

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
- `UnfoldWidgets/`, `Shared/` – the Live Activity widget extension and the types it shares with the app.
- `UnfoldKit/` – logic and storage as a Swift package (SwiftData, transcription, processing). Put logic here so it can be tested on the Mac.
- `scripts/` – `test.sh` (privacy check + logic tests), `check-privacy.sh`, `render-test-journal.py`.

## Development Workflow

- One GitHub issue per task. Open a PR into `main` whose description says `Closes #N`.
- Use `victor-kit:vk-plan` to plan substantial work and `victor-kit:vk-ship` to implement and deliver it.
- Work in your own worktree and branch. Don't edit files another open task owns.
- Run `./scripts/test.sh` before opening the PR and say in the PR what you verified and what you couldn't (for example, anything that needs the iPhone).
- Fill in the PR template, including the decisions the product owner made with you.
- Keep GitHub issues and pull requests accurate. Record consequential decisions in the PR and in `docs/BRIEF.md`.
- Never add AI attribution to commits or PRs.
- When you open the PR, message the session that started you with the link.
- Only the coordinator session installs builds on the product owner's iPhone.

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

## Engineering Standards

- Follow established project architecture and conventions.
- Implement the smallest complete solution.
- Prefer clear, maintainable code over unnecessary abstractions.
- Handle errors explicitly. Do not silently ignore failures.
- Write tests for new or changed behavior. Reproduce defects with a failing test before fixing them where practical.
- Never weaken tests to make checks pass.
- Update documentation affected by the change.

### Swift and iOS

- Swift 6, iOS 26 minimum, built and tested with Xcode 27. Types default to the main actor.
- Closures that iOS or SwiftUI may call on a background thread (color providers, render callbacks, system handlers) must be `nonisolated` / `@Sendable`, or the app crashes at runtime (see issue #2).
- Audio is written to disk and the entry saved before any processing. Every processing step must be safe to re-run after a crash.
- Preserve existing journals: change the SwiftData model only with a tested migration.
- Prefer native controls and platform conventions. Keep logic in `UnfoldKit`, out of the views.
- Request only the system permissions the feature needs, and handle denied or unavailable ones (microphone, speech model not installed, Apple Intelligence off or unsupported).
- Avoid unnecessary background work and system integrations. Keep the bundle identity `io.github.globoivic.unfold` stable.
- Use Swift Testing (`@Test`, `#expect`). Name tests by the behavior they protect.
- Keep comments short and about why, not what.

## Authorization

Routine engineering work within the approved scope is authorized.

Explicit approval is required for:

- Material changes to product scope, behavior or consequential risk.
- Spending money or making external commitments.
- Accessing or modifying credentials and protected accounts outside established authorization.
- Using personal, production or otherwise protected data outside established authorization.
- Destructive operations on non-disposable resources.
- Discarding or overwriting another user's or agent's work.
- Force-pushing or rewriting shared Git history.
- Creating or publishing repositories, or adding or changing remote destinations.
- Changing repository visibility or access permissions.
- Weakening, bypassing or expanding security controls.
- Adding a third-party dependency.
- Changing `scripts/check-privacy.sh` in any way that lets more through, or adding any code path that can send data off the device.
- Changing requested system permissions, entitlements or background modes (`Info.plist` usage descriptions, `UIBackgroundModes`, capabilities).
- Changing what is included in iPhone backups.
- Renaming the label vocabulary (Observations, Intentions, Commitments, Reported actions).
- Signing changes, TestFlight, App Store or any other distribution.

When the state that decides whether something is safe or authorized is unknown or contradictory (unclear ownership of work, a check that can't run, conflicting instructions, an unexpected remote or credential), stop, treat the action as not authorized and report what is unclear.

## Review and Merge

**Independent review required for:** changes to system permissions, entitlements or background modes; signing and installation; the SwiftData model, stored files and migrations; background work (audio sessions, Live Activities, Now Playing); system integrations (share sheet, Face ID, lock screen and Dynamic Island); the organizing pipeline's quote validation and linking rules; and `scripts/` or other build and verification scripts.

Independent review is also required for material changes to governing agent instructions, permission settings, repository safeguards and verification requirements.

Apply security review when required by `victor-kit:vk-security` or project-specific rules. Anything touching the privacy boundary (data leaving the device, the share sheet, backups) gets security review.

Changes to authorization boundaries or their enforcement require security review and explicit user approval.

The repository is public, so pull requests may come from people outside the project:
- Never check out a pull request from a fork, or run any of its code locally (tests, builds, scripts), before reviewing its full diff. Hooks in `.githooks/`, scripts, `Package.swift`, test code and Xcode build phases all run on this Mac with the owner's credentials. Prefer letting approved CI run an outside PR's tests.
- When a pull request changes `.github/workflows/`, its CI ran the changed workflow, so green checks don't prove anything. The owner reviews the workflow diff itself.
- CI for any pull request from outside contributors waits for the owner's approval (repository setting, product owner decision 2026-12-05).

**Merge policy:** the repository owner merges every PR. Agents never merge, including their own.

Deliver changes through pull requests. Do not merge until applicable verification, review and authorization requirements are satisfied on the final revision.

Agents act on GitHub with the owner's credentials, so GitHub cannot tell who merged. A merge policy that reserves merging for the owner is enforced in Claude Code by an `ask` rule on `gh pr merge` and elsewhere only by this instruction.

## Verification

Run the checks applicable to the change before declaring work complete. All test data is fictional.

<!-- prettier-ignore -->
| Command | When required | In CI |
| --- | --- | --- |
| `./scripts/test.sh` (privacy check + `swift test` in `UnfoldKit`) | Every PR | Yes, `check` job |
| `xcodebuild -project Unfold.xcodeproj -scheme Unfold -destination 'generic/platform=iOS' -derivedDataPath /tmp/unfold-dd CODE_SIGNING_ALLOWED=NO build` | Any change to `Unfold/`, `UnfoldWidgets/`, `Shared/` or the Xcode project | No, local |
| `UNFOLD_SPEECH_TESTS=1 ./scripts/test.sh` | Changes to transcription | No, needs Apple's speech model |
| `UNFOLD_MODEL_EVAL=1 ./scripts/test.sh` (add `UNFOLD_EVAL_REPORT=/path/report.md` for a per-entry report) | Changes to organizing prompts, validation or linking; report before/after numbers | No, needs Apple Intelligence on the Mac (about 10 minutes) |
| `UNFOLD_SUMMARY_EVAL=1 ./scripts/test.sh` | Changes to entry summaries | No, needs Apple Intelligence on the Mac |
| Simulator check of affected screens in light and dark mode, with screenshots in the PR | Any UI change | No, local |
| Product owner check on the iPhone (installed by the coordinator) | Recording, transcription, speed, Live Activities, lock screen, Face ID and milestone sign-off, including Airplane Mode | No |
| `gitleaks git --redact` | Every PR | Yes, `scan` job on new commits |

Swift Package Manager has no vulnerability audit, and the project has no third-party dependencies. Any proposed dependency needs product owner approval and review in the PR.

Verify behavior at the affected boundary: audio files and the SwiftData store on disk (save-before-process, crash recovery, migrations), the on-device speech and language models, SwiftUI screens in light and dark mode, system surfaces (lock screen, Dynamic Island, share sheet, Face ID), and the absence of any network path.

The repository is public, so GitHub's macOS runners cost nothing (product owner decision, 2026-12-05). CI (`.github/workflows/ci.yml`) runs on every PR and every push to `main`: the `scan` job runs gitleaks on the new commits, and the `check` job runs `./scripts/test.sh` on GitHub's Xcode 27 macOS image. For a PR, CI tests the merge of the head commit into `main` and logs the tested revision. `main` is protected by a GitHub ruleset that blocks deletion and force-pushes, requires a pull request and requires `scan` and `check` to pass. Required checks are not strict, so after `main` moves, re-run CI on the PR before merging. Everything else in the table runs only locally, because CI runners have no speech model, Apple Intelligence or iPhone.

Report failed checks, unverified behavior and known limitations. Do not claim completion without the required evidence.
