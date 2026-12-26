# Changelog

## 1.7.5 (macOS build 221)

Start dragging a file and tap **Command** to open tools for that file. Drop on a tool to open its editor or run the action. Tap **Shift** for format conversion.

- **Photos** — Crop freely or choose 1:1, 16:9, 9:16, 4:3 or 3:4. Resize by width, height or long edge. Apply a common crop to a batch or adjust photos individually.
- **Video and audio** — Split a video into clips, cover a fixed area throughout a video, or bleep a selected time range. Video redaction does not track moving subjects.
- **Library** — Find tools on redesigned dark cards with blue accents, favourite shortcuts and clearer Run controls. The wheel background uses half its previous opacity when Reduce Transparency is off.
- **Setup** — Check bundled FFmpeg and LibreOffice availability in Optional Downloads. Native Pages export requires Apple Pages and macOS Automation permission.

## 1.6.0 (macOS build 220)

- Tap Shift while dragging files to show direct conversion targets clockwise from the top, including ten PDF sectors.
- Save modern documents with Apple Pages. Native export requires Automation access.
- Export PDF pages as SVG using Draw, and build fixed-layout EPUBs from those vectors.
- Route rich documents through format-aware importers to retain page breaks, tables and embedded content where possible.
- See [Shift wheel results](app-files/Docs/Shift-wheel-220.csv) for the per-format sample checks.

## 1.6.0 (macOS build 219)

- Expand the existing Convert menus for media, camera RAW, documents, PDF, presentations and spreadsheets.
- Bundle FFmpeg and LibreOffice for offline conversions. Export text to legacy Pages ’09 packages.
- Use compressed ZIP entries for Office compatibility while keeping EPUB mimetype stored.
- Apply the supplied Miracle app icon and library logo.

## 1.5.0 (unreleased, macOS build 218)

- Bring the 2.1 preview’s library, Preset Studio, offline TeX workspace and batch recovery into Miracle 1.5.
- Require a fresh Shift press for the Finder shortcut and track modifier changes during jobs and pauses.
- Fix strict SwiftPM builds by excluding documentation artwork and source icons.
- Derive the installer filename from the built app’s version and build number.

## 0.3.0

- Rename the Apple Silicon app and installer to Miracle.
- Rewrite wheel drag targeting to choose the exact sector under the drop point.
- Add Done, dismiss results after Open/Reveal, stop completed windows floating over other apps, and dismiss successful results after four seconds.
- Trim unused office desktop assets and enforce a DMG download below 270 MB.


## 0.2.0 test build

- Add bundled offline media and office engines, image WebP/AVIF, text-first documents, PDF/OCR exports, spreadsheet, subtitle and archive conversions.
- Add selected Finder file + Shift, one-time onboarding, background menu bar lifecycle and optional Open at Login.
- Add wheel pagination, per-format limitations, terminal app preference and shelf edge pinning.
- Target Apple Silicon only and add test DMG packaging and explicit conversion/tool coverage audits.
- Full 249-conversion / 26-tool coverage remains incomplete; current catalog has 230 canonical pairs and four file tools.

## Earlier Xcode update

- Add a native Xcode app project, shared Miracle scheme, and hosted XCTest target.
- Replace the wheel buttons with rounded annular segments and orange conversion highlighting based on the supplied reference.
- Add a SwiftUI canvas preview for wheel geometry.

## 0.1.0

- Add a native menu bar app with three radial operation menus and a file-picker alternative.
- Add system image conversion, image editing, image-to-PDF, PDF splitting/rendering/text extraction.
- Add a floating file shelf, common file actions, job cancellation and feedback.
- Add output settings, collision-safe publishing, and private local SQLite history.
