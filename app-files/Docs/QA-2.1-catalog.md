# Miracle 2.1 catalog checks

The catalog contains 608 entries across 12 categories. Availability depends on macOS, optional engines, hardware, permissions, and installed languages.

PitchAudit.csv records the broad sample run. A sample output means a tool produced a result in an automated test. For text tools this may only establish that the editor returned nonempty text. For files the check requires an output with content, with additional readback for images and PDFs. For generators it may be an in-memory render. The test does not score accuracy, test every option, or verify every extension listed in an input hint.

Build 227 closes the 18 outstanding checks from build 226. The combined audit retains 590 sample results from the previous pass. Thirteen more tools ran in hosted SwiftUI windows using controlled inputs. Those checks exercised the views directly, including a synthetic key event, without clicking through every system dialog. Five capture tools used the actual Mac display, camera or microphone. The tests decoded the resulting files and deleted them. The tests establish recording and decoding, not subjective video or sound quality. The recorder now waits for the macOS start callback before indicating that recording is active.

The cross-volume save test passed using a temporary mounted HFS+ disk image. The image was ejected after the test. No entry counts as a manual 2.1 pass. ToolStatus.csv tracks the separate set of named regression tests and prior manual evidence. Its counts overlap with PitchAudit.csv.

## Reproduce on macOS

From app-files with the bundled engines installed, run the following in zsh. Use the new formats directory printed by the first command. Use a clean test account with the desired on-device models enabled. Pages automation may request permission.

```zsh
zsh Scripts/test-formats.sh
export MIRACLE_PROBE="/absolute/path/to/the/new/formats.directory"
python3 Scripts/catalog-fixtures.py "$MIRACLE_PROBE"
swift test --filter 'OptionsTests|TeXTests' > catalog.log 2>&1
swift test --filter testDockPersistenceAndInputCoverage >> catalog.log 2>&1
python3 Scripts/catalog-report.py catalog.log
```

Inspect REVIEW lines even when XCTest succeeds. The probe records unavailable inputs and errors independently so later tools still run. Editor fixture numbers refer to the ordered sample list in probeTool in OptionsTests.swift. A later retry can select comma-separated tool IDs with PROBE_IDS. Unset that variable before a full run.

## Supplemental checks

Run `swift test --filter 'testTimersAndKeyboard|testCreativeWorkflows' > desks.log 2>&1` to check the hosted views.

The opt-in test records the entire main display, microphone and camera. Run it only with consent in a clean environment. Set `MIRACLE_LIVE_CAPTURE_IDS=551,543,640,98,553` for the invocation of `swift test --filter testLiveCapture > live.log 2>&1`. Allow requested permissions. Use `python3 Scripts/catalog-report.py catalog.log desks.log live.log` to include those results. The last passing log supplied for each capture takes precedence.
