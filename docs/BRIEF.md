# Unfold

Your private space to think out loud.

## Purpose

Unfold is a private, open-source, voice-first notebook for iPhone. It is for capturing thoughts, reflecting on life and developing ideas in your own words: something between Voice Memos, a personal journal and a creative notebook.

Speaking is faster and more honest than typing. Unfold makes recording effortless, transcribes on the device, and keeps the original words and audio together so they are easy to listen to, read, share or hand to another tool. Everything happens on the iPhone. Nothing leaves it unless the person shares an entry themselves.

The intended user is the product owner, who uses Unfold for personal journaling, thinking out loud, capturing video ideas and passing transcribed notes to AI assistants. The code is public so others can read, build and adapt it.

## Principles

- Voice first. Capture is always easier than organization.
- Private by default. No accounts, analytics, servers or cloud AI.
- The person's original words are the record. AI never changes the transcript.
- AI assists when asked and never interprets the person's life.
- Features solve demonstrated needs, not hypothetical ones.
- The app stays small enough to keep using without constant development.

## What Unfold Does

- Each recording is its own entry, written to disk and saved before any processing. Recording continues in the background, with a Live Activity on the lock screen and in the Dynamic Island.
- On-device transcription (Apple SpeechAnalyzer) of the saved file, with word timings. Interrupted work resumes on the next launch, with a retry limit. Older entries can be re-transcribed.
- Playback with the transcript following along, a pinned player, and lock screen, Control Center and Dynamic Island controls.
- A summary of an entry by the on-device model (Foundation Models, `SystemLanguageModel`), only when the person asks for one. It is labeled as written by on-device AI and never replaces the transcript.
- Sharing one entry through the iOS share sheet: the raw transcript as Markdown, optionally with the audio.
- Face ID lock, an Appearance setting, and a check that speech and the on-device model are available.

## Role of AI

Transcription is a core feature. Summaries are optional and requested per entry. Suggested titles and optional transcript formatting are possible later uses, not approved yet. Only Apple's on-device model is used: never Private Cloud Compute, cloud providers, API keys or chat.

## Candidate Features

Not approved for implementation until the product owner has used the simplified app. Next candidates, in no fixed order:

- Editable entry titles.
- Full-text transcript search.
- Favorites.
- One-tap transcript copying.
- Multi-entry export.

Later, only if use shows a need: adjustable playback speed, skip controls, timestamped bookmarks, quick recording from Shortcuts, widgets or Control Center, manual transcript corrections, sharing selected passages, audio imports, calendar navigation, written notes on recordings, a Mac companion, optional sync (which would need a privacy decision first: today nothing syncs and Unfold has no network code).

Deferred, not rejected: user-created collections (journaling and creative notes may eventually want separate spaces), and a full-journal export and import. iPhone backups keep the journal safe today, but the long-term goal is that the person can take their whole journal (recordings, transcripts and metadata) out of Unfold in an open format.

## Out of Scope

Automatic classification or labeling of what the person said, themes, intention tracking, insights dashboards, prompts, mood tracking, streaks, reminders, health data, accounts, subscriptions, chat with the journal, "digital twin" ideas, psychological judgments or advice.

## Constraints

- **Privacy:** Unfold never sends anything itself. No network code, accounts, analytics or cloud AI. Sharing is per entry and only through the iOS share sheet. `scripts/check-privacy.sh` enforces this.
- **On-device model only:** never Private Cloud Compute, never a cloud fallback.
- **Backups:** the journal stays in the person's iPhone backups (2026-10-18, issue #5). Backups are storage only.
- **Existing journals:** recordings, transcripts, timestamps, word timings and summaries survive every update. The data model changes only with a tested migration.
- **Platform:** iOS 26 minimum, Swift 6, Xcode 27. Summaries need an Apple Intelligence iPhone; everything else works without one.
- **Data:** fictional data only in code, tests, fixtures, screenshots and PRs.
- **Dependencies:** none from third parties without product owner approval.

## Product Decisions

- 2026-10-18: keep the journal in iPhone backups (issue #5).
- 2026-10-24: keep raw transcripts with filler words (issue #35).
- Sharing an entry through the share sheet is the one allowed way data leaves the app (PR #34).
- 2026-12-05: the repository is public as `GloBoiVic/unfold`, under the MIT License.
- 2026-12-05: Unfold becomes a voice notebook. Automatic classification (observations, intentions, commitments, reported actions, themes) is retired and its stored results deleted; recordings, transcripts, timings and existing summaries are kept (issue #43). The connected-entries and Insights plans (#8, #9) and organizing tuning (#12) are closed.
- 2026-12-05: summaries run only when requested; developer diagnostics are removed from Settings (issue #44).
- 2026-12-05: Unfold is a personal open-source project. Contributions are not expected, and there is no commitment to feature requests or releases.
- 2026-12-05: independent review is reserved for high-risk changes (migrations, privacy, security, permissions, signing); routine engineering and UI changes need automated checks and the owner's merge only.
