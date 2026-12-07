# iPhone Validation for #48 and #50

One session on the owner's iPhone measures what the Mac couldn't for the on-device research (#48, [apple-on-device.md](apple-on-device.md)) and the retrieval prototype (#50, [retrieval.md](retrieval.md)). It uses fictional data only.

## The Session (6 December 2026)

Run 1 (network on, wireless) ran: 33 tests, one of which failed at its start (the benchmark test; see the notes). Its reports are in [iphone-validation/online/](iphone-validation/online/), and the measurements are written up in the "Still Needs the iPhone" sections of [apple-on-device.md](apple-on-device.md#still-needs-the-iphone) and [retrieval.md](retrieval.md#still-needs-the-iphone). Run 2 (Airplane Mode) couldn't run: iOS won't launch a development build that `xcodebuild` has just reinstalled while the phone is offline (below). What happened, with battery, heat and cleanup, is in [iphone-validation/notes.md](iphone-validation/notes.md).

Two lessons for any future session:

- **Run the probe and the retrieval tests separately.** Swift Testing ran the suites in parallel, so the retrieval timings were measured while the language model was busy, and the other way round. Pass one suite per `-only-testing` run, or turn off parallel testing (`-parallel-testing-enabled NO`; check that Swift Testing honours it in that Xcode).
- **Airplane Mode can't be tested by reinstalling.** Each `xcodebuild test-without-building` reinstalls the host app, and iOS has to verify the developer profile over the network before it launches a newly installed development build. Trusting the developer while online and going offline again didn't help, because the next run reinstalled the app. An alternative, not implemented: build the offline check into the host app itself (for example a button that runs the first-use measurement and shows the report), install and open it once while online, then turn on Airplane Mode and open it from the Home Screen, with no reinstall. Search in Unfold itself, once it exists, can be checked offline the same way.

## The First Attempt (6 December 2026)

The owner tried the first version of this session, which ran UnfoldKit's package tests directly. Signing with `-allowProvisioningUpdates` worked, but `xcodebuild test-without-building` stopped before installing anything: "Tool-hosted testing is unavailable on device destinations. Select a host application for the test target, or use a simulator destination instead." Xcode runs package tests on a Mac or a simulator without an app, but on a physical iPhone tests have to run inside an app. Nothing was installed. That build also produced two `.xctestrun` files (`arm64` and `undefined_arch`), so a `*.xctestrun` pattern matched both.

## How the Tests Run on the iPhone

`ValidationHost/` is a separate, empty app that only hosts the tests. It isn't part of Unfold:

- Its own Xcode project, `ValidationHost/ValidationHost.xcodeproj`, written by hand. `Unfold.xcodeproj`, its targets, schemes, Info.plist, entitlements and signing are unchanged.
- The app `ValidationHost` (`io.github.globoivic.validationhost`) shows one line of text and does nothing else: no capabilities, permissions, entitlements, network code or dependencies. No team ID is committed.
- The test target `ValidationHostTests` (`io.github.globoivic.validationhost.tests`) is hosted by that app. It compiles UnfoldKit's existing test sources in place (`UnfoldKit/Tests/UnfoldKitTests`, through a synchronized folder) and copies the existing fixtures into its bundle, so nothing is duplicated. It links UnfoldKit from the same local package. Its Swift module is named `UnfoldKitTests`, like the package's test target, and one small file (`ValidationHost/Tests/BundleModule.swift`) supplies the `Bundle.module` that SwiftPM generates for the package, pointing at the test bundle's fixtures.
- On the iPhone, the test bundle is inside the host app, so the only thing installed is the host app.
- Every UnfoldKit test file has to build for iOS, since the host target compiles all of them. Mac-only code (the Mac's `say` command, listing processes) is behind `#if os(macOS)`. CI builds the tests only on the Mac, so run `./scripts/iphone-validation.sh preflight` after changing them: it catches iOS build breaks that CI doesn't.
- A new fixture added to the package's test resources (`UnfoldKit/Package.swift`) must also be added to `ValidationHost.xcodeproj`: as a resource of `ValidationHostTests`, and its files to the synchronized folder's exception list, or the build fails or the fixture is missing on the iPhone.

**Checked on the shared "Unfold iPhone" simulator (iOS 27.0), not on a device:** the hosted tests built and ran there. `firstUse()`, the probe's model section and the retrieval safety and index tests all passed (29 tests), with `TEST_RUNNER_` variables reaching them. Both reports came back as attachments, and `collect` copied exactly those two and refused when given a word that appears in a report. A build for a generic iPhone without signing produced one `.xctestrun` (`-arm64`), and `check` passed it. The host app was then removed from the simulator. On the simulator the embedding assets reported as missing, so the model wasn't loaded there.


## What Needs the Owner First

The session can't start until the owner decides two things. Nothing in this PR does either.

1. **Signing the host app and its tests.** Xcode's automatic signing, with the owner's team, registers a new App ID for the host app (`io.github.globoivic.validationhost`), may register one for the test bundle (`io.github.globoivic.validationhost.tests`), and creates development provisioning profiles for them on the owner's developer account. That is a signing change, so it needs the owner's approval (`AGENTS.md`). The team is passed on the command line only for the session; nothing about signing is committed. Don't pick the team in Xcode's Signing settings, which writes it into the project file, and don't commit any project change made during the session. `check` refuses if the project file contains `DEVELOPMENT_TEAM`. (The first attempt's signing may already have registered an App ID for the package's test runner; see [Afterwards](#afterwards).)
2. **Installing the host app, twice.** Each test run (`xcodebuild test-without-building`) installs the host app, with the tests inside it, so the two runs below are two installs. It has its own identifier and its own sandbox, so it can't read Unfold's journal, and Unfold is never installed, replaced or opened. The owner's request has to cover both runs, or the owner asks again before Run 2.

Only the agent session the owner is talking to may run the signing and install steps (4, 7 and 9), and only after the owner asks in that session. A subagent or delegated task never runs them (`AGENTS.md`).

**Recommendation:** approve both for one session, then uninstall the host app and remove its files (see [Afterwards](#afterwards)).

## What Runs

The opt-in research tests in `UnfoldKit`, hosted by `ValidationHost` on the iPhone:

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
5. *Protection class and backup exclusion in Caches:* `firstUse` creates an index in the host app's own Caches folder and reports its file protection and backup flag. The host app's file protection may differ from Unfold's, so this shows what iOS does by default, not what Unfold will set.
6. *The scrub on iOS's SQLite:* the Mac's checks ran on SQLite 3.54. `RetrievalSafetyTests` and `RetrievalIndexTests` run unchanged on the phone: they delete and re-transcribe entries, stop at each point a crash could, and check the index files byte for byte for the old words, with FTS5's `secure-delete` on and off. `firstUse` reports iOS's SQLite version and whether `secure-delete` is available.
7. *Real speech:* not part of this session. It needs Unfold itself and fictional recordings, and the owner's agreement.

## Before the Session

On the Mac:

- Xcode and iOS versions as in `README.md`; Xcode signed in to the owner's developer account.
- The branch with this PR checked out, and `./scripts/iphone-validation.sh preflight` passing. It builds the host app and its tests for a generic iPhone in its own folder, without signing or installing. It refuses unless the only app and test bundle are the host's, with the identifiers above, and nothing built mentions Unfold's identifier.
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
3. Find the identifier and name `xcodebuild` uses: `xcodebuild -showdestinations -project ValidationHost/ValidationHost.xcodeproj -scheme ValidationHost`. In the line for the iPhone, `id:` is `UDID` below and `name:` is `NAME`.
4. Build for the phone, signed with the owner's team (approval 1). The first line removes any folder left by an earlier attempt, whose products `check` would refuse:

   ```sh
   rm -rf /tmp/unfold-validation-dd
   xcodebuild build-for-testing \
     -project ValidationHost/ValidationHost.xcodeproj -scheme ValidationHost \
     -destination "platform=iOS,id=$UDID" \
     -derivedDataPath /tmp/unfold-validation-dd \
     DEVELOPMENT_TEAM=<owner's team ID> -allowProvisioningUpdates
   ```

5. Check what was built: `./scripts/iphone-validation.sh check /tmp/unfold-validation-dd`. It refuses if any product or `.xctestrun` mentions `io.github.globoivic.unfold`, if any app or test bundle isn't the host's with its expected identifier, or if an `.xctestrun` hosts the tests anywhere else. It lists the `.xctestrun` files. Don't continue if it refuses. Set `XCTESTRUN` to the one ending in `-arm64.xctestrun`; with Xcode 27.2 that is `/tmp/unfold-validation-dd/Build/Products/ValidationHost_iphoneos27.2-arm64.xctestrun` (the SDK version in the name follows Xcode). The generic build on the Mac produced only that one; if an `undefined_arch` file also appears, don't use it.
6. Note the battery level and whether the phone feels warm. Close other apps. Keep the phone unlocked with the screen on: Settings → Display & Brightness → Auto-Lock → Never, for the session only.
7. **Run 1, wireless, network on** (first install of the host app; approval 2). The probe alone takes about 10 minutes on the Mac; allow up to an hour on the phone:

   ```sh
   TEST_RUNNER_UNFOLD_CAPABILITY_PROBE=1 \
   TEST_RUNNER_UNFOLD_RETRIEVAL_EVAL=1 \
   TEST_RUNNER_UNFOLD_RETRIEVAL_SCALE=1 \
   xcodebuild test-without-building \
     -xctestrun "$XCTESTRUN" \
     -destination "platform=iOS,id=$UDID" \
     -only-testing:ValidationHostTests/OnDeviceCapabilityProbe \
     -only-testing:ValidationHostTests/RetrievalEvaluation \
     -only-testing:ValidationHostTests/RetrievalSafetyTests \
     -only-testing:ValidationHostTests/RetrievalIndexTests \
     -resultBundlePath /tmp/unfold-validation-online.xcresult
   ```

   `xcodebuild` passes every `TEST_RUNNER_` variable to the tests without the prefix. That forwarding and these `-only-testing` names, with `firstUse()` below, were checked by running the hosted tests on the shared simulator. If a filter selects nothing on the phone, drop the filter lines in this run only: the other tests are fast, and the research tests run only when their variable is set.

   Then save the reports: `./scripts/iphone-validation.sh collect /tmp/unfold-validation-online.xcresult online "$UDID" "$NAME"`.
8. Note the battery level again and how warm the phone felt during Run 1 (cool, warm, hot), and whether iOS showed a temperature warning.
9. **Run 2, Airplane Mode** (second install of the host app; covered by the owner's request, or ask again now). *This step didn't work in the 6 December session: iOS refused to launch the reinstalled development build while offline. See [The Session](#the-session-6-december-2026) for an alternative.* Plug the cable back in, since the wireless connection stops in Airplane Mode. Turn on Airplane Mode in Control Center and check Wi-Fi is off too. Run only the first-use check and the probe's model section:

   ```sh
   TEST_RUNNER_UNFOLD_CAPABILITY_PROBE=1 TEST_RUNNER_UNFOLD_PROBE_ONLY=model \
   TEST_RUNNER_UNFOLD_RETRIEVAL_EVAL=1 \
   xcodebuild test-without-building \
     -xctestrun "$XCTESTRUN" \
     -destination "platform=iOS,id=$UDID" \
     -only-testing:ValidationHostTests/OnDeviceCapabilityProbe \
     -only-testing:'ValidationHostTests/RetrievalEvaluation/firstUse()' \
     -resultBundlePath /tmp/unfold-validation-airplane.xcresult
   ```

   Don't drop the filters in this run: without them, `TEST_RUNNER_UNFOLD_RETRIEVAL_EVAL=1` runs the whole retrieval evaluation offline, benchmark included. If `firstUse()` isn't found, list the names with `xcodebuild test-without-building -xctestrun "$XCTESTRUN" -destination … -enumerate-tests` and use the one shown.

   Then `./scripts/iphone-validation.sh collect /tmp/unfold-validation-airplane.xcresult airplane "$UDID" "$NAME"`. Turn Airplane Mode off.
10. Write the observations from steps 6 and 8 into `docs/research/iphone-validation/notes.md`: battery levels, warmth, warnings, and whether Run 1 used the wireless connection. No device names or identifiers.
11. Put Auto-Lock back, then clean up ([Afterwards](#afterwards)).

If a run fails because Xcode can't reach the phone, or iOS asks to trust the developer, unlock it (Settings → General → VPN & Device Management, if asked) and repeat the same command. If Apple Intelligence isn't ready, the probe fails at its first check and the retrieval tests still run.

## Results

The repository is public, so `collect` copies only the Markdown reports, never the raw output:

- It exports the result into a temporary folder in `/tmp`, outside the repository. The console log and `manifest.json` stay there; the manifest records the device's name (`deviceName`) and identifier (`deviceId`).
- It copies only the attachments named `capability-probe*.md` and `retrieval-report*.md` into `docs/research/iphone-validation/<label>/`.
- It refuses, and copies nothing, if any report contains the UDID or name given to it, the `deviceId` or `deviceName` in the manifest, or a `/Users/` path. A device named just "iPhone" isn't checked by name, since that word is in every report and identifies nothing.
- The label may use only letters, digits, `_` and `-`. Collecting the same label again replaces the earlier copy, and only once the new reports pass the check.

Read the reports before committing: they should hold fictional data and measurements only. The 6 December reports also had the device's model code, iOS build number and hardware board replaced by hand (the folder's README says so), since `collect` doesn't check for those.

## Afterwards

Uninstall the host app by its exact identifier. The tests are inside it, so nothing else was installed:

```sh
xcrun devicectl device uninstall app --device "$UDID" io.github.globoivic.validationhost
xcrun devicectl device info apps --device "$UDID"   # check it's gone and Unfold is still there
```

Never uninstall `io.github.globoivic.unfold`: that is Unfold, and removing it deletes the journal.

Then remove the build and the raw results from the Mac:

```sh
rm -rf /tmp/unfold-validation-dd /tmp/unfold-preflight-dd /tmp/unfold-validation-*.xcresult /tmp/unfold-validation-collect.*
```

The signing step registered an App ID for `io.github.globoivic.validationhost`, possibly one for `io.github.globoivic.validationhost.tests`, and development provisioning profiles on the owner's developer account. The first attempt's signing may also have registered one for the package's test runner. They do nothing on their own; the owner can delete them on the Apple Developer website (Certificates, Identifiers & Profiles) or leave them.

## What This PR Changes

- `ValidationHost/`: the host app and its test target (above).
- `scripts/iphone-validation.sh`: `preflight`, `check` and `collect`. It never signs, installs or talks to a phone.
- The research tests attach their reports to the test results and record the device's conditions. `firstUse` is new.
- `SpeechIntegrationTests` is built only for the Mac, because it calls the Mac's `say` command; that's what let the tests build for iOS.
- No changes to Unfold: its app, data, permissions, entitlements, backups, `Unfold.xcodeproj` and schemes are untouched.
