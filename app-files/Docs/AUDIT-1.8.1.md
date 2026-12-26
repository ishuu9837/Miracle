# Miracle 1.8.1 · macOS inventory

Baseline v1.7.5, build 221. Local preview build 222. See [size measurements](SIZE.md). This is the first milestone checkpoint. Partial means an implementation exists but the requested behaviour or verification is incomplete. Not done means there is no confirmed implementation meeting the requirement.

| # | Status | Evidence and remaining work |
|---|---|---|
|1|Done|Staged app has FFmpeg only under Engines. testInstallBuiltOfficePack installs the separate Office ZIP and converts text to PDF.|
|2|Not done|Full arm64 FFmpeg retained to preserve codecs.|
|3|Partial|ImageEngine, PDFEngine and media tools use native APIs. Quality comparison pending.|
|4|Partial|Optional Downloads shows sizes and supports local install and removal. HTTPS download and resume pending.|
|5|Partial|Office.json pins the version and SHA-256. Installer checks signature and licence presence. testRejectsDamagedOfficeArchive checks cleanup. Network transport pending.|
|6|Not done|Hardware selection and fallback require tests.|
|7|Partial|See SIZE.md. Office split and arm64 checks implemented. No custom FFmpeg strip pass.|
|8|Partial|ProcessRunner launches on demand. First-launch process trace pending.|
|9|Not done|No slide-to-enter flow.|
|10|Partial|MiracleApp and LibraryWindow share the intro175 preference. Check migration on upgrade.|
|11|Partial|OptionalDownloads can be skipped. No online pack catalogue.|
|12|Partial|ToolCard and testCatalog exist. End-to-end Run coverage for every entry pending.|
|13|Done|LibraryWindow filters the query on change. testCountsFollowSearchAndFavorites checks results.|
|14|Partial|LibraryWindow stores pins. Relaunch test pending.|
|15|Partial|Home displays four recent tools. Target is five.|
|16|Not done|Card and menu bar drop paths need end-to-end verification.|
|17|Partial|SettingsView and BackgroundSettings include preferences and login controls. Five-tab redesign pending.|
|18|Not done|Current Formats tab lists supported types. Reordering and hiding pending.|
|19|Partial|Pack status in Optional Downloads. Compatibility tab pending.|
|20|Not done|Per-category output folder mapping unverified.|
|21|Partial|Preset controls exist. Conflict coverage pending.|
|22|Not done|Multi-file Finder contextual action unverified.|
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

The supplied icon remains in use. The template menu bar artwork, site artwork audit and new onboarding are pending. The HTML is a visual reference only. Windows sources are unchanged. Shared colours, catalogue navigation and keyboard flow can be adapted, while Finder services, Apple Pages and Vision depend on macOS. Windows builds have not been tested at this checkpoint.
