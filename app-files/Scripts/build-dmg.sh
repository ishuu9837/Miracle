#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
python3 Scripts/check-tool-ledger.py
mkdir -p output .build
temp=$(mktemp -d "$PWD/.build/native.XXXXXXXX")
stage="$temp/stage"
app="$stage/Miracle.app"
mkdir -p "$stage"
derived="${MIRACLE_DERIVED_DATA:-$temp/derived}"
xcodebuild -project Miracle.xcodeproj -scheme Miracle -configuration Release \
  -derivedDataPath "$derived" ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO "$@" build
ditto "$derived/Build/Products/Release/Miracle.app" "$app"
[[ $(lipo -archs "$app/Contents/MacOS/Miracle") == arm64 ]]

[[ $(find "$app" -type f -perm -111 | wc -l) -eq 1 ]]
python3 Scripts/fetch-engines.py --check
pack="$temp/Office"
mkdir -p "$pack" "$app/Contents/Resources/Engines/arm64"
ditto Resources/Engines/arm64/ffmpeg "$app/Contents/Resources/Engines/arm64/ffmpeg"
ditto Resources/Engines/arm64/LibreOffice.app "$pack/LibreOffice.app"
cp Resources/Licenses/LibreOffice-* "$pack/"
mkdir -p "$app/Contents/Resources/Licenses"
cp Resources/Licenses/{FFmpeg-*,arm64-LICENSE,libarchive-COPYING} "$app/Contents/Resources/Licenses/"
strip -S "$app/Contents/MacOS/Miracle"
workers="$app/Contents/Resources/Engines/arm64"
[[ $(lipo -archs "$workers/ffmpeg") == arm64 ]]
"$workers/ffmpeg" -version | grep -- '--disable-everything' >/dev/null || { echo "Run bash Scripts/build-media.sh first"; exit 1; }
codesign --force --sign - --timestamp=none "$workers/ffmpeg"
for binary in "$pack/LibreOffice.app/Contents/MacOS/xpdfimport" "$pack/LibreOffice.app"; do
  codesign --force --sign - --timestamp=none --options runtime --entitlements Resources/OfficeEngine.entitlements "$binary"
done
codesign --verify --deep --strict "$pack/LibreOffice.app"
[[ $(lipo -archs "$pack/LibreOffice.app/Contents/MacOS/soffice") == arm64 ]]
packName="Miracle-Office-26.2.7-222-arm64.zip"
# Keep already verified Office installs usable across app-only rebuilds.
if [[ -f "output/$packName" && $(shasum -a 256 "output/$packName" | cut -d' ' -f1) == 246dbbce0f8cd4e56f565d0d53677ebfd55a808a6bc9ee7406118d312d0ce34f ]]; then
  cp "output/$packName" "$temp/$packName"
else
  ditto -c -k --norsrc "$pack" "$temp/$packName"
fi
python3 - "$temp/$packName" "$pack" "$app/Contents/Resources/Office.json" <<'PYTHON'
import hashlib, json, os, subprocess, sys
from pathlib import Path
archive, folder, descriptor = map(Path, sys.argv[1:])
with archive.open('rb') as stream:
    digest = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1048576), b''):
        digest.update(chunk)
descriptor.write_text(json.dumps(dict(version='26.2.7-222', online=os.getenv('MIRACLE_OFFICE_ONLINE')=='1', sha256=digest.hexdigest(),
    bytes=archive.stat().st_size, installedKB=int(subprocess.check_output(['du','-sk',folder]).split()[0]))))
PYTHON
cmp Resources/ToolCatalog.json "$app/Contents/Resources/ToolCatalog.json"
for part in 1 2 3; do
  cmp "Resources/TeX/packages-$part.zip" "$app/Contents/Resources/TeX/packages-$part.zip"
done
cmp Resources/OptionProfiles.json "$app/Contents/Resources/OptionProfiles.json"
cmp Resources/ContextActions.json "$app/Contents/Resources/ContextActions.json"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --timestamp=none --options runtime --entitlements Resources/Miracle.entitlements "$app"
bytes=$(du -sk "$app" | awk '{print $1 * 1024}')
(( bytes < 150000 * 1024 )) || { echo "App must be below 150000 KB"; exit 1; }
echo "Installed size $bytes bytes"
codesign --verify --deep --strict --verbose "$app"
ln -s /Applications "$stage/Applications"
cp Docs/INSTALL.txt "$stage/Read Me.txt"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
build=$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")
image="Miracle-${version}-Library-${build}-arm64.dmg"
# Finder reads a mounted volume's custom icon from its root.
cp "$app/Contents/Resources/AppIcon.icns" "$stage/.VolumeIcon.icns"
hdiutil create -srcfolder "$stage" -volname Miracle -fs HFS+ -format UDRW "$temp/writable.dmg"
mkdir "$temp/volume"
hdiutil attach -nobrowse -mountpoint "$temp/volume" "$temp/writable.dmg"
trap 'hdiutil detach "$temp/volume"' EXIT
SetFile -a C "$temp/volume"
hdiutil detach "$temp/volume"
trap - EXIT
hdiutil convert "$temp/writable.dmg" -format UDZO -o "$temp/$image"
(( $(stat -f%z "$temp/$image") < 150000000 && $(du -sk "$temp/$image" | awk '{print $1}') < 150000 )) || { echo "DMG must be below 150 MB"; exit 1; }
hdiutil verify "$temp/$image"
mountdir="$temp/check"
mkdir "$mountdir"
hdiutil attach -readonly -nobrowse -mountpoint "$mountdir" "$temp/$image"
trap 'hdiutil detach "$mountdir"' EXIT
codesign --verify --deep --strict --verbose "$mountdir/Miracle.app"
cmp Resources/AppIcon.icns "$mountdir/.VolumeIcon.icns"
[[ $(GetFileInfo -a "$mountdir") == *C* ]]
cmp "$app/Contents/Info.plist" "$mountdir/Miracle.app/Contents/Info.plist"
hdiutil detach "$mountdir"
trap - EXIT
mv "$temp/$packName" output/
mv "$temp/$image" output/
shasum -a 256 "output/$image"
print "$temp"
