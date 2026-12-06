# MemoryBenchmark fixture

A fictional five-year journal (`Journal.json`) and its answer key (`AnswerKey.json`) for evaluating search and answers over a whole journal. Everything here is invented. How it is built, the targets and how to run it are in `docs/research/evaluation.md`.

Both files were written by hand; the key's offsets were computed from its quotes. `BenchmarkKeyTests` checks that they still agree and, when a transcript is edited, reports where each moved quote now is.
