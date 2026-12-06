# Unfold Product Brief

Product direction, scope and decisions. What the app does and how its privacy works are in `README.md`; the rules for changing the code are in `AGENTS.md`.

## Purpose

Your private space to think out loud: a voice-first notebook for capturing thoughts, reflecting on life and developing ideas in your own words, somewhere between Voice Memos, a personal journal and a creative notebook.

Speaking is faster and more honest than typing. Unfold makes recording effortless and keeps the original words and audio together, so they are easy to listen to, read, share or hand to another tool.

The intended user is the product owner, who uses Unfold for personal journaling, thinking out loud, capturing video ideas and passing transcribed notes to AI assistants.

## Principles

- Voice first. Capture is always easier than organization.
- Private by default.
- The person's original words are the record.
- AI assists when asked and never interprets the person's life. Transcription is core; summaries are requested per entry. Suggested titles and optional transcript formatting are possible later uses, not approved yet.
- Features solve demonstrated needs, not hypothetical ones.
- The app stays small enough to keep using without constant development.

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

Automatic classification or labeling of what the person said, themes, intention tracking, insights dashboards, prompts, mood tracking, streaks, reminders, health data, accounts, subscriptions, cloud AI, chat with the journal, "digital twin" ideas, psychological judgments or advice.

## Product Decisions

- 2026-10-18: keep the journal in iPhone backups (issue #5).
- 2026-10-24: keep raw transcripts with filler words (issue #35).
- Sharing an entry through the share sheet is the one allowed way data leaves the app (PR #34).
- 2026-12-05: the repository is public as `GloBoiVic/unfold`, under the MIT License.
- 2026-12-05: Unfold becomes a voice notebook. Automatic classification (observations, intentions, commitments, reported actions, themes) is retired and its stored results deleted; recordings, transcripts, timings and existing summaries are kept (issue #43). The connected-entries and Insights plans (#8, #9) and organizing tuning (#12) are closed.
- 2026-12-05: summaries run only when requested; developer diagnostics are removed from Settings (issue #44).
- 2026-12-05: Unfold is a personal open-source project. Contributions are not expected, and there is no commitment to feature requests or releases.
- 2026-12-05: independent review is reserved for high-risk changes; routine engineering and UI changes need automated checks and the owner's merge only (see `AGENTS.md`).
