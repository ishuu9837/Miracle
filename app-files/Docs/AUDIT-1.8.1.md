# Miracle 1.8.1 · macOS inventory

Baseline v1.7.5, build 221. Local preview build 222. See [size measurements](SIZE.md). This is the M1 and M2 checkpoint. Partial means an implementation exists but the requested behaviour or verification is incomplete. Not done means there is no confirmed implementation meeting the requirement.

| # | Status | Evidence and remaining work |
|---|---|---|
|1|Done|Staged app has FFmpeg only under Engines. testInstallBuiltOfficePack installs the separate Office ZIP and converts text, DOCX, PPTX and XLSX to PDF.|
|2|Done|Slim FFmpeg, 270 applicable conversions decoded in testConversionMatrix16. GIF has no audio to extract.|
|3|Partial|Native ImageIO, AVFoundation and PDFKit paths retained. testNativePCM and testMultipagePDFExports cover examples. No exhaustive quality comparison.|
|4|Partial|Optional Downloads shows sizes and supports local ZIP install, pause and removal. testPackResumesAtSavedOffset checks a simulated range request. Live asset pending.|
|5|Partial|Office.json pins version and SHA-256. TLS, signature and licence checks implemented. testRejectsDamagedOfficeArchive checks cleanup. Live transfer pending.|
|6|Done|Both staged H.264 encoders produced decodable samples. testVideoEncoderFallback forces unavailable hardware.|
|7|Done|Both base size limits enforced. See SIZE.md.|
|8|Done|No child process observed during the staged first-run sample.|
|9|Partial|Slide control, Return and accessibility actions implemented. testEntranceReturnKey enters and skips with simulated Return events. Physical drag still needs verification.|
|10|Partial|Welcome screen renders and uses intro181 after completion. Check relaunch with saved preferences.|
|11|Partial|Skip now calls the onboarding completion action. Test setup with and without downloads on a fresh Mac.|
|12|Partial|Home tiles follow the HTML grid. Full catalog has 608 registered tools. testCatalog checks registration, not every workflow. Scan to PDF and live screen text capture have no dedicated tiles.|
|13|Done|testCountsFollowSearchAndFavorites checks filtering.|
|14|Partial|Stored in library.pins. Check relaunch after adding and removing a favorite.|
|15|Partial|Five deduplicated IDs stored in recents. Check ordering after six launches and reopening a tool.|
|16|Partial|Card and menu drop handlers implemented. Multi-file pasteboard decoding and suggestions for eight file types tested. Physical Finder drags pending.|
|17|Partial|testSetupAndPreferences renders five panels. Login, feedback and hidden-icon reopening need system checks. Trash is limited to single supported image conversions. testReplacementRejectsCorruptOutput confirms that invalid output preserves the source.|
|18|Partial|Order and hidden titles persist for ten families. Check pointer selection with custom order.|
|19|Partial|Compatibility displays Office, Pages and media status. Verify after a live download.|
|20|Partial|Folder choices persist. Mixed batches currently use the first input family.|
|21|Done|testWheelPersistenceAndFileDrops checks assignment, duplicate refusal and persistence.|
|22|Partial|NSServices provider receives multiple file URLs. Finder registration and invocation need a normal installed session.|
|23|Partial|JobQueue handles multiple inputs. Mixed folders need tests.|
|24|Partial|JobQueue reports aggregate progress. Individual file progress pending.|
|25|Done|testCancellationDuringStaging, testCancellationDuringCommit and testMidBatchCancellationRemovesPublishedFiles.|
|26|Partial|AppModel.retry reuses last inputs. Failed-only retry pending.|
|27|Partial|testStudioRoundTrip exercises saved layouts. Conversion preset lifecycle pending.|
|28|Partial|testConversionKeepsOriginalAndAvoidsCollisions. Template editor pending.|
|29|Not done|Unreachable size warning unverified.|
|30|Partial|testCommandEditors175 checks crop ratios and testImagePipelineAndMetadata checks resizing. Rotation needs a dedicated output test.|
|31|Partial|Image export offers stripping. GPS fixture and negative assertions pending.|
|32|Partial|PDFExportEngine uses Vision. Verify searchable PDF output.|
|33|Partial|testPDFRoundTripAndSplit and testPagePlanPDFs. Visual page reorder verification pending.|
|34|Partial|PDF tools exist. Verify compression savings and extracted page content.|
|35|Partial|testDocumentProtectionAndRotation verifies protection and password unlock. Verify saved unlocked copy.|
|36|Partial|1.7.5 conversion matrix includes GIF. Preview trim fidelity pending.|
|37|Partial|Audio extraction covered by 1.7.5 matrix. Loudness verification pending.|
|38|Not done|No verified watched folder loop prevention.|
|39|Partial|HistoryView supports clearing. Show in Finder needs a file reference.|
|40|Not done|Trash restoration flow pending.|
|41|Partial|DocumentEngine explains missing Office. Audit other failures.|
|42|Partial|Office installer checks capacity. Conversion and network preflight pending.|
|43|Not done|Opt-out release notifier pending.|
|44|Partial|WheelView respects Reduce Transparency. Keyboard, motion and VoiceOver audit pending.|

The supplied icon remains in use. The template icon test checks 18 pt and both resolutions. The site artwork audit is pending. The HTML is a visual reference only. Windows sources are unchanged. Shared colours, catalogue navigation and keyboard flow can be adapted, while Finder services, Apple Pages and Vision depend on macOS. Windows builds have not been tested at this checkpoint.

## Build 222 verification

The final full run had 107 passes, one cross-volume skip and no failures. The cross-volume case passed separately on a temporary APFS image. Three subsequent focused tests passed for keyboard onboarding, file suggestions and format order, and preservation of originals after corrupt output. The 270 decoded output checks are part of the conversion matrix test. GIF to MP3 was blocked because the source has no audio.

Before distribution, install the DMG in Applications and check these system interactions on a clean macOS account.

1. Slide to enter, skip, close and reopen. Confirm the welcome screen stays closed.
2. Drop two PDFs on the menu icon, then use the Finder service on the same selection. Confirm both files reach Merge PDF in order.
3. Drag a JPG, tap the assigned conversion key and release the key before dropping. Check custom order, output folder and feedback.
4. Hide the menu icon, reopen Miracle and restore the icon from Settings. Verify login behavior after signing in again.
5. Install the matching Office ZIP, convert a presentation, remove the pack and confirm Compatibility updates. After publication, repeat over HTTPS with a pause and resume.
