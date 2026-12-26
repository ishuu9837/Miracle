# Miracle 1.6 for Apple Silicon

Build 220 keeps the existing presets. Start dragging a file and tap Shift. Release Shift and drop on a sector. Available targets depend on the source. The same-format target is omitted. GIF has no audio track, so audio extraction is available only for videos with sound.

## Build and check

Run these commands from the app-files directory on an Apple Silicon Mac with Xcode installed.

```sh
python3 Scripts/fetch-engines.py
python3 Scripts/trim-office-engine.py
zsh Scripts/build-dmg.sh
zsh Scripts/test-formats.sh --raw
```

The DMG script copies the local converters and licenses into the app, signs the staged binaries and verifies the mounted image. Use that packaged app for distribution testing. The converters are excluded from Git. The standalone Xcode Release target does not perform the packaging step.

The format test generates sample files and checks the conversion menu, runs the converter and reopens the outputs. Audio and video are decoded with FFmpeg. Office containers are checked for expected XML parts, text exports for sample content, and archives by repacking and reading. The optional RAW run downloads eight CC0 camera samples from raw.pixls.us and checks them against [the recorded checksums](RAW-fixtures.tsv). No user files are uploaded.

## Scope

- [Wheel test results](Shift-wheel-220.csv) record one fixture per input type. These checks do not establish visual fidelity, support for every codec or compatibility with every camera model.
- Pages export uses the installed Apple Pages app and requires Automation access. The tests reopen exported documents in Pages and check their PDF text.
- Document exports may reflow text and omit media. PDF to XLSX places extracted lines alongside page numbers. CSV and TSV use the first worksheet.
- PDF image exports render all pages at 300 DPI. SVG keeps vector content as shapes and text. Bitmap images remain bitmaps. PDF/A-2b export uses LibreOffice. Check compliance with an independent validator before archival use.
- The local app is ad-hoc signed. It has no Apple notarization. The bundled converters have [separate licenses](THIRD_PARTY.md).
