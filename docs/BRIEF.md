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

Each needs the product owner's approval before implementation. Next candidates, in no fixed order:

- Editable entry titles.
- Favorites.
- One-tap transcript copying.
- Multi-entry export.

Later, only if use shows a need: adjustable playback speed, skip controls, timestamped bookmarks, quick recording from Shortcuts, widgets or Control Center, manual transcript corrections, sharing selected passages, audio imports, calendar navigation, written notes on recordings, a Mac companion, optional sync (which would need a privacy decision first: today nothing syncs and Unfold has no network code).

Deferred, not rejected: user-created collections (journaling and creative notes may eventually want separate spaces), and a full-journal export and import. iPhone backups keep the journal safe today, but the long-term goal is that the person can take their whole journal (recordings, transcripts and metadata) out of Unfold in an open format.

## Research

Explore whether Unfold can help the person find and revisit years of voice notes and follow how their thinking changes, with their own words as the evidence (#47). The research covers search across entries, answers that quote entries, and following a topic over time. Research and design don't ship by themselves: each step ships only with the product owner's approval (Step 1 is approved, below), and the privacy rules and on-device-only AI are unchanged.

Preferred direction for Explore, set 2026-12-06 after reviewing the research (#55 to #58). It guides the remaining research. Only Step 1, below, is approved for production:

- One search field in a dedicated Explore tab (concept A in `docs/research/explore-design.md`). Record and Journal stay unchanged.
- Verified, playable quotes come first; AI-written explanations are secondary and labeled.
- Generative AI runs only when the person explicitly requests it (for example by tapping "Answer from my entries"), never automatically from a search.
- No search history is kept.
- The search index is rebuildable, lives in Caches outside iPhone backups, and securely deletes an entry's text when that entry is deleted or re-transcribed, so the old words can't be recovered from the index's files. This replaces the backup notes in the research documents.
- iOS may download Apple's on-device embedding assets, as it already does for the speech model, with that disclosed in the app and in the privacy section of `README.md`, and search falling back to keywords and dates while they're missing.
- Connect (related passages) waits until retrieval quality supports it.
- Build order, if approved: search, then Thought Threads (following a topic over time in the person's own words, #51), then evidence-backed answers.

Step 1, Explore search, is approved for production (2026-12-07, #66): one search field in an Explore tab, with Record and Journal unchanged; keyword and date search with on-device contextual re-ranking (`docs/research/retrieval.md`); results shown as the person's own passages, playable from their moment; the index and asset rules above; no search history; no generative AI, Thought Threads or Connect. Step 1 replaces the "full-text transcript search" candidate. Everything else in this list still needs approval before it is built.

## Out of Scope

Automatic classification or labeling of what the person said, themes, intention tracking, insights dashboards, prompts, mood tracking, streaks, reminders, health data, accounts, subscriptions, cloud AI, "digital twin" ideas, psychological judgments or advice.

## Product Decisions

- 2026-10-18: keep the journal in iPhone backups (issue #5).
- 2026-10-24: keep raw transcripts with filler words (issue #35).
- Sharing an entry through the share sheet is the one allowed way data leaves the app (PR #34).
- 2026-12-05: the repository is public as `GloBoiVic/unfold`, under the MIT License.
- 2026-12-05: Unfold becomes a voice notebook. Automatic classification (observations, intentions, commitments, reported actions, themes) is retired and its stored results deleted; recordings, transcripts, timings and existing summaries are kept (issue #43). The connected-entries and Insights plans (#8, #9) and organizing tuning (#12) are closed.
- 2026-12-05: summaries run only when requested; developer diagnostics are removed from Settings (issue #44).
- 2026-12-05: Unfold is a personal open-source project. Contributions are not expected, and there is no commitment to feature requests or releases.
- 2026-12-05: independent review is reserved for high-risk changes; routine engineering and UI changes need automated checks and the owner's merge only (see `AGENTS.md`).
- 2026-12-06: after using the simplified app, the product owner approved research into making Unfold more than a place to store entries (#47). "Chat with the journal" is no longer out of scope; whether any form of it ships depends on the research.
- 2026-12-06: preferred direction for Explore recorded under Research. Production implementation of any part of it needs the product owner's approval.
- 2026-12-07: after the iPhone validation session (#65), the product owner approved building Step 1, Explore search (#66). Thought Threads and evidence-backed answers are not approved for production; answers are not ready, and AI-written sentences were not recommended on the current on-device model (`docs/research/answers.md`).
- 2026-12-07: Explore search details (#69): at most 25 entries per search, each by its best passage, with no "show more" (narrowing the dates reaches the rest); the date sheet lists no seasons (dates typed into a search, like "spring 2023", move those entries up); third-party keyboards stay allowed in the search field, and README says one with Full Access can see what's typed there.
