# Coverage audit — 0.2.0 test build

Updated 2026-10-18. Registered capabilities, implementation coverage, and successful end-to-end checks are separate measures. This build does not establish 249 working conversions or 26 completed file tools.

## Conversion catalog

[CONVERSION_CATALOG.csv](CONVERSION_CATALOG.csv) enumerates 230 ordered pairs, excluding aliases and conversions to the same format. It records conditions separately. These totals follow the user's format list plus DOCX and Pages → PDF as reverse office conversions:

| Family | Registered pairs |
|---|---:|
| Images | 50 |
| Audio | 49 |
| Video | 37 |
| PDF | 9 |
| Documents | 45 |
| Slides | 6 |
| Spreadsheets | 21 |
| Subtitles | 4 |
| Archives | 9 |
| Total | 230 |

The original list without those two document → PDF routes totals 228. No distinct set of the remaining 19 pairs has been identified. The 230 registered requests include the conditional Pages routes and the unavailable GIF audio request; this is not 230 working conversions. JPG/JPEG, TIFF/TIF, Markdown/MD and similar aliases are not counted again. Directory packing is additional behavior, not another file-format pair.

The catalog-count test checks every canonical source against the actual native capability registry. A separate full fixture audit now covers every row in [CONVERSION_RESULTS.csv](CONVERSION_RESULTS.csv): **215 passed, 14 unavailable without Pages, 1 failed (GIF → MP3)**. GIF has no audio track, so its MP3 wheel option now explains that extraction is unavailable. There is no fabricated silent MP3 output.

The full audit exported generated fixtures and reopened the results, using media decoding, native image/PDF loading and office package inspection. It records failed routes explicitly. It does not certify arbitrary damaged, encrypted or complex real-world documents. Tests also validate 300-DPI metadata, output rollback and cancellation. Pages routes still need an environment with Apple Pages.

Reproduce the full audit with `bash Scripts/test-packaged.sh matrix`. Run `Scripts/audit-capabilities.py` to regenerate the requested catalog; that script counts registrations and does not run conversions.

Pages export needs Apple Pages installed and an Automation approval; Pages is absent on this Mac. PDF office exports are best-effort: DOCX/text outputs reflow text (OCR when needed), XLSX exports Page/Text columns rather than reconstructed tables, PPTX creates one slide per page. Document conversions other than direct office → PDF are text-first. Legacy resource-fork text clippings may require exporting TXT first. CSV/TSV export uses the first spreadsheet sheet. GZIP archive export is .tar.gz. RAR is input-only; unsafe links and paths are rejected.

## File tools

The current Tools wheel implements four tools: image Resize, Compress, Rotate right, and PDF Split pages. Image Create PDF is available in Convert. This is not a completed 26-tool catalog.

The supplied document's catalog contains 30 per-type entries / 20 distinct names. Its statuses are recorded in [TOOLS_CATALOG.csv](TOOLS_CATALOG.csv). No marketing count is used to imply missing tools exist.

## File actions

All six requested actions are implemented: AirDrop, Float, Copy, Move, Copy Path, and Terminal (Terminal/iTerm2 preference). Reveal is an additional convenience. Full manual end-to-end coverage is incomplete; AirDrop delivery requires a selected recipient, and Move requires a destination and confirmation. Implementation is not a claim that every action has passed those manual checks.

## Build and release limits

Apple Silicon is the only supported build and runtime platform; Intel is outside scope. Test DMGs are ad-hoc signed, not Developer ID signed or notarized. See INSTALL.txt and THIRD_PARTY.md for installation and redistribution limitations.

## Mac test groups

Run from the project root. Each driver builds a disposable checkout with temporary home, application support and caches. Like Scripts/test.sh, SwiftPM disables its manifest sandbox so it can evaluate Package.swift on restricted hosts. This does not change ProcessRunner. There is no unsandboxed worker path.

| Command | Checks |
|---|---|
| bash Scripts/test-native.sh | 47 in-process cases, including RAR decode, rollback and error classification. No engine binaries are copied. |
| bash Scripts/test-native.sh heic | Matrix SVG to PNG to JPEG and HEIC. On failure, two ImageIO memory controls and HEVC session creation. |
| bash Scripts/test-packaged.sh recovery | Two child-process interruption cases, independent of conversion engines. |
| bash Scripts/test-packaged.sh containment | The production sandbox must allow a private write and explicitly deny a sibling write. |
| bash Scripts/test-packaged.sh workers | Containment followed by seven worker tests using engines copied from MIRACLE_APP (default /Applications/Miracle.app). |
| bash Scripts/test-packaged.sh matrix | Containment, HEIC probe, then 230 registrations. Prints the generated CSV on completion, including product failures. |
| bash Scripts/test-cross-volume.sh | Separate APFS image in normal Terminal. Never run automatically. |

Exit 78 marks an incomplete group due to infrastructure. A failed assertion, a missing pass, or a build failure also returns nonzero. Check the logs for concurrent product errors. A zero from XCTest alone with skips cannot certify a group. The matrix distinguishes conditional Pages entries and the expected silent GIF audio limitation. A completed matrix does not imply 230 successful conversions. No host policy changes are required or recommended.

### M0 gate review · 14 December 2026

| Gate | Engineering status | Evidence and next check |
|---|---|---|
| M0.1 · Rollback | PASS for the hotfix engineering gate | The real second APFS volume test passed and ejected disk4. Serial launch now queues a conversion without blocking the UI. Native tests cover a held journal lock, cancellation and retry. Both interrupted-process tests passed. |
| M0.2 · Test separation | PASS for the hotfix engineering gate | 47 native tests passed locally. Normal Terminal passed containment twice, all seven workers, both HEIC probes and the complete historical matrix. No mandatory test skipped. |
| M0.3 · Performance and privacy | Not started | Await explicit continuation. Existing publication timings cover only a part of S-5. |
| M0.4 · Core spike | Not started | After M0.3. Swift remains the default. |
| M0.5 · Release automation | Not started | After M0.4. Keep the maintenance release separate. |
| v0.3.1 · Public distribution | BLOCKED | Verify Developer ID signing including nested engines, notarization and stapling, exact FFmpeg/x264/x265 corresponding source, build scripts and notices, and a clean installation with Gatekeeper and smoke tests. |

The Terminal transcript identifies macOS 27.2.1 (26B131), arm64. It predates the launch queue change and does not contain a commit hash. The two new queue tests and updated native and recovery suites ran locally after that change. Repeat the four Terminal checks on the exact release candidate before shipping. No release candidate was built.

The matrix has 230 unique registrations. The 215 PASS, 1 FAIL and 14 UNAVAILABLE records match Docs/CONVERSION_RESULTS.csv in all five fields and row order. Tests/Unit/ConversionMatrixTests.swift expects the silent GIF → MP3 failure and marks every Pages route unavailable without checking installation. Real Pages import and export and the installed-app PNG → HEIC result remain UNVERIFIED. There was no observed regression or need for a sandbox or codec change.
