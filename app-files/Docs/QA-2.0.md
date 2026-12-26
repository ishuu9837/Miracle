# Miracle 2.0 preview · build 223

The Apple Silicon DMG passed hdiutil verification and the staged app passed deep, strict codesign verification. The signature is ad hoc. This is a local build.

- DMG SHA-256 `e2431c5f988bd316e5d10e7f89f0b5d066aaefbb22f8d235fb791221c37cb32a`
- Office ZIP SHA-256 `246dbbce0f8cd4e56f565d0d53677ebfd55a808a6bc9ee7406118d312d0ce34f`

Setup has no activation step. The preview accepts the matching Office ZIP locally. An empty download cannot be resumed. Keep online installation disabled until the corresponding asset is published and verified. The installed pack converted a DOCX fixture to PDF.

Watch mode runs while the batch panel is open. Use a dedicated folder and add files after starting the watch. Results go into Miracle Results. Searchable PDF creation renders pages and adds OCR text. Keep original vector documents.

Before public release, test first launch on a clean Mac, Finder drag gestures, login and removal, and the published pack download. The automated conversion matrix does not exercise every library card manually.

The full suite ran 116 tests with zero failures. The one skipped cross-volume test passed separately on a temporary APFS volume. The matrix decoded 270 outputs and correctly rejected GIF to MP3 because GIF has no audio track.
