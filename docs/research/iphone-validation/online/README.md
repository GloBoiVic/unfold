# Run 1 Reports (Network On)

The five reports the research tests attached during Run 1 of the iPhone session on 6 December 2026, collected with `./scripts/iphone-validation.sh collect`, which checked them for the device's name and identifier. Fictional data only. The session is described in [../notes.md](../notes.md) and [../../iphone-validation.md](../../iphone-validation.md).

| File | Test |
| --- | --- |
| `OnDeviceCapabilityProbe-probe-0.md` | #48 probe: model facts, tokens, latency, context limit, answers, tool calling, refusals, retrieval on the test journal |
| `RetrievalEvaluation-datePolicies-0.md` | #50: relevance of the recommended search under each date policy, on the benchmark journal |
| `RetrievalEvaluation-proposedMeasures-0.md` | #50: current and proposed measures from `evaluation.md` |
| `RetrievalEvaluation-firstUse-0.md` | #50: embedding assets, model load, keyword fallback, SQLite, the index file in Caches |
| `RetrievalEvaluation-scale-0.md` | #50: the five-year synthetic journal: build, search, update, delete, memory |

**One redaction was made, nothing else changed.** The repository is public, so the device's model code, its iOS build number and its hardware board name were replaced with "the owner's iPhone" and "iOS 27". Every other line is as the tests wrote it.

The benchmark report (`RetrievalEvaluation-benchmark`) is missing because that test failed at its start; see [../notes.md](../notes.md).
