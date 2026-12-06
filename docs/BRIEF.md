# Unfold

A private voice journal for iPhone. Capture freely. Organize automatically. Reflect when you choose.

## Purpose

Speaking is faster and more honest than typing, but a pile of voice notes is hard to look back on. Unfold lets one person record freely and then quietly organizes what they said: what they noticed, what they might do, what they decided and what they actually did, and which subjects keep coming back. Everything happens on the iPhone. The journal never leaves the device unless the person shares an entry themselves.

The intended user is the product owner: one person keeping a personal journal on their own Apple Intelligence iPhone.

## Scope

The MVP is fixed and delivered in three milestones.

**M1 Capture** (done)
- Each recording is its own entry, written to disk and saved before any processing.
- On-device transcription (Apple SpeechAnalyzer) of the saved file.
- Playback, and a Journal list of entries.
- Interrupted work resumes on the next launch, with a retry limit.

**M2 Organize** (in progress, issue #12 open)
- On-device extraction (Foundation Models, `SystemLanguageModel.default`) of passage labels: observation, intention, commitment, reported action, plus themes.
- Conservative validation: every result points to an exact quote in the transcript; weak evidence stays unlabeled.
- Long recordings processed in overlapping sections.
- The entry page shows organized passages with highlighted quotes and a short on-device summary.
- Accuracy measured against the fictional test journal (`docs/test-journal.md`).

**M3 Connect** (not started, issues #8 and #9)
- Recurring themes across entries.
- An intention linked to a later reported action only with supporting quotes; otherwise it stays unconfirmed.
- An Insights tab listing recurring themes, open intentions and intentions with a reported action, each linking to its source entries and quotes.

Supporting features already shipped: Face ID lock, per-entry sharing through the iOS share sheet (transcript, optionally audio), follow-along transcript during playback, a pinned player, lock screen and Dynamic Island controls for recording and playback, a Settings screen with an Appearance choice, re-transcribing older entries.

## User Experience

1. Open Unfold and record. Stopping saves the entry immediately.
2. The entry is transcribed, then organized, in the background on the device. Each step shows a clear state ("waiting for on-device AI", failed with retry, done).
3. Open an entry to read or listen. The transcript follows playback. "What Unfold noticed" lists labeled passages with short phrases, and each one highlights its exact quote in the transcript.
4. Later (M3), Insights shows themes and intentions across entries, always backed by quotes. No advice, judgments or scores.

Label names are fixed product vocabulary: Observations, Intentions, Commitments, Reported actions.

## Constraints

- **Privacy:** Unfold never sends anything itself. No network code, accounts, analytics or cloud AI. Sharing is per entry and only through the iOS share sheet. `scripts/check-privacy.sh` enforces this.
- **On-device model only:** never Private Cloud Compute, never a cloud fallback.
- **Backups:** the journal stays in the person's iPhone backups (product owner decision, 2026-10-18, issue #5). Backups are storage only.
- **Platform:** iOS 26 minimum, Apple Intelligence iPhone for AI features, Swift 6, Xcode 27.
- **Data:** fictional data only in code, tests, fixtures, screenshots and PRs.
- **Dependencies:** none from third parties without product owner approval.
- **Cost:** no paid services.

## Out of Scope

Prompts, mood tracking, streaks, reminders, health data, cloud sync, subscriptions, chat with the journal, "digital twin" ideas, psychological judgments or advice. Hiding filler words is deferred (issue #35): raw transcripts keep every word on purpose.

## Completion Criteria

- M2: organizing meets the precision and theme-consistency goals in issue #12, with before/after numbers from `UNFOLD_MODEL_EVAL=1 ./scripts/test.sh`, and labels no decoy from the test journal.
- M3: themes and intention-to-action links appear across entries, each backed by quotes, measured against the test journal's links, unconfirmed intentions and decoys; the Insights tab is usable on the iPhone.
- Throughout: `./scripts/test.sh` passes, the privacy check passes, and the product owner has verified the milestone on their iPhone, including in Airplane Mode.

## Product Decisions

- 2026-10-18: keep the journal in iPhone backups (issue #5).
- 2026-10-19: add a short phrase per labeled passage; label names are fixed (PR #14, issue #12).
- 2026-10-24: keep raw transcripts with filler words (issue #35).
- Sharing an entry through the share sheet is the one allowed way data leaves the app (PR #34).
- 2026-12-05: the repository is public as `GloBoiVic/unfold`, with no license (all rights reserved).
