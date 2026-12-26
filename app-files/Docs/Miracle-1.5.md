# Miracle 1.5 native preview

Open Miracle.xcodeproj, choose the Miracle scheme and My Mac, then run. The app lives in the menu bar. Use Settings → Preset Studio to edit a layout, test its target feedback with the sample chip, and save. Each layout has its own style in Application Support/Miracle/presets.json.

## Build

Apple Silicon, Swift 6, macOS 13 deployment target. The preview was built with Xcode 27.2. Run `swift test -Xswiftc -warnings-as-errors` to run the tests. Use `zsh Scripts/build-dmg.sh` for an ad-hoc signed local image. Use `python3 Scripts/generate_xcode_project.py` after adding Swift files. Apple frameworks, system SQLite and system libarchive supply the native components. No external converter executable is included.

## Implementation

- Core/Capability/ContextActionEngine.swift loads Resources/ContextActions.json. Explicit extension mappings resolve ambiguous types such as GIF. UTType conformance handles additional inputs. PDF Merge takes priority on batches. The Convert submenu retains native routes from CapabilityRegistry.
- Core/Windowing contains the shared floating panel, glass treatment and screen-coordinate notch geometry. Core/Gesture/GestureEngine.swift observes events without a sampling timer. Core/Wheel and Features/Presets share the same hit testing and item routing with Preset Studio.
- Features/Settings/PresetStudio.swift uses the same layouts with a simulated file. The sample cannot invoke a real job. Persistence/PresetStore.swift validates geometry and writes compact JSON atomically.
- Core/Jobs/JobQueue.swift stages outputs sequentially, removes the job directory on success, cancellation or failure, and uses the existing journaled publication path. Engines/NativeTools.swift, DataTools.swift and Media/MediaTools.swift contain the new actions.

## Preview limitations

Use copies for evaluation. The shortcuts are event monitors, so existing macOS shortcuts can also fire. Input monitoring and Finder automation permissions can affect global shortcuts. The system file picker, privacy prompts and other system-owned dialogs use standard macOS chrome.

The matrix represents the desired toolset. MP3 and WebP output are omitted. MKV, WebM, OGG and other media inputs depend on available system decoders. GIF export accepts videos up to 30 seconds. Animated image edits use frame one. HEIC availability is probed locally. Background removal requires macOS 14 and PDF compression requires 13.4. Data formatting is structural for JSON, XML and delimited tables. Other source files receive line-ending normalization only. Minification is restricted to supported structured formats. YAML output uses YAML 1.2 flow syntax. Encryption and data utilities are bounded to 64 MiB. Browse and Inspect produce text reports. Extract inherits the document archive reader limits of 64 MiB per entry and 256 MiB total. Batch Rename creates numbered copies. See Docs/INSTALL.txt for installation.

## Previous preview verification (2.1 only)

The local arm64 Release build enabled complete Swift concurrency checking and treated Swift warnings as errors. No Swift compiler warnings occurred. Xcode separately reported that it skipped optional App Intents metadata extraction. The native suite had 62 passes, 2 skips and 0 failures. The cross-volume test requires a second volume. The standalone HEIC probe found no usable video encoder. These tests do not establish every format combination.

The disk image passed hdiutil verification, round-trip decompression and a catalog comparison against the signed staging tree. The app contained one executable and occupied 4,232 KiB on disk. Its signature is ad hoc. It has no Apple notarization.

Before distribution, mount and launch on a real Mac, verify all Finder drag and keyboard paths, test the notch on multiple displays, check haptics, and measure idle CPU below 0.5% and Energy Impact at 0.0–0.2 in Activity Monitor. These checks remain open. The build environment could not attach a disk image.
