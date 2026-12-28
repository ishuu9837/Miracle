#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p .build
python3 Scripts/fetch-engines.py --check
export MIRACLE_MATRIX=$(mktemp -d "$PWD/.build/formats.XXXXXXXX")
echo "$MIRACLE_MATRIX"
ff="$PWD/Resources/Engines/arm64/ffmpeg"
lo="$PWD/Resources/Engines/arm64/LibreOffice.app/Contents/MacOS/soffice"
cp Tests/Fixtures/regular-files.rar "$MIRACLE_MATRIX/sample.rar"
(
cd "$MIRACLE_MATRIX"
function convertFixture() {
  "$lo" "-env:UserInstallation=$(python3 -c 'from pathlib import Path;print(Path("profile").absolute().as_uri())')" --headless --convert-to "$@"
}
echo 'Miracle sample' >sample.txt
cp sample.txt sample.md
textutil -convert docx sample.txt
textutil -convert rtf sample.txt
textutil -convert rtfd sample.txt
echo 'Miracle,42\nExample,20' >sample.csv
tr ',' '\t' <sample.csv >sample.tsv
for ext in xlsx ods xls; do convertFixture "$ext" sample.csv; done
convertFixture pdf sample.docx
convertFixture 'pptx:Impress MS PowerPoint 2007 XML' --infilter=impress_pdf_import sample.pdf
convertFixture ppt sample.pptx
echo '1\n00:00:01,000 --> 00:00:02,000\nMiracle\n' >sample.srt
echo 'WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nMiracle\n' >sample.vtt
echo '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="64"><rect width="96" height="64" fill="red"/></svg>' >sample.svg
zip -q sample.zip sample.txt
tar -cf sample.tar sample.txt
gzip -c sample.tar >sample.gz
"$ff" -loglevel error -f lavfi -i testsrc2=size=96x64:rate=12 -f lavfi -i sine=frequency=440 -t 1 -c:v libx264 -c:a aac sample.mp4
for ext in mov avi wmv webm mkv gif wav mp3 ogg flac aiff m4a wma opus; do
  codecs=()
  case "$ext" in
    wmv) codecs=(-c:v wmv2 -c:a wmav2 -f asf);;
    wma) codecs=(-vn -c:a wmav2 -f asf);;
    ogg) codecs=(-vn -c:a libvorbis);;
    webm) codecs=(-c:v libvpx-vp9 -c:a libopus);;
  esac
  "$ff" -loglevel error -i sample.mp4 "${codecs[@]}" sample.$ext
done
)
swift test --filter testConversionMatrix16
if [[ "${1:-}" == --raw ]]; then
  export MIRACLE_SOURCES=""
  while IFS=$'\t' read -r ext digest url; do
    target="$MIRACLE_MATRIX/sample.$ext"
    curl -fsSL --proto '=https' --proto-redir '=https' "$url" -o "$target"
    [[ $(shasum -a 256 "$target" | cut -d' ' -f1) == "$digest" ]]
    MIRACLE_SOURCES+=" $ext"
  done < Docs/RAW-fixtures.tsv
  swift test --filter testConversionMatrix16
fi
