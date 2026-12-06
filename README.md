# Unfold

A private voice journal for iPhone. Capture freely. Organize automatically. Reflect when you choose.

Everything runs on the device: recording, transcription and organizing (Apple's on-device language model). No accounts, no servers, no cloud AI.

## Layout

- `Unfold/` – the iPhone app (SwiftUI screens, recorder, player)
- `UnfoldKit/` – logic and storage as a Swift package, tested on the Mac
- `UnfoldWidgets/`, `Shared/` – the Live Activity for recording and playback
- `scripts/test.sh` – privacy check plus logic tests

## Requirements

Xcode 27, iOS 26 or later. AI features need an Apple Intelligence iPhone.

## Test

```sh
./scripts/test.sh
UNFOLD_SPEECH_TESTS=1 ./scripts/test.sh   # also runs Apple's speech model on fictional audio
UNFOLD_MODEL_EVAL=1 ./scripts/test.sh     # also measures the on-device model against the fictional test journal (about 10 minutes)
```

The evaluation needs Apple Intelligence turned on for this Mac. Add `UNFOLD_EVAL_REPORT=/path/report.md` to save a per-entry report.

All test data is fictional.

## Working on Unfold

- `docs/BRIEF.md` – what Unfold does, its scope and the product decisions so far
- `AGENTS.md` – rules for anyone (person or coding agent) changing the code: privacy non-negotiables, verification, review and merge policy
- `docs/test-journal.md` – the fictional test journal used to measure organizing

Once per clone, turn on the guard that refuses force-pushes and direct pushes to `main`:

```sh
git config core.hooksPath .githooks
```

## License

MIT. See `LICENSE`. Parts adapted from DailyVox are credited in `THIRD_PARTY_NOTICES.md`.
