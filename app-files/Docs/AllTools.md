# Miracle 1.5 All Tools preview

Miracle 1.5 • All Tools preview for Apple Silicon
macOS 13 or later

Drag Miracle into Applications. This preview shares its app name and settings with earlier builds. Keep a copy of an earlier build before replacing it.

Launch Miracle from Applications. It starts in the menu bar. Click its icon and choose Open Miracle to show Quick Actions and the Dock icon. Close the main window to return to menu bar mode. Minimizing keeps the window in the Dock.

The library includes up to 604 registered tools. Counts follow search and Favorites. Tools that require a newer macOS version are hidden. Check the workspace for supported options. The CSS preview styles one block. The LaTeX editor imports .tex files and ZIP projects with UTF-8 .tex sources. Compile locally with pdfLaTeX or XeLaTeX and preview, copy or save the PDF. Capture tools need device permissions. Screen recording supports an optional microphone and omits system audio.

 In Settings → Preset Studio, choose Wagon Wheel, Bar, Bento, Notch, Shelf or Command HUD. The optional Finder shortcut reads your selection when you tap Shift.

Drag Sample.png inside Preset Studio to check the glow. Save preset applies the controls to that layout. To see the other tools, use the dots button or arrow keys. Shift opens the selected preset in Finder. Shortcuts may need macOS input permissions and can conflict with existing shortcuts.

Hash creates a SHA-256 text file. Encrypt creates a .miracle file. Select that file and choose Decrypt to recover a copy using the same password. Passwords cannot be recovered. Text and encryption tools accept files up to 64 MiB. Batch Rename makes numbered copies. Document exports reflow the text. Background removal requires macOS 14. PDF compression requires macOS 13.4.

Conversions run inside Miracle using macOS frameworks and system libraries. No additional converter apps or downloads are needed. Check Settings → Formats for available outputs. Media support depends on the codecs on your Mac. Document conversions reflow text without preserving images or complex layouts. PPTX and first-sheet XLSX text can be exported to PDF. Pages documents are unsupported.

This is a local ad-hoc signed build without Apple notarization. macOS may block it. Keep system security protections enabled.

## Build and test

Open Miracle.xcodeproj with Xcode 27.2, select Miracle and My Mac. Run swift test -Xswiftc -warnings-as-errors to check the Swift package. Regenerate the Xcode project after adding sources with python3 Scripts/generate_xcode_project.py. Build the local disk image with zsh Scripts/build-dmg.sh. Packaging enforces a 200 MB limit and verifies the ad hoc signature and compressed image.

## Coverage

ToolCatalog.json lists the tools included in this build. ToolEntry.ready checks registered workflows. Tests check unique tool identifiers, registration and counts. A connected entry can share a workflow with other entries. This count does not measure feature parity or end-to-end verification. Inspect Docs/ToolCoverage.csv for the entry list.

Use trusted sample files and verify exports before relying on them. The formatters support simple inputs. YAML support covers flat mappings. The SSH generator displays an unencrypted private key. Review redactions and document exports before sharing. PDF extraction supports page image objects and embedded file name trees. Attachments are saved as numbered binary files with a name manifest. Unsupported structures may be skipped.

Manual verification still needed on a Mac includes Dock transitions, drag tracking on multiple displays, notch fit, haptics, media device permissions, and individual tool output quality.


Build 217

With Wagon Wheel selected, press Shift in Finder before dragging or clicking an action. Ordinary drags never invoke the wheel. Menu and shelf requests use Bento when the wheel is unarmed. In the main window, use Control-Command-F for fullscreen and Command-K for the command palette. Drop files on Quick Actions for contextual tools.

The library contains 604 entries before system availability checks. The catalog tracks registrations, not independently validated feature parity. Seven duplicate entries were consolidated and 62 entries added. Subcategories are inferred from names. The saved image pipeline uses resize, JPEG compression and WebP in that order. JPEG removes transparency. The result view shows file sizes for regular files and thumbnails for supported images. Direct save tools use their own result views.

macOS 26 with installed assets is required for speech transcription, translation and Apple Intelligence features. Transcription uses Apple Speech instead of Whisper. Ask a PDF answers one question from a keyword-ranked excerpt. Verify AI output against the source. The summarizer handles text and PDF chunks. Translation expects two installed language codes. OCR uses Vision. The upscaler uses Lanczos. Object removal stretches adjacent pixels. PDF sanitation rasterizes pages and does not redact visible information. PDF comparison expects matching page counts. Form filling targets text widgets. PDF Office exports reflow text, with tab-separated cells for Excel. The spreadsheet reader handles sheet1.xml and cached values. The JS and TS utilities handle simple line-based formatting only. ZIP projects are read in memory. Save edited TeX files individually. The bundled subset supports common math, BibTeX, TikZ and Beamer examples. Some fonts and packages are unavailable. Use trusted projects only. Compilation has no time limit.

Not included in this preview

Whisper, speaker identification, generative image inpainting, multi-turn document chat, PDF to PowerPoint, PDF/A certification, PDF linearization, JPEG XL encoding, RAW output, MP3 encoding, bcrypt, Argon2, Parquet, PGP and secure file shredding. No secure erasure guarantee is made for SSD or snapshot storage. No external converter is invoked.

Manual checks still needed

Live Finder permissions and drag interaction, fullscreen transitions, installed language assets, GPU and hardware encoders, capture permissions, physical notch alignment and individual workflow quality. The build is ad hoc signed without Apple notarization.

Build 217

The default palette uses XDR Black #000000, Glass Black #101010, Selected #C51E3A and Text #F5F5F7. Custom preset colors are retained. Social graphics support photo placement, color wells and PNG or JPEG export. URL cleanup can remove query strings and fragments. MD5 and SHA-1 are for legacy checksums only.

ReportMapping.csv maps the 549 website entries to 542 distinct catalog IDs. Seven aliases share a workspace. The remaining 62 tools follow the reference list. The website test results describe the reference site only. Mapping a name does not establish complete feature coverage or a passing native workflow.

Build 217 workspace

Home, Quick Actions, All Tools and Presets use crimson #C51E3A. With a preset open, press Shift for Convert, Command for Tools or Control for Actions. A selection stays active until the next mode press or click. Every new session starts with Convert.

Photo Editor and related image tools have a shared live preview. Use the arrows to enlarge a preview. The statistics reflect the displayed image. Export writes new copies using the configured destination. Resize dimensions apply before padding and borders. Lossless formats have no quality setting. Export flattens the current still image and discards EXIF and GPS. The CPU fallback can vary visually from Core Image. Other file tools can preview the input where macOS supports it. The reference screenshots cover additional controls and workflows beyond this preview.

Build 217 option coverage

Search the reference inside each workspace to see the supplied requirements. The 549 entries map to 542 workspaces after merging duplicates. Reference text includes options that are still in development. Only the interactive controls run processing. This preview includes new PDF page tools, batch image output, audio adjustments, document forms and text transforms.

The SwiftLaTeX engine runs locally in JavaScriptCore. Its source accompanies the Xcode project. See Resources/TeX/NOTICE.txt and LICENSE in the app resources for details. The editor accepts UTF-8 TeX up to 200 KB per source and up to 32 MB of project assets. Place included files beside or below the selected root document.
