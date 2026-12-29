#!/bin/bash
# Exercise the enabled branches in a temporary SwiftPM copy. This does not
# simulate macOS compositing, modify user defaults or affect release builds.
set -euo pipefail
cd "$(dirname "$0")/../.."
out=$(mktemp -d "$PWD/output/accessibility-enabled.XXXXXXXX")
work=$(mktemp -d "${TMPDIR:-/tmp}/miracle-display.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
echo "$out"
mkdir -p "$work/app-files/Resources" "$work/backend"
cp Package.swift "$work/"
cp -R app-files/{App,Core,Features,Shared,Tests} "$work/app-files/"
cp -R backend/{Engines,Persistence,Services} "$work/backend/"
cp -R app-files/Resources/{Fonts,BrandLogo.png,TeX,OptionProfiles.json,ToolCatalog.json,ContextActions.json} "$work/app-files/Resources/"
cd "$work"
python3 - <<'PY'
from pathlib import Path
import re
for name,value in [('accessibilityReduceTransparency','Bool = true'),('accessibilityReduceMotion','Bool = true'),('colorSchemeContrast','ColorSchemeContrast = .increased')]:
    count = 0
    for f in Path('app-files').rglob('*.swift'):
        text,n = re.subn(r'@Environment\(\\\.'+name+r'\) private var (\w+)',r'private let \1: '+value,f.read_text())
        if n:
            f.write_text(text)
            count += n
    assert count, name
    print(name,count)
p=Path('app-files/Tests/Unit/InteractionTests.swift')
p.write_text(p.read_text().replace('NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? "on" : "off"', '"app-enabled"'))
PY
MIRACLE_READABILITY="$out" MIRACLE_GLASS_REVIEW="$out" MIRACLE_XS_REVIEW="$out" swift test --filter 'testLibraryReadability|testWheelReview|testXSFileFamilies|testLibrarySurfaces'
