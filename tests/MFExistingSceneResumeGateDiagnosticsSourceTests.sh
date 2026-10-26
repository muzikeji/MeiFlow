#!/bin/sh
# 456 (B32): the direct existing-scene route's gate reports every condition
# into the open-owner classification, so an App that is pushed to the
# cross-aspect bootstrap (visible fullscreen launch and rotation) can be
# explained from the session history instead of guessed.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFExistingSceneSessionProvider.m"
MF_PROVIDER_H="$MF_PROJECT_DIR/SmallWindow/Scene/MFExistingSceneSessionProvider.h"
MF_PIPELINE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc"
fail() { echo "existing-scene resume gate diagnostics source test failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
require "$MF_PROVIDER_H" 'resumeGateDiagnosticsForScene:(id)scene handle:(id)handle clientProcess:(id)process;' 'the provider does not expose the gate diagnostics'
for key in identifierMatchesHandle handleSceneMatches clientProcessMatches managerSceneMatches legacy processRunning notForeground geometryValid updateTransactionClassPresent canResume frameReadable orientationReadable resolverPresent displayPresent; do
    require "$MF_PROVIDER" "@\"$key\":" "the gate diagnostics miss $key"
done
require "$MF_PIPELINE" 'resolutionDetails[@"existingSceneResumeGate"] = gate;' 'the open-owner classification does not record the gate diagnostics'
require "$MF_PIPELINE" 'existing-scene-resume-gate-v456' 'a rejected gate is not logged with its failed conditions'
echo 'existing-scene resume gate diagnostics source tests passed'
