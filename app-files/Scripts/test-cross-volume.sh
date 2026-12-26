#!/bin/bash
# Run only from a normal Mac Terminal. No pre-existing mount or file is reused.
source "$(dirname "$0")/test-workspace.sh"
mount="$effective/miracle-test-volume"
image="$work/volume.sparseimage"
mkdir "$mount"
attached=0
cleanup_volume() {
    if [[ "$attached" == 1 ]]; then
        if ! hdiutil detach "$mount"; then
            echo "Detach failed. Preserved $work. Retry hdiutil detach \"$mount\" before removing it." >&2
            exit 96
        fi
    fi
    if [[ -d "$mount" ]]; then rmdir "$mount" || exit 97; fi
    cleanup_workspace
}
trap cleanup_volume EXIT
hdiutil create -size 256m -fs APFS -volname MiracleTemp -type SPARSE "$image"
hdiutil attach -nobrowse -mountpoint "$mount" "$image"
attached=1
[[ "$(stat -f %d "$mount")" != "$(stat -f %d "$work")" ]] || exit 98
run_suite --filter 'BatchCommitTests.testCrossVolumePublication$' 2>&1 | tee "$work/result"
grep -Eq "testCrossVolumePublication.*passed" "$work/result" || { echo "No confirmed cross-volume pass"; exit 1; }
