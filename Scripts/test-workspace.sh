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
mkdir -p "$work"/{home,tmp,cache,src/Resources,src/output}
export TMPDIR="$work/tmp/" HOME="$work/home" CFFIXED_USER_HOME="$work/home" CLANG_MODULE_CACHE_PATH="$work/cache"
unset MIRACLE_FULL_MATRIX_REPORT MIRACLE_CRASH_TEST_ID
for p in App Core Engines Features Persistence Services Shared Tests Package.swift; do
    [[ -z "$(find "$p" -type l -print -quit)" ]] || exit 94
    cp -R "$p" "$work/src/"
done
cd "$work/src"
mkdir Docs Scripts Miracle.xcodeproj
touch CHANGELOG.md README.md
# Foundation may return Darwin's per-user T directory even with TMPDIR set.
effective=$(swift -e 'import Foundation; print(FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path)')
effective=$(cd "$effective" && pwd -P)
[[ "$effective" == "$(cd "$outer" && pwd -P)" || "$effective" == "$(cd "$TMPDIR" && pwd -P)" ]] || exit 95
run_suite() {
    # Same manifest-only setting as Scripts/test.sh. Worker Seatbelt remains mandatory.
    swift test --disable-sandbox --cache-path "$work/cache" --config-path "$work/config" --security-path "$work/security" "$@"
}
