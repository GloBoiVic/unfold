# iPhone Validation for #48 and #50 (Prepared, Not Run)

One session on the owner's iPhone measures what the Mac couldn't for the on-device research (#48, [apple-on-device.md](apple-on-device.md)) and the retrieval prototype (#50, [retrieval.md](retrieval.md)). It uses fictional data only. Nothing in this PR has been run on a phone.

## What Needs the Owner First

The session can't start until the owner decides two things. Nothing in this PR does either.

1. **Signing the test runner.** Running tests on a physical iPhone needs code signing with the owner's Apple developer team. Xcode's automatic signing would register an App ID for the test runner on the owner's developer account (the UnfoldKit tests build as `unfoldkit.UnfoldKitTests`, not Unfold's `io.github.globoivic.unfold`) and create a development provisioning profile. That is a signing change, so it needs the owner's approval (`AGENTS.md`). No project file, team ID or profile is committed here; the team is passed on the command line only for the session.
2. **Installing the test runner, twice.** Each test run (`xcodebuild test-without-building`) installs a separate test-runner app on the iPhone, so the two runs below are two installs. The runner has its own identifier and its own sandbox, so it can't read Unfold's journal, and Unfold is never installed, replaced or opened. The owner's request has to cover both runs, or the owner asks again before Run 2.

Only the agent session the owner is talking to may run the signing and install steps (4, 7 and 9), and only after the owner asks in that session. A subagent or delegated task never runs them (`AGENTS.md`).

**Recommendation:** approve both for one session, then remove the runner and its files (see [Afterwards](#afterwards)). The alternative, a throwaway test app with its own bundle ID inside the Xcode project, is more work and needs the same signing approval.

## What Runs

The opt-in research tests in `UnfoldKit`, run by Xcode's test runner on the iPhone:

| Test | Opt-in variable | Covers |
| --- | --- | --- |
| `OnDeviceCapabilityProbe` | `UNFOLD_CAPABILITY_PROBE=1` | #48: model variant, context size, latency, quotes, tools, refusals, embeddings |
| `RetrievalEvaluation` benchmark, date policies, extra measures | `UNFOLD_RETRIEVAL_EVAL=1` | #50: relevance and search speed on the benchmark journal |
| `RetrievalEvaluation.firstUse` | `UNFOLD_RETRIEVAL_EVAL=1` | #50: embedding assets, loading and using the model, keyword fallback, SQLite version, index file in Caches |
| `RetrievalEvaluation.scale` | `UNFOLD_RETRIEVAL_SCALE=1` as well | #50: build, search, update and delete on a five-year fictional journal |
| `RetrievalSafetyTests`, `RetrievalIndexTests` | none (they run with every `./scripts/test.sh`) | #50: the byte-for-byte deletion, interruption and stale-reference checks, on iOS's SQLite |

The device's conditions (model, iOS version, thermal state, Low Power Mode and battery level) are recorded at the start and end of the probe and of `scale`, and at the start of the benchmark and of `firstUse`. The date-policy and extra-measure reports don't record them. Every report is attached to the test results, which is how it comes back from the phone.

iOS reports the battery level in coarse steps (often 5%), so the drain over one run is approximate.

### What each open item gets

**#48 (from [apple-on-device.md](apple-on-device.md#still-needs-the-iphone))**

1. *Model variant and context size:* the probe's model section reports the variant, `contextSize` and capabilities on the owner's iPhone. An iOS 26 device isn't available, so that comparison stays open.
2. *Time to first words and total time at 1,000, 2,000 and 3,500 input tokens, cold and prewarmed:* the probe's latency section.
3. *Embedding speed and memory, and indexing a multi-year journal:* the probe's retrieval section, plus `RetrievalEvaluation.scale`.
4. *Contextual embedding assets and first use in Airplane Mode:* `firstUse`, run once with the network on and once in Airplane Mode.
5. *Refusals on the same fictional passages:* the probe's refusals section.
6. *Battery and heat during a long indexing run:* Run 1 uses Xcode's wireless connection, so the phone isn't charging from the Mac. The battery level and thermal state are recorded around the probe and `scale`, and the owner notes how warm the phone felt (step 10). If the wireless connection isn't available and Run 1 has to use the cable, the phone charges during the run: then only the thermal state counts, and battery drain isn't measured.

**#50 (from [retrieval.md](retrieval.md#still-needs-the-iphone))**

1. *Embedding speed and search time with re-ranking of 30 and 50 passages:* the benchmark table's search times.
2. *Index build for a five-year journal:* `scale` reports build time, file size and peak memory.
3. *Memory while searching with the model loaded:* `scale` reports the model's memory and the peak footprint.
4. *Airplane Mode first use:* `firstUse` reports whether the assets are on the phone and the keyword fallback's Recall@5 and speed. When the assets are present, it loads the model, embeds one passage and runs one re-ranked search, with timings, and reports any error instead of stopping. In Airplane Mode (Run 2) that shows whether the model works offline. If the assets are already on the phone, the case of assets missing while offline can't be reproduced, and the report says so.
5. *Protection class and backup exclusion in Caches:* `firstUse` creates an index in the runner's own Caches folder and reports its file protection and backup flag. The runner's file protection may differ from Unfold's, so this shows what iOS does by default, not what Unfold will set.
6. *The scrub on iOS's SQLite:* the Mac's checks ran on SQLite 3.54. `RetrievalSafetyTests` and `RetrievalIndexTests` run unchanged on the phone: they delete and re-transcribe entries, stop at each point a crash could, and check the index files byte for byte for the old words, with FTS5's `secure-delete` on and off. `firstUse` reports iOS's SQLite version and whether `secure-delete` is available.
7. *Real speech:* not part of this session. It needs Unfold itself and fictional recordings, and the owner's agreement.

## Before the Session

On the Mac:

- Xcode and iOS versions as in `README.md`; Xcode signed in to the owner's developer account.
- The branch with this PR checked out, and `./scripts/iphone-validation.sh preflight` passing. It builds the tests for a generic iPhone in its own folder, without signing or installing, and refuses if any built file mentions Unfold's identifier.
- The Mac and the iPhone on the same Wi-Fi network, for Run 1.

On the iPhone:

- A recoverable backup isn't needed, since Unfold and its journal aren't touched, but nothing stops the owner from making one.
- Developer Mode on (Settings → Privacy & Security), which it already is if Xcode has installed Unfold before.
- Apple Intelligence on and finished downloading (Settings → Apple Intelligence & Siri).
- Charged above 80%.

## Checklist

The owner does the phone steps. Commands run from the repository's top folder.

1. Plug the iPhone into the Mac with a cable, unlock it and tap Trust if asked.
2. Check the wireless connection: once paired, current Xcode connects to an iPhone on the same Wi-Fi without the cable. Open Window → Devices and Simulators, unplug the cable, and confirm the iPhone is still listed as connected (with a network icon). If it isn't, Run 1 uses the cable and battery drain isn't measured (see #48 item 6 above).
3. Find the identifier and name `xcodebuild` uses: `(cd UnfoldKit && xcodebuild -showdestinations -scheme UnfoldKit)`. In the line for the iPhone, `id:` is `UDID` below and `name:` is `NAME`.
4. Build for the phone, signed with the owner's team (approval 1):

   ```sh
   (cd UnfoldKit && xcodebuild build-for-testing -scheme UnfoldKit \
     -destination "platform=iOS,id=$UDID" \
     -derivedDataPath /tmp/unfold-validation-dd \
     DEVELOPMENT_TEAM=<owner's team ID> -allowProvisioningUpdates)
   ```

5. Check what was built: `./scripts/iphone-validation.sh check /tmp/unfold-validation-dd`. It refuses if the `.xctestrun` or any product mentions `io.github.globoivic.unfold`. Don't continue if it refuses.
6. Note the battery level and whether the phone feels warm. Close other apps. Keep the phone unlocked with the screen on: Settings → Display & Brightness → Auto-Lock → Never, for the session only.
7. **Run 1, wireless, network on** (first install; approval 2). The probe alone takes about 10 minutes on the Mac; allow up to an hour on the phone:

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

   `xcodebuild` passes every `TEST_RUNNER_` variable to the tests without the prefix. That forwarding, and these `-only-testing` names with `firstUse()` below, were checked on the Mac with this Xcode (`-enumerate-tests`, and a run of `firstUse()`). If a filter selects nothing on the phone, drop the filter lines in this run only: the other tests are fast, and the research tests run only when their variable is set.

   Then save the reports: `./scripts/iphone-validation.sh collect /tmp/unfold-validation-online.xcresult online "$UDID" "$NAME"`.
8. Note the battery level again and how warm the phone felt during Run 1 (cool, warm, hot), and whether iOS showed a temperature warning.
9. **Run 2, Airplane Mode** (second install; covered by the owner's request, or ask again now). Plug the cable back in, since the wireless connection stops in Airplane Mode. Turn on Airplane Mode in Control Center and check Wi-Fi is off too. Run only the first-use check and the probe's model section:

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

   Don't drop the filters in this run: without them, `TEST_RUNNER_UNFOLD_RETRIEVAL_EVAL=1` runs the whole retrieval evaluation offline, benchmark included. If `firstUse()` isn't found, list the names with `xcodebuild test-without-building -xctestrun … -destination … -enumerate-tests` and use the one shown.

   Then `./scripts/iphone-validation.sh collect /tmp/unfold-validation-airplane.xcresult airplane "$UDID" "$NAME"`. Turn Airplane Mode off.
10. Write the observations from steps 6 and 8 into `docs/research/iphone-validation/notes.md`: battery levels, warmth, warnings, and whether Run 1 used the wireless connection. No device names or identifiers.
11. Put Auto-Lock back, then clean up ([Afterwards](#afterwards)).

If a run fails because Xcode can't reach the phone, unlock it and repeat the same command. If Apple Intelligence isn't ready, the probe fails at its first check and the retrieval tests still run.

## Results

The repository is public, so `collect` copies only the Markdown reports, never the raw output:

- It exports the result into a temporary folder in `/tmp`, outside the repository. The console log and `manifest.json` stay there; the manifest records the device's name (`deviceName`) and identifier (`deviceId`).
- It copies only the attachments named `capability-probe*.md` and `retrieval-report*.md` into `docs/research/iphone-validation/<label>/`.
- It refuses, and copies nothing, if any report contains the UDID or name given to it, the `deviceId` or `deviceName` in the manifest, or a `/Users/` path. A device named just "iPhone" isn't checked by name, since that word is in every report and identifies nothing.
- The label may use only letters, digits, `_` and `-`. Collecting the same label again replaces the earlier copy, and only once the new reports pass the check.

Read the reports before committing: they should hold fictional data and measurements only. The findings then go into [apple-on-device.md](apple-on-device.md) and [retrieval.md](retrieval.md), replacing their "Still Needs the iPhone" items, in a follow-up PR.

## Afterwards

Remove the test runner. List what's installed and find the runner by name (it contains `UnfoldKitTests` or `xctest`):

```sh
xcrun devicectl device info apps --device "$UDID"
xcrun devicectl device uninstall app --device "$UDID" <runner's bundle identifier>
```

Never uninstall `io.github.globoivic.unfold`: that is Unfold, and removing it deletes the journal. The runner's exact identifier isn't known until it's signed, so read it from the list rather than guessing.

Then remove the build and the raw results from the Mac:

```sh
rm -rf /tmp/unfold-validation-dd /tmp/unfold-preflight-dd /tmp/unfold-validation-*.xcresult /tmp/unfold-validation-collect.*
```

The signing step registered an App ID for the runner and a development provisioning profile on the owner's developer account. They do nothing on their own; the owner can delete both on the Apple Developer website (Certificates, Identifiers & Profiles) or leave them.

## What This PR Changes

- `scripts/iphone-validation.sh`: `preflight`, `check` and `collect`. It never signs, installs or talks to a phone.
- The research tests attach their reports to the test results and record the device's conditions. `firstUse` is new.
- `SpeechIntegrationTests` is built only for the Mac, because it calls the Mac's `say` command; that's what let the tests build for iOS.
- No changes to the app, its data, permissions, entitlements, backups or the Xcode project.
