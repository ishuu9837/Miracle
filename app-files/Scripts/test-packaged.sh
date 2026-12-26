#!/bin/bash
# Exercise the production ProcessRunner with the packaged arm64 engines.
source "$(dirname "$0")/test-workspace.sh"
mode=${1:-workers}
case "$mode" in
recovery)
    checked_suite 2 --filter 'BatchCommitTests[./]test(InterruptedCommitRecovery|RecoveryPreservesReplacedOutput)$'
    exit 0 ;;
workers|containment|matrix) ;;
*) echo "Usage: bash Scripts/test-packaged.sh [workers|containment|matrix|recovery]" >&2; exit 64 ;;
esac

if [[ "$mode" != containment ]]; then
    engines="${MIRACLE_APP:-/Applications/Miracle.app}/Contents/Resources/Engines"
    [[ "$engines" == /* && -x "$engines/arm64/ffmpeg" && -x "$engines/arm64/LibreOffice.app/Contents/MacOS/soffice" ]] ||
        { echo "INFRASTRUCTURE — missing packaged arm64 engines at $engines" >&2; exit 78; }
    cp -R "$engines" app-files/Resources/
fi
# A failed sandbox launch cannot count as either containment or conversion.
checked_suite 1 --filter 'EngineIntegrationTests[./]testWorkerWriteBoundary$'
case "$mode" in
workers)
    workers='ExternalProcessCancellation|LegacyAudioAndVideoInputOnlyFormats|MediaAudioFormatsDecodeBackToWAV|MediaVideoContainersAndAudioExtraction|OfficeDocumentsSpreadsheetsAndPDFExport|PDFPresentationImportWithTrimmedEngine|WebPAndAVIFActualDecoding'
    checked_suite 7 --skip-build --filter "EngineIntegrationTests[./]test($workers)$" ;;
matrix)
    checked_suite 1 --skip-build --filter 'HEICProbeTests[./]testMatrixHEICFixture$'
    export MIRACLE_FULL_MATRIX_REPORT="$work/tmp/matrix.csv"
    show_report() {
        if [[ -f "$MIRACLE_FULL_MATRIX_REPORT" ]]; then cat "$MIRACLE_FULL_MATRIX_REPORT"; fi
        cleanup_workspace
    }
    trap show_report EXIT
    checked_suite 1 --skip-build --filter 'ConversionMatrixTests[./]testFullRequestedMatrix$'
    [[ -s "$MIRACLE_FULL_MATRIX_REPORT" ]] || exit 1 ;;
esac
