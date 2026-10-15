#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_CONTROLLER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationSmallWindowController.m"

fail() {
    echo "FAIL notification banner withdraw: $1" >&2
    exit 1
}

# The banner hook: not consumed -> %orig only; consumed -> decline, then withdraw.
MF_HOOK=$(awk '/%hook SBNotificationBannerDestination/,/%end/' "$MF_TWEAK" | tr -d ' \n')
printf '%s' "$MF_HOOK" | grep -q 'if(!consumed){%orig;return;}if(completionBlock!=nil){completionBlock(NO);}\[\[MFNotificationSmallWindowControllersharedController\]withdrawConsumedBannerForRequestPresenter:requestPresenterdestination:self\];}' ||
    fail "a consumed pull-down must decline the transition and then withdraw the banner"
[ "$(grep -c 'withdrawConsumedBannerForRequestPresenter' "$MF_TWEAK")" = 1 ] ||
    fail "the banner is withdrawn from exactly one place"

# Withdraw only through the destination's own withdraw, on the next turn,
# with no notification action or default-action selector.
MF_METHOD=$(awk '/^- \(void\)withdrawConsumedBannerForRequestPresenter/,/^}/' "$MF_CONTROLLER")
printf '%s' "$MF_METHOD" | grep -q 'NSSelectorFromString(@"withdrawNotificationRequest:")' ||
    fail "the banner must leave through withdrawNotificationRequest:"
printf '%s' "$MF_METHOD" | grep -q 'dispatch_async(dispatch_get_main_queue()' ||
    fail "the withdraw must run after the declined transition returns"
printf '%s' "$MF_METHOD" | grep -q 'method_getNumberOfArguments(method) == 3' ||
    fail "the withdraw selector must be checked before it is called"
if printf '%s' "$MF_METHOD" | grep -q -i -E 'defaultAction|performAction|_executeAction|launch'; then
    fail "withdrawing the banner must not run a notification action"
fi

echo "PASS notification banner withdraw: consumed pull-down declines the expansion, then the banner destination withdraws the request on the next turn"
