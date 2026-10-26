#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_POLICY="$MF_PROJECT_DIR/QuickReply/App/MFGlobalDockActivationPolicy.c"
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/App/MFGlobalDockActivationCoordinator.m"
MF_PIPELINE="$MF_PROJECT_DIR/QuickReply/App/MFQuickReplyActivationPipeline.inc"

fail() {
    echo "MFQQOffTabNativeSurface224 source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq "$2" "$1" || fail "$3"
}

require "$MF_POLICY" 'MFGlobalDockNativeRouteSurfaceContractReady' \
    'the off-tab surface decision is not implemented by the tested policy'
require "$MF_COORDINATOR" 'MFGlobalDockNativeRouteSurfaceContractReady' \
    'the UIKit coordinator bypasses the tested off-tab surface policy'
require "$MF_COORDINATOR" 'navigationWindowPresent=%d' \
    'the failed target-navigation attachment boundary is not observable'
require "$MF_COORDINATOR" 'navigationWindowMatches=%d' \
    'the target-navigation window relation is not observable'
require "$MF_COORDINATOR" 'tabWindowMatches=%d' \
    'the foreground tab window relation is not observable'
require "$MF_COORDINATOR" 'rootContainsTab=%d' \
    'the root containment relation is not observable'
require "$MF_PIPELINE" 'tabBarController.viewIfLoaded.window' \
    'QQ foreground admission still depends only on the hidden target navigation'
require "$MF_PIPELINE" 'prepareNativeRouteContextForSurface:' \
    'QQ lost the non-mutating native route boundary'
echo 'MFQQOffTabNativeSurface224 source tests passed'
