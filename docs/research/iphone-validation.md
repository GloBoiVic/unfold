# iPhone Validation for #48 and #50 (Prepared, Not Run)

One session on the owner's iPhone measures what the Mac couldn't for the on-device research (#48, [apple-on-device.md](apple-on-device.md)) and the retrieval prototype (#50, [retrieval.md](retrieval.md)). It uses fictional data only. Nothing in this PR has been run on a phone.

## What Needs the Owner First

The session can't start until the owner decides two things. Nothing in this PR does either.

1. **Signing the test runner.** Running tests on a physical iPhone needs code signing with the owner's Apple developer team. Xcode's automatic signing would register a new identifier for the test runner (the UnfoldKit tests build as `unfoldkit.UnfoldKitTests`, not Unfold's `io.github.globoivic.unfold`) and create a development provisioning profile on the owner's account. That is a signing change, so it needs the owner's approval (`AGENTS.md`). No project file, team ID or profile is committed here; the team is passed on the command line only for the session.
2. **Installing the test runner.** Xcode installs a separate test-runner app on the iPhone for the length of the run. It has its own identifier and its own sandbox, so it can't read Unfold's journal, and Unfold is never installed, replaced or opened. It is still an install on the owner's phone, so it needs the owner to ask for it in that session.

**Recommendation:** approve both for one session, then remove the runner (see [Afterwards](#afterwards)). The alternative, a throwaway test app with its own bundle ID inside the Xcode project, is more work and needs the same signing approval.

## What Runs

The opt-in research tests in `UnfoldKit`, run by Xcode's test runner on the iPhone:

| Test | Opt-in variable | Covers |
| --- | --- | --- |
| `OnDeviceCapabilityProbe` | `UNFOLD_CAPABILITY_PROBE=1` | #48: model variant, context size, latency, quotes, tools, refusals, embeddings |
| `RetrievalEvaluation` benchmark, date policies, extra measures | `UNFOLD_RETRIEVAL_EVAL=1` | #50: relevance and search speed on the benchmark journal |
| `RetrievalEvaluation.firstUse` | `UNFOLD_RETRIEVAL_EVAL=1` | #50: embedding assets present, keyword fallback, index file in Caches |
| `RetrievalEvaluation.scale` | `UNFOLD_RETRIEVAL_SCALE=1` as well | #50: build, search, update and delete on a five-year fictional journal |
| `RetrievalSafetyTests`, `RetrievalIndexTests` | none (they run with every `./scripts/test.sh`) | #50: the byte-for-byte deletion, interruption and stale-reference checks, on iOS's SQLite |

Each report starts and ends with the device's conditions: model, iOS version, thermal state, Low Power Mode and battery level. The reports are attached to the test results, which is how they come back from the phone.

### What each open item gets

**#48 (from [apple-on-device.md](apple-on-device.md#still-needs-the-iphone))**

1. *Model variant and context size:* the probe's model section reports the variant, `contextSize` and capabilities on the owner's iPhone. An iOS 26 device isn't available, so that comparison stays open.
2. *Time to first words and total time at 1,000, 2,000 and 3,500 input tokens, cold and prewarmed:* the probe's latency section.
3. *Embedding speed and memory, and indexing a multi-year journal:* the probe's retrieval section, plus `RetrievalEvaluation.scale`.
4. *Contextual embedding assets and first use in Airplane Mode:* `firstUse`, run once with the network on and once in Airplane Mode.
5. *Refusals on the same fictional passages:* the probe's refusals section.
6. *Battery and heat during a long indexing run:* the conditions lines around `scale` and the probe, and the owner's observation (step 9).

**#50 (from [retrieval.md](retrieval.md#still-needs-the-iphone))**

1. *Embedding speed and search time with re-ranking of 30 and 50 passages:* the benchmark table's search times.
2. *Index build for a five-year journal:* `scale` reports build time, file size and peak memory.
3. *Memory while searching with the model loaded:* `scale` reports the model's memory and the peak footprint.
4. *Airplane Mode first use:* `firstUse` reports whether the assets are on the phone and the keyword fallback's Recall@5 and speed without them.
5. *Protection class and backup exclusion in Caches:* `firstUse` creates an index in the runner's own Caches folder and reports its file protection and backup flag. The runner's file protection may differ from Unfold's, so this shows what iOS does by default, not what Unfold will set.
6. *The scrub on iOS's SQLite:* the Mac's checks ran on SQLite 3.54. `RetrievalSafetyTests` and `RetrievalIndexTests` run unchanged on the phone: they delete and re-transcribe entries, stop at each point a crash could, and check the index files byte for byte for the old words, with FTS5's `secure-delete` on and off. `firstUse` reports iOS's SQLite version and whether `secure-delete` is available.
7. *Real speech:* not part of this session. It needs Unfold itself and fictional recordings, and the owner's agreement.

## Before the Session

On the Mac:

- Xcode and iOS versions as in `README.md`; Xcode signed in to the owner's developer account.
- The branch with this PR checked out, and `./scripts/iphone-validation.sh preflight` passing. It builds the tests for a generic iPhone without signing or installing, and refuses if any test product uses Unfold's identifier.

On the iPhone:

- A recoverable backup isn't needed, since Unfold and its journal aren't touched, but nothing stops the owner from making one.
- Developer Mode on (Settings → Privacy & Security), which it already is if Xcode has installed Unfold before.
- Apple Intelligence on and finished downloading (Settings → Apple Intelligence & Siri).
- Charged above 80%, then unplugged, so battery use shows.

## Checklist

The owner does the phone steps; an agent in that session can run the commands once the owner has asked for the install.

1. Plug the iPhone into the Mac with a cable, unlock it and tap Trust if asked.
2. Find its identifier: `xcrun devicectl list devices`. Call it `UDID` below.
3. Note the battery level and whether the phone feels warm. Close other apps.
4. Build for the phone, signed with the owner's team (the step that needs approval 1):

   ```sh
   cd UnfoldKit
   xcodebuild build-for-testing -scheme UnfoldKit \
     -destination "platform=iOS,id=$UDID" \
     -derivedDataPath /tmp/unfold-validation-dd \
     DEVELOPMENT_TEAM=<owner's team ID> -allowProvisioningUpdates
   ```

5. Unplug the charger if one is attached; keep the data cable. Keep the phone unlocked and the screen on: Settings → Display & Brightness → Auto-Lock → Never, for the session only.
6. **Run 1, network on** (installs the runner; approval 2). The probe alone takes about 10 minutes on the Mac; allow up to an hour on the phone:

   ```sh
   TEST_RUNNER_UNFOLD_CAPABILITY_PROBE=1 \
   TEST_RUNNER_UNFOLD_RETRIEVAL_EVAL=1 \
   TEST_RUNNER_UNFOLD_RETRIEVAL_SCALE=1 \
   xcodebuild test-without-building \
     -xctestrun /tmp/unfold-validation-dd/Build/Products/*.xctestrun \
     -destination "platform=iOS,id=$UDID" \
     -only-testing:UnfoldKitTests/OnDeviceCapabilityProbe \
     -only-testing:UnfoldKitTests/RetrievalEvaluation \
     -only-testing:UnfoldKitTests/RetrievalSafetyTests \
     -only-testing:UnfoldKitTests/RetrievalIndexTests \
     -resultBundlePath /tmp/unfold-validation-online.xcresult
   ```

   `xcodebuild` passes every `TEST_RUNNER_` variable to the tests without the prefix. If `-only-testing` selects nothing (Swift Testing names differ between Xcode versions), drop those lines: the other tests are fast and the research tests only run when their variable is set.
7. Save the results: `./scripts/iphone-validation.sh collect /tmp/unfold-validation-online.xcresult online`.
8. **Run 2, Airplane Mode.** Turn on Airplane Mode in Control Center and check Wi-Fi is off too. Run only the first-use check and the probe's model section:

   ```sh
   TEST_RUNNER_UNFOLD_CAPABILITY_PROBE=1 TEST_RUNNER_UNFOLD_PROBE_ONLY=model \
   TEST_RUNNER_UNFOLD_RETRIEVAL_EVAL=1 \
   xcodebuild test-without-building \
     -xctestrun /tmp/unfold-validation-dd/Build/Products/*.xctestrun \
     -destination "platform=iOS,id=$UDID" \
     -only-testing:UnfoldKitTests/OnDeviceCapabilityProbe \
     -only-testing:'UnfoldKitTests/RetrievalEvaluation/firstUse()' \
     -resultBundlePath /tmp/unfold-validation-airplane.xcresult
   ```

   Then `./scripts/iphone-validation.sh collect /tmp/unfold-validation-airplane.xcresult airplane`. Turn Airplane Mode off.
9. Note the battery level again, how warm the phone felt during run 1 (cool, warm, hot), and whether iOS showed a temperature warning. Add these to `docs/research/iphone-validation/notes.md`.
10. Put Auto-Lock back, then remove the runner ([Afterwards](#afterwards)).

If a run fails because Xcode can't reach the phone, unlock it and repeat the same command. If Apple Intelligence isn't ready, the probe fails at its first check and the retrieval tests still run.

## Results

`collect` writes each run to `docs/research/iphone-validation/<label>/`: `console.txt` (the console output) and `attachments/` (the Markdown reports). Read them before committing: they should hold fictional data and measurements only. The findings then go into [apple-on-device.md](apple-on-device.md) and [retrieval.md](retrieval.md), replacing their "Still Needs the iPhone" items, in a follow-up PR.

## Afterwards

Remove the test runner. List what's installed and find the runner by name (it contains `UnfoldKitTests` or `xctest`):

```sh
xcrun devicectl device info apps --device "$UDID"
xcrun devicectl device uninstall app --device "$UDID" <runner's bundle identifier>
```

Never uninstall `io.github.globoivic.unfold`: that is Unfold, and removing it deletes the journal. The runner's exact identifier isn't known until it's signed, so read it from the list rather than guessing. Optionally, delete the runner's development profile in Xcode (Settings → Accounts → Manage Certificates and profiles) or on the developer website.

## What This PR Changes

- `scripts/iphone-validation.sh`: `preflight` and `collect`. It never signs, installs or talks to a phone.
- The research tests attach their reports to the test results and record the device's conditions. `firstUse` is new.
- `SpeechIntegrationTests` is built only for the Mac, because it calls the Mac's `say` command; that's what let the tests build for iOS.
- No changes to the app, its data, permissions, entitlements, backups or the Xcode project.
