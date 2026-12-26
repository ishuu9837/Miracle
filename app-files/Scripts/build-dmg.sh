#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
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
ditto Resources/Engines/arm64 "$app/Contents/Resources/Engines/arm64"
ditto Resources/Licenses "$app/Contents/Resources/Licenses"
workers="$app/Contents/Resources/Engines/arm64"
codesign --force --sign - --timestamp=none "$workers/ffmpeg"
for binary in "$workers/LibreOffice.app/Contents/MacOS/xpdfimport" "$workers/LibreOffice.app"; do
  codesign --force --sign - --timestamp=none --options runtime --entitlements Resources/OfficeEngine.entitlements "$binary"
done
cmp Resources/ToolCatalog.json "$app/Contents/Resources/ToolCatalog.json"
for part in 1 2 3; do
  cmp "Resources/TeX/packages-$part.zip" "$app/Contents/Resources/TeX/packages-$part.zip"
done
cmp Resources/OptionProfiles.json "$app/Contents/Resources/OptionProfiles.json"
cmp Resources/ContextActions.json "$app/Contents/Resources/ContextActions.json"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --timestamp=none --options runtime --entitlements Resources/Miracle.entitlements "$app"
bytes=$(du -sk "$app" | awk '{print $1 * 1024}')
(( bytes <= 900000000 )) || { echo "App exceeds 900 MB"; exit 1; }
echo "Installed size $bytes bytes"
codesign --verify --deep --strict --verbose "$app"
ln -s /Applications "$stage/Applications"
cp Docs/INSTALL.txt "$stage/Read Me.txt"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
build=$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")
image="Miracle-${version%.0}-Library-${build}-arm64.dmg"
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
mv "$temp/$image" output/
shasum -a 256 "output/$image"
print "$temp"
