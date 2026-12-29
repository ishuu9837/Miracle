# Changelog

## Miracle 2.0.9 for Mac

Build 234 · Apple Silicon · macOS 13 or later

### Home improvements in build 234

- Everyday tools now fills four rows of three cards at the default window size. Recently used has room for its first row. Find Video to MP3 and QR Code Generator through Filter tools or All Tools.
- Commands, History and Settings have separate controls. The new Workspace heading, shorter sidebar fade and brighter counts make navigation easier to scan.
- Updated monochrome icons distinguish image and video compression from PDF actions.

### Home and navigation

- Compact cards put Compress PDF and Merge PDF side by side at the 780 × 550 minimum window size.
- Use ⌘K for Quick Commands and ⌘F to filter tools. The sidebar fades at the bottom when there’s more to scroll.
- Batch conversions and Float shelf are in Quick Actions. Optional downloads and About are in Settings.
- The window keeps its background blur. Navigation uses native Liquid Glass on macOS 26 and later, with standard materials on older systems. The Home headline now uses a supported Manrope weight.

### XS wheel

Start dragging a file in Finder, then tap Shift. The wheel adapts to the available formats. Its centre shows the file size at rest and the selected action on hover. Haptics follow selection changes on supported hardware.

### Verification and limits

The catalog report covers 608 tools across 12 categories with sample outputs, rendering, workflow and device checks. Coverage varies by tool and does not establish that every option or input works. Camera photo, webcam video, microphone, screen video and screen GIF captures decoded successfully. The accessibility review used the Mac’s normal display settings and an isolated test build with all three accessibility branches enabled. System-wide enabled settings remain unverified.

### Install

Quit Miracle, open **miracle.dmg**, and drag Miracle into Applications. This build is ad hoc signed and not notarized by Apple. Check the SHA-256 digest before opening. The optional Office pack is unchanged. Existing installations can keep it.

## Miracle 2.0.8 for Mac

Build 231 · Apple Silicon · macOS 13 or later

### What changed since 2.0.5

- Preview the camera before taking a photo or recording video. Expand the preview to full screen and return to the same camera session.
- Audio Ducking now accepts a video or audio background and a separate voice track. Swap the tracks, mix stereo sources and see which input is missing before starting.
- The wheel shows the hovered action in the centre. All six interaction presets use a neutral selection, and older saved colours no longer override it.
- On macOS 26 and later, controls use native Liquid Glass. Earlier versions use system materials. Settings now includes wheel sizing, format search and conversion availability.

### Install or update

Download **miracle.dmg**, quit Miracle, then drag the app into Applications. This build is ad-hoc signed and has not been notarized by Apple. Check the download against **SHA256SUMS.txt** before opening. No activation key is required.

The optional **Miracle-Office-26.2.7-222-arm64.zip** is unchanged. Keep your installed pack or use Optional Downloads. Native Pages export requires Apple Pages. Some features require device permissions or newer macOS versions.

### Verification and limitations

All 608 tool workspaces mounted in layout tests. The conversion matrix decoded 270 sample outputs. GIF-to-MP3 was unavailable because the GIF has no audio. The five live capture workflows were not rerun on this build. Detailed backgrounds can show through the library window.

## Miracle 2.0.5 for Mac

Build 228 · Apple Silicon · macOS 13 or later

### What changed

- Home and All Tools now use the same card grid. Filter by input type or batch support, star a tool, or drop a file onto its card.
- Each workspace shows accepted inputs. More tools have labelled controls, units and validation before a job starts.
- Choose **Settings → General → Show Miracle in Dock** independently of the menu bar icon. If both are hidden, reopen Miracle through Spotlight or Applications.
- Results show output paths and file details, including image dimensions, PDF page counts or media duration where available.
- Fixed ICO export for rectangular images and preserved smaller icon sizes. Screen, voice and webcam recorders now wait for macOS to confirm recording has started.

### Installation

Download **miracle.dmg**, quit Miracle and drag the app into Applications. This build is ad-hoc signed and has not been notarized by Apple. Verify the checksum before opening. No activation key is required.

The optional **Office pack** is unchanged. Keep your existing installation or install it through Optional Downloads. Native Pages export requires Apple Pages. Some tools require a newer macOS version, installed language models or device permissions.

### Testing

The 608-tool catalog has 590 sample output checks, 13 hosted workflow checks and five live capture checks across the preview builds. This covers representative inputs. Output accuracy, every format combination and every manual interaction have not been verified.

## Miracle 2.0 for Apple Silicon
Build 223 · macOS 13 or later · no activation key

### Updated 2.0 installer
Already on build 223? Download **miracle.dmg** again and replace the app to get these fixes. The version number stays the same. Keep your existing Office pack.

- Home and All Tools now share one sidebar, category counts and card layout.
- Settings groups less-used controls under expandable sections. Open Presets → Preset Studio to adjust the selected layout.
- Choose a size from −5 to +5 in 5% steps. Zero restores the default size. The wheel now respects your saved size.

[Updated app source](https://github.com/ishuu-me/Miracle/tree/b6fd1828b140f49c9177172e68764414c00e3822) · The original v2.0 source tag is unchanged.

### What’s new
- Search the redesigned Tool Library with Command-K, star frequently used tools and drop files directly onto Home.
- Queue mixed files and folders, track individual results, retry failures and save naming recipes.
- Watch a folder while the batch panel is open. New files go through your selected workflow and outputs land in Miracle Results.
- Create searchable PDFs with on-device OCR, protect PDFs with a password or remove protection using the current password. Set target sizes for JPEG and MP4 exports and remove photo metadata.
- Choose optional engines during setup. Empty or unavailable downloads no longer show a misleading Resume action.

### Install or upgrade
Quit Miracle, open **miracle.dmg** and drag Miracle into Applications. Replace the previous app when prompted. The app is ad hoc signed and has not been notarized by Apple. macOS may block first launch. Verify the checksums below before opening.

**Office pack** is optional for Word, Excel and PowerPoint conversions. Install from Optional downloads or select **Install Office ZIP** and choose the intact ZIP below. Revision 222 is the compatible engine for app build 223. Existing matching installations can be reused. Video tools are included. Native Pages export requires Apple Pages and Automation permission.

### Verification and limits
The updated interface passed 18 targeted tests. At the original 2.0 release, 116 automated tests passed including a separate cross-volume run. The conversion matrix decoded 270 outputs. GIF has no audio for MP3 extraction. Searchable PDF creation renders pages and overlays recognized text, so retain vector originals. Windows remains on its separate preview release.

### SHA-256
```
1c89f27900161fb480bc5e2ab0b72b0f5b09e962645f52093402ffa76e50ece7  miracle.dmg
246dbbce0f8cd4e56f565d0d53677ebfd55a808a6bc9ee7406118d312d0ce34f  Miracle-Office-26.2.7-222-arm64.zip
```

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
