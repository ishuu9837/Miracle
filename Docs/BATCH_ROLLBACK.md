# Batch publication and crash recovery (M0.1)

JobQueue still runs conversions serially. It checks every selected input, prepares every resulting file or package in a private, mode 0700 sibling directory on its destination volume, then retires the engine workspace. Verification covers a nonempty, fully readable regular file or a tree of safe package members. It rejects symlinks, multiply linked files and unsupported node types. It records device, inode, birth time, length and SHA-256. File-type-specific decode and fidelity checks are separate M2a work.

OutputResolver reserves collision-free names across the batch using the v0.3.0 suffixes, including `a-converted.md`, `a-converted 2.md` and existing flat page names. Reservations do not create final files. The output directory can change between reservation and publication. BatchCommit checks the directory identities and uses `renameatx_np` with `RENAME_EXCL` on pinned directory descriptors. This is the descriptor-relative variant of `renamex_np`. A late collision fails the batch without replacing the competing file. Filesystems without this guarantee fail closed.

## Commit boundary

A private journal under `~/Library/Application Support/Miracle/BatchCommits/` is synchronized before publication. One local directory lock excludes simultaneous recovery and publication. The journal records intended names and identities before the first rename, so a crash immediately after a rename needs no subsequent published flag. Clearing the journal commits the batch. Cancellation observed before that point triggers recovery. After commit, a cancellation cannot retract a successful result.

Each rename is atomic on its destination volume. Multiple names, especially across volumes, have no single atomic visibility point. A reader can see a prefix during the commit itself. Failure or interruption before commit completion leads to rollback. A file is reclaimed only if its identity and content still match. Reclaim uses exclusive rename into the private slot and a second identity check before disposal. A last-moment replacement is restored exclusively when possible. A collision during restoration leaves the object in the private slot and reports that path. No rollback unlinks a public output pathname.

The next launch checks unfinished journals. It leaves changed or unverifiable files in place and shows the affected paths in the result panel. Unavailable destinations retain pending journals for retry on a later launch. Never delete a pending journal or hidden staging directory manually during recovery. A crash before intent creation may leave private scratch data. No final names have been published then. A crash after journal removal may leave empty directories. Filesystem or controller power-loss behavior and hostile concurrent writers with access to private files remain limitations.

## Regression coverage

Run the focused SwiftPM XCTest class `BatchCommitTests` in an isolated checkout under a new private temporary directory with temporary HOME, CFFIXED_USER_HOME and TMPDIR. The suite checks the root and builds its own inputs. The child-process crash test terminates only its disposable XCTest process. The cross-volume test skips unless a distinct temporary filesystem is mounted at `$TMPDIR/miracle-test-volume`. Disk-full testing injects ENOSPC at a publication boundary.

M0.1 changes zero conversion pairs and zero tools. Keep the existing catalogs unchanged. Require real cross-volume testing and the separate M0.2 production sandbox run before a hotfix release.
