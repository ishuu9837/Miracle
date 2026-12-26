# Miracle 1.8.1 · first size checkpoint

Measured on Apple Silicon with `du -sk` and `stat -f%z`. The original app was mounted from the public DMG. The preview app was measured in its signed staging directory.

| Component | 1.7.5 (221) | 1.8.1 preview (222) |
| --- | ---: | ---: |
| DMG bytes | 293,074,854 | 59,390,506 |
| DMG allocated KB | 286,208 | 58,000 |
| Base app KB | 721,456 | 95,060 |
| Optional Office ZIP bytes | bundled | 218,517,237 |
| Office installed KB | 623,172 without separate licences | 623,548 including licences |

The build checks the base app against 150,000 KB and checks both the disk image byte count and allocated KB. The archive and Office.json descriptor are paired per build. Keep them together. The archive includes LibreOffice 26.2.7 for arm64 and the licence and notice. No 1.8.1 assets have been published.

## Reproduce

1. Run `zsh app-files/Scripts/build-dmg.sh` with the pinned engines available. The last line prints the staging folder.
2. Run `MIRACLE_PACK_TEST="<staging folder>/stage/Miracle.app/Contents/Resources" zsh app-files/Scripts/test.sh` to exercise the local ZIP install, a document export and rejection of corrupt data.
3. In the app, open Optional Downloads and choose the matching ZIP in app-files/output. Check a DOCX export and remove the pack after the job finishes. This UI sequence still needs manual validation.

FFmpeg remains unchanged. No format entries were removed. Without Office, operations using DocumentEngine.office require installation, including rich document layout conversion, presentation rendering, spreadsheet conversion and vector PDF export. Apple Pages remains a separate requirement for native Pages output. The complete 1.7.5 matrix has not been repeated against this preview.

## Largest paths before

```
705M	mount/Miracle.app/Contents
705M	mount/Miracle.app
692M	mount/Miracle.app/Contents/Resources
655M	mount/Miracle.app/Contents/Resources/Engines/arm64
655M	mount/Miracle.app/Contents/Resources/Engines
609M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents
609M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app
429M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Frameworks
174M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Resources
133M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Frameworks/libmergedlo.dylib
 84M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Frameworks/LibreOfficePython.framework/Versions/3.12
 84M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Frameworks/LibreOfficePython.framework/Versions
 84M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Frameworks/LibreOfficePython.framework
 75M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Frameworks/LibreOfficePython.framework/Versions/3.12/lib/python3.12
 75M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Frameworks/LibreOfficePython.framework/Versions/3.12/lib
 53M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Resources/fonts/truetype
 53M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Resources/fonts
 47M	mount/Miracle.app/Contents/Resources/Engines/arm64/ffmpeg
 41M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Resources/config
 36M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Resources/config/soffice.cfg
 34M	mount/Miracle.app/Contents/Resources/TeX
 32M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Frameworks/libicudata.dylib.78
 28M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Resources/config/soffice.cfg/modules
 20M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Frameworks/libswlo.dylib
 20M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Frameworks/libsclo.dylib
 18M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Frameworks/LibreOfficePython.framework/Versions/3.12/lib/python3.12/lib-dynload
 15M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Frameworks/LibreOfficePython.framework/Versions/3.12/lib/python3.12/__pycache__
 13M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Resources/xpdfimport/poppler_data
 13M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Resources/xpdfimport
 13M	mount/Miracle.app/Contents/Resources/Engines/arm64/LibreOffice.app/Contents/Resources/gallery

```

## Largest paths after

```
 93M	Miracle.app/Contents
 93M	Miracle.app
 84M	Miracle.app/Contents/Resources
 47M	Miracle.app/Contents/Resources/Engines/arm64/ffmpeg
 47M	Miracle.app/Contents/Resources/Engines/arm64
 47M	Miracle.app/Contents/Resources/Engines
 34M	Miracle.app/Contents/Resources/TeX
9.4M	Miracle.app/Contents/Resources/TeX/packages-3.zip
9.4M	Miracle.app/Contents/Resources/TeX/packages-2.zip
9.4M	Miracle.app/Contents/Resources/TeX/packages-1.zip
9.1M	Miracle.app/Contents/MacOS/Miracle
9.1M	Miracle.app/Contents/MacOS
2.9M	Miracle.app/Contents/Resources/TeX/swiftlatexxetex.wasm
2.1M	Miracle.app/Contents/Resources/AppIcon.icns
1.7M	Miracle.app/Contents/Resources/TeX/swiftlatexpdftex.wasm
688K	Miracle.app/Contents/Resources/TeX/swiftlatexdvipdfm.wasm
552K	Miracle.app/Contents/Resources/Licenses
472K	Miracle.app/Contents/Resources/Licenses/LibreOffice-LICENSE
184K	Miracle.app/Contents/Resources/OptionProfiles.json
 92K	Miracle.app/Contents/Resources/ToolCatalog.json
 92K	Miracle.app/Contents/Resources/TeX/swiftlatexxetex.js
 88K	Miracle.app/Contents/Resources/TeX/swiftlatexpdftex.js
 76K	Miracle.app/Contents/Resources/TeX/swiftlatexdvipdfm.js
 68K	Miracle.app/Contents/Resources/BrandLogo.png
 36K	Miracle.app/Contents/Resources/TeX/LICENSE
 36K	Miracle.app/Contents/Resources/Licenses/FFmpeg-COPYING.GPLv3
 20K	Miracle.app/Contents/Resources/Licenses/FFmpeg-COPYING.GPLv2
 12K	Miracle.app/Contents/_CodeSignature/CodeResources
 12K	Miracle.app/Contents/_CodeSignature
8.0K	Miracle.app/Contents/Resources/ContextActions.json
```

## M1 media checkpoint

The slim build measured 43,256,128 bytes for the DMG and 58,560 KB for the staged app before first-run typography was added. FFmpeg is now built from pinned archives with the enabled codec, format and filter list in Scripts/build-media.sh. Its executable is about 12 MB. The arm64 image excludes unused Intel assets and debug symbols. The existing ImageIO, PDFKit and AVFoundation paths remain in place. Neither worker starts at launch. MediaEngine tries VideoToolbox for H.264, then uses libx264 on failure. Unsupported container/codec combinations outside the test set may still fail.

The Office ZIP is tied to the exact app build by its SHA-256. Publish the matching ZIP under v1.8.1 alongside the final DMG. A fresh rebuild can change the hash. Before release use Install ZIP for local testing. Resume uses complete HTTP ranges only. The range response was tested with a URLProtocol fixture. GitHub delivery cannot be checked until the asset exists.

The M1 test run passed 104 tests with one cross-volume test skipped. All 270 applicable matrix outputs decoded. GIF to MP3 has no audio source. The matrix used the development Office tree. testInstallBuiltOfficePack separately exercised the packaged worker.

## 1.8.1 build 222 with M2 screens

| Local artifact | Measured size |
|---|---:|
| Apple Silicon disk image | 43,599,737 bytes |
| Staged Miracle.app (du -sk) | 60,120 KB |
| Optional Office ZIP | 218,517,237 bytes |
| Office installed (manifest) | 623,548 KB |

The base image and app both pass the 150 MB limit. The staged app includes Manrope, Doto and their licences. A first-run launch from staging with a temporary home showed no child process in 60 samples over about five seconds. This sampling check cannot rule out very short-lived tasks.

Build-specific SHA-256 values

- DMG `e4355105d57b9261b3013037ec5d1d412db3380d1dbc3c7c60a46505d9caf1c8`
- Office ZIP `246dbbce0f8cd4e56f565d0d53677ebfd55a808a6bc9ee7406118d312d0ce34f`

## Miracle 2.0 preview (223)

Apple Silicon staged app measured 60,520 KiB with `du -sk`. The DMG is 43,697,195 bytes. The optional Office engine remains a separate 218,517,237-byte ZIP. Its revision 222 identifies the compatible engine payload independently of the app build.
