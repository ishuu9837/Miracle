#!/bin/bash
# Explicit in-process cases only. No engines copied, no worker or crash subprocess.
source "$(dirname "$0")/test-workspace.sh"
case "${1:-suite}" in
suite)
    engine='RequestedFormatMatrixAndInputOnlyTypes|CatalogHas230CanonicalOrderedPairs|SubtitleRoundTripAndInvalidTimestamps|ArchiveRepackingAndUnsafePaths|RARDecode|WorkerErrorClassification|EPUBSpineOrderAndTextRoundTrip|RTFAndTextClippingInput'
    checked_suite 47 --filter "(MiracleTests|InteractionTests|BatchCommitTests)[./]test|EngineIntegrationTests[./]test($engine)$" \
        --skip 'test(CrossVolumePublication|InterruptedCommitRecovery|RecoveryPreservesReplacedOutput)$'
    ;;
heic) checked_suite 1 --filter 'HEICProbeTests[./]testMatrixHEICFixture$' ;;
*) echo "Usage: bash Scripts/test-native.sh [suite|heic]" >&2; exit 64 ;;
esac
