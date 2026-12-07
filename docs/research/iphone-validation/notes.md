# iPhone Session Notes, 6 December 2026

The combined validation session for #48 and #50, run by the owner on their iPhone with the validation host app (`ValidationHost/`) from `main` at 803eae7. Fictional data only. No names or device identifiers are recorded here.

## Run 1: Network On

- **Connection:** wireless. The cable was unplugged, so the phone wasn't charging.
- **Duration:** about 19 minutes. The capability probe alone took 1,135 s.
- **Battery:** 62% before the run (the owner's reading). The reports show 60% when the tests started and 55% at the end of the probe.
- **Heat:** thermal state nominal at the start and "fair" at the end of the probe. The phone felt warm to the owner but not concerning, and iOS showed no temperature warning.
- **Results:** 33 tests, 1 issue.
  - The benchmark test ("Relevance, speed, memory and size on the benchmark journal") failed at its start (`RetrievalEvaluation.swift:45`): `ContextualEmbedder()` returned nil, as if the embedding assets were missing. Later in the same run, `firstUse` found the assets present and loaded the model in 48.6 ms, and `scale` and the date-policy test re-ranked with it. The cause is unknown. On the simulator, the first `hasAvailableAssets` read in a process returned false and a later one true, so the first check in a process may simply come too early.
  - Retrieval safety and index tests (the byte-for-byte scrub, interruption and stale-reference checks) all passed on iOS's SQLite 3.54.0, with FTS5's `secure-delete` available.
- **The tests ran side by side.** The retrieval reports show 60% battery at both their start and end while the probe's report goes from 60% to 55%, and the whole run took about as long as the probe alone. Swift Testing ran the suites in parallel, so the retrieval timings were measured while the language model was busy in the probe, and the other way round. Treat them as upper bounds.
- **Reports:** [online/](online/).

## Run 2: Airplane Mode

Failed twice before any test ran. With the cable connected and Airplane Mode on, `xcodebuild` installed the host app, but iOS refused to launch it: "The application could not be launched because the Developer App Certificate is not trusted… its profile has not been explicitly trusted by the user". The owner went online briefly to trust and verify the developer in Settings, then turned Airplane Mode back on. The new install was refused again.

Conclusion: on this setup, a development build that `xcodebuild` reinstalls can't be launched in Airplane Mode, so the offline first-use measurement couldn't be made this way. Run 1 had already shown that the embedding assets were on the phone, so the case of assets missing while offline couldn't have been reproduced anyway. The keyword fallback was measured online, with the model unused (Recall@5 0.63, 1.3 ms per search).

## Cleanup

- The host app was uninstalled by its exact identifier (`io.github.globoivic.validationhost`).
- Unfold was confirmed still installed.
- The `/tmp` build and result folders were removed.
