# Source with bash from a test driver. One private checkout per invocation.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
outer=$(getconf DARWIN_USER_TEMP_DIR)
[[ "$outer" =~ ^/(private/)?var/folders/[^/]+/[^/]+/T/$ && -O "$outer" ]] || exit 91
work=$(mktemp -d "${outer}miracle-suite.XXXXXXXX")
[[ -O "$work" && ! -L "$work" && "$work" == "$outer"miracle-suite.* ]] || exit 92
cleanup_workspace() {
    cd /
    [[ "$work" == "$outer"miracle-suite.* && -O "$work" && ! -L "$work" ]] || exit 93
    rm -rf -- "$work"
}
trap cleanup_workspace EXIT
mkdir -p "$work"/{home,tmp,cache,src/app-files/Resources,src/output}
export TMPDIR="$work/tmp/" HOME="$work/home" CFFIXED_USER_HOME="$work/home" CLANG_MODULE_CACHE_PATH="$work/cache"
unset MIRACLE_FULL_MATRIX_REPORT MIRACLE_CRASH_TEST_ID
cp ../Package.swift "$work/src/"
mkdir "$work/src/backend"
for p in App Core ../backend/Engines Features ../backend/Persistence ../backend/Services Shared Tests; do
    [[ -z "$(find "$p" -type l -print -quit)" ]] || exit 94
    cp -R "$p" "$work/src/app-files/$(dirname "$p")/"
done
for resource in Resources/{Fonts,BrandLogo.png,TeX,OptionProfiles.json,ToolCatalog.json,ContextActions.json}; do
    [[ -z "$(find "$resource" -type l -print -quit)" ]] || exit 94
    cp -R "$resource" "$work/src/app-files/Resources/"
done
cd "$work/src"
mkdir app-files/{Docs,Scripts,Miracle.xcodeproj}
touch CHANGELOG.md README.md
# Foundation may return Darwin's per-user T directory even with TMPDIR set.
effective=$(swift -e 'import Foundation
let src = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).resolvingSymlinksInPath()
let base = src.deletingLastPathComponent().path + "/"
for path in [URL(fileURLWithPath: NSHomeDirectory()), FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]] {
    guard path.resolvingSymlinksInPath().path.hasPrefix(base) else { exit(95) }
}
print(FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path)')
effective=$(cd "$effective" && pwd -P)
[[ "$effective" == "$(cd "$outer" && pwd -P)" || "$effective" == "$(cd "$TMPDIR" && pwd -P)" ]] || exit 95
run_suite() {
    # Same manifest-only setting as Scripts/test.sh. Worker Seatbelt remains mandatory.
    swift test --disable-sandbox --cache-path "$work/cache" --config-path "$work/config" --security-path "$work/security" "$@"
}

# Infrastructure is a distinct nonzero result. No failed or skipped test is green.
checked_suite() {
    local expected=$1 status=0
    shift
    run_suite "$@" 2>&1 | tee "$work/run.log" || status=$?
    if grep -Eq 'MIRACLE_INFRASTRUCTURE:|sandbox-exec: sandbox_apply:' "$work/run.log"; then
        echo "INFRASTRUCTURE — required host service unavailable. Test group incomplete." >&2
        exit 78
    fi
    if [[ "$status" != 0 ]]; then exit "$status"; fi
    if [[ $(grep -c "Test Case .* passed (" "$work/run.log") != "$expected" ]] ||
       grep -q 'Test Case .* skipped' "$work/run.log"; then
        echo "Incomplete test selection. Expected $expected passes." >&2
        exit 1
    fi
}
