#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PIPELINE="$MF_PROJECT_DIR/QuickReply/MFQuickReplyActivationPipeline.inc"
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/MFGlobalDockActivationCoordinator.m"
MF_COORDINATOR_HEADER="$MF_PROJECT_DIR/QuickReply/MFGlobalDockActivationCoordinator.h"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_HOOK_COORDINATOR="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyHookCoordinator.m"
MF_ADAPTER="$MF_PROJECT_DIR/QuickReply/MFDouyinQuickReplyAdapter.inc"
MF_WECHAT="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"

fail() {
    echo "MFQQDirectNativeRouteReturn223 source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq "$2" "$1" || fail "$3"
}

reject() {
    if grep -Fq "$2" "$1"; then fail "$3"; fi
}

require "$MF_PIPELINE" \
    'prepareNativeRouteContextForSurface:' \
    'QQ still lacks non-mutating native-route preparation'
reject "$MF_PIPELINE" \
    '[globalCoordinator prepareNavigationSurface:navigation' \
    'QQ still preselects the message tab before invoking its provider'
require "$MF_COORDINATOR_HEADER" \
    'prepareNativeRouteContextForSurface:' \
    'the non-mutating QQ preparation boundary is not public'
require "$MF_COORDINATOR" \
    'MFGlobalDockNativeRoutePreparationMake' \
    'the coordinator does not consume the tested preparation policy'
require "$MF_COORDINATOR" \
    'event=native-route-context-prepared' \
    'the non-mutating preparation result is not observable'
require "$MF_HOOK_COORDINATOR" 'MFObservedViewWillAppearHook' \
    'QQ has no pre-render return observation'
require "$MF_HOOK_COORDINATOR" '@selector(viewWillAppear:)' \
    'the pre-render return observation is not installed'
require "$MF_RUNTIME" 'restoreOriginIfNavigationWillRevealRoot:' \
    'QQ does not attempt to restore its origin before list display'
require "$MF_COORDINATOR" 'MFGlobalDockReturnRestoreAdmitted' \
    'the coordinator does not consume the tested return policy'
require "$MF_ADAPTER" 'restoreOriginIfNavigationReturnedToRoot:' \
    'the existing viewDidAppear fallback was removed'

require "$MF_PIPELINE" 'provider=commonutil-c2c' \
    'the validated C2C provider was removed'
require "$MF_PIPELINE" 'provider=groupremote-group' \
    'the validated group provider was removed'
reject "$MF_PIPELINE" 'popToRootViewControllerAnimated:' \
    'QQ reintroduced manual root reset'
reject "$MF_PIPELINE" 'setViewControllers:' \
    'QQ reintroduced manual stack construction'
require "$MF_WECHAT" '[globalCoordinator prepareNavigationSurface:' \
    'the QQ-only change accidentally removed WeChat surface preparation'

echo 'MFQQDirectNativeRouteReturn223 source tests passed'
