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
[[ ! -e "$app/Contents/Resources/Engines" ]]
[[ $(find "$app" -type f -perm -111 | wc -l) -eq 1 ]]
cmp Resources/ToolCatalog.json "$app/Contents/Resources/ToolCatalog.json"
for part in 1 2 3; do
  cmp "Resources/TeX/packages-$part.zip" "$app/Contents/Resources/TeX/packages-$part.zip"
done
cmp Resources/OptionProfiles.json "$app/Contents/Resources/OptionProfiles.json"
cmp Resources/ContextActions.json "$app/Contents/Resources/ContextActions.json"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --timestamp=none --options runtime --entitlements Resources/Miracle.entitlements "$app"
bytes=$(du -sk "$app" | awk '{print $1 * 1024}')
(( bytes <= 200000000 )) || { echo "App exceeds 200 MB"; exit 1; }
echo "Installed size $bytes bytes"
codesign --verify --deep --strict --verbose "$app"
ln -s /Applications "$stage/Applications"
cp Docs/INSTALL.txt "$stage/Read Me.txt"
hdiutil makehybrid -hfs -hfs-volume-name Miracle -o "$temp/raw.dmg" "$stage"
hdiutil convert "$temp/raw.dmg" -format UDZO -o "$temp/Miracle-2.1-Library-217-arm64.dmg"
hdiutil verify "$temp/Miracle-2.1-Library-217-arm64.dmg"
hdiutil convert "$temp/Miracle-2.1-Library-217-arm64.dmg" -format UDTO -o "$temp/roundtrip"
cmp "$temp/raw.dmg" "$temp/roundtrip.cdr"
mv "$temp/Miracle-2.1-Library-217-arm64.dmg" output/
shasum -a 256 output/Miracle-2.1-Library-217-arm64.dmg
print "$temp"
