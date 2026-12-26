# M0.1 follow-up evidence

## Legacy replay audit

Baseline 8406374. Compare Tests/Unit/BatchCommitTests.swift with Core/Jobs/JobQueue.swift and Core/Output/OutputResolver.swift at that revision. The replay inserts before-move and after-publish callbacks, omits recovery on the old side and supplies the old queue with an ignored journal argument. Eleven failed test names do **not** establish eleven regressions.

| Test | What failed on the old side |
|---|---|
| testOriginalReplacementReproduction | Real. Also reproduced without observation hooks using the original progress callback. The replacement was gone (Cocoa 260) after the second conversion failed. |
| testCancellationDuringStaging | Real early visibility at 50% via existing progress. No hook needed. This does not show a failure to clean up after cancellation. |
| testFinalInputFailsWithoutEarlyPublication | Real early visibility via existing progress before the empty final output failed. Final cleanup succeeded. |
| testIdenticalReplacementSurvives | Hook-timed real path deletion of a different inode with identical bytes. No independent uninstrumented replay. |
| testReplacementSurvives | Hook-timed real path deletion of different bytes. Same underlying bug as the original reproduction. |
| testSameSizeEditSurvives | Hook-timed real path deletion of in-place edits. |
| testReplacementOnCancel | Hook-timed cancellation after replacement. Old path cleanup removed the replacement. |
| testSymlinkReplacement | Hook-timed deletion of the replacement link. No evidence of deletion of its target. |
| testInterruptedCommitRecovery | Simulated exit after publication. The old implementation lacked recovery, and the harness omitted the new recovery call. A leftover file in this simulation is not a real app relaunch test. |
| testCancellationDuringCommit | Harness artifact. Only the assertion requiring a new journal failed. No proof of a legacy cancellation cleanup defect. |
| testDiskFullDuringCommit | Harness artifact. Only the journal assertion failed, with ENOSPC injected at the second move. No physical disk exhaustion or legacy cleanup defect demonstrated. |

## Publication cost

MacBook Air M5, 16 GB, APFS. Run bash Scripts/benchmark-publication.sh at the repository root. Three paired optimized trials, reverse order on trial two, medians below. Random temporary payloads created and synchronized before timing. Measures publication through the actual resolver (8406374), batch with full copy (7da532e), then batch with clone (23abe2e). Excludes conversion and fixture generation. No extrapolation to other Macs or volumes.

| Fixture and run | Total ms | Copy ms | Hash ms | Attributed read / write bytes |
|---|---:|---:|---:|---:|
| 2 GiB old, paired with copy | 0.243 | 0.100 | 0 | 0 / 0 |
| 2 GiB copy | 3106.35 | 1072.22 | 2032.31 | 6442455040 / 2147495936 |
| 2 GiB old, paired with clone | 0.237 | 0.113 | 0 | 0 / 0 |
| 2 GiB clone | 2009.93 | 0.113 | 2006.07 | 2668707840 / 12288 |
| 100 × 64 KiB old, paired with copy | 18.81 | 9.04 | 0 | 0 / 0 |
| 100 × 64 KiB copy | 61.73 | 21.82 | 8.91 | 16384 / 8658944 |
| 100 × 64 KiB old, paired with clone | 18.93 | 9.10 | 0 | 0 / 0 |
| 100 × 64 KiB clone | 63.31 | 10.06 | 21.61 | 6553600 / 2105344 |

proc_pid_rusage attributes disk I/O to the process. Caching, writeback and APFS sharing affect it. Zero does not mean no filesystem operations. Each batch still hashes twice (4 GiB or 12.5 MiB of logical reads). A non-cloning filesystem also copies one payload. The clone saves about 1.10 s on the large fixture. Small-batch latency remains about 44 ms above the paired old path. Keep both checks. Direct engine writes could help on non-cloning volumes but require separate design and review.

## Manual gate

Run bash Scripts/test-cross-volume.sh from the checkout in ordinary Terminal. It derives all temporary environment variables, creates a sparse APFS image, attaches it at the Foundation temp mount expected by the test and detaches on exit. A skip, attach failure or missing pass is UNVERIFIED. Do not run inside Codex. A failed detach preserves the image for manual cleanup.

Launch recovery operates on recorded private slots only. Unlogged scratch, unverified partial writes and changed data are deliberately left alone. Review warnings before deleting anything.

## Mac upgrade plan amendments

**S-5 publication baseline · M0.1** — Median of three paired trials on the M5 MacBook Air with 16 GB RAM and APFS. Two SHA-256 passes cost 2,006.07 ms for one 2 GiB file and 21.61 ms for 100 × 64 KiB. Total publication with cloning took 2,009.93 ms and 63.31 ms respectively. The paired v0.3.0-equivalent resolver took 0.237 ms and 18.93 ms. Both checks remain required. Keep publication in the end-to-end measurement and report its cost separately. Conversion throughput and S-5 target attainment remain UNVERIFIED. See Docs/M01_FOLLOWUP.md and Scripts/benchmark-publication.sh.

### M2a exit requirements

- **Before enabling concurrency**, replace the directory-wide lock in Core/Output/CommitJournal.swift with independent exclusive locks keyed by immutable job ID. Recovery must take the same job lock, skip live owners and reconcile abandoned work exactly once. Keep exclusive destination publication and identity checks across jobs. Block concurrent scheduling until tests cover simultaneous unrelated jobs, competing final names, cancellation, worker death and relaunch during commit. Retain the serial fallback.
- **Typed encoder errors** belong in the M2a engine adapter and UI mapping. Add encoderUnavailable(format, underlyingStatus) only when the encoder reports unavailability or a capability probe confirms it. A false ImageIO finalize result alone is inconclusive. Distinguish verified ENOSPC, permission errors, invalid input and unknown encoding errors. Show the format and an actionable retry message through App/AppModel.swift. Test all cases, including a healthy HEIC round trip. No codec fallback or change to Engines/Image/ImageEngine.swift in M0.
