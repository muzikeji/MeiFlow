#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_DISMISSAL="$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationBannerDismissal.m"

fail() {
    echo "FAIL notification banner dismiss: $1" >&2
    exit 1
}

# The banner policy lives in one helper shared by both hook generations
# (1.0.2: iOS 17 request-presenter stage, iOS 16 long-look transition): log the
# stage; not consumed -> the hook forwards to %orig only; consumed -> decline
# the quick-reply expansion, then take the banner away (the only dismissal).
MF_POLICY=$(awk '/^static BOOL MFNotificationBannerConsumeTransition\(/,/^}/' "$MF_TWEAK" | grep -v '^ *//' | tr -d ' \n')
printf '%s' "$MF_POLICY" | grep -q 'MFNotificationBannerLogTransition(destination,(constvoid\*)(intptr_t)stage,(long)trigger,consumed);if(!consumed)returnNO;if(completionBlock!=nil){completionBlock(NO);}\[\[MFNotificationSmallWindowControllersharedController\]dismissConsumedBannerForRequestPresenter:requestPresenterdestination:destination\];returnYES;}' ||
    fail "a consumed pull-down must decline the expansion and then dismiss the banner"
MF_HOOK=$(awk '/%hook SBNotificationBannerDestination/,/%end/' "$MF_TWEAK" | grep -v '^ *//' | tr -d ' \n')
[ "$(printf '%s' "$MF_HOOK" | grep -o 'if(!MFNotificationBannerConsumeTransition(self,[A-Za-z]*,[A-Za-z0-9]*,trigger,completionBlock)){%orig;}' | wc -l | tr -d ' ')" = 2 ] ||
    fail "both hook generations must forward to the system only when the pull-down was not consumed"
[ "$(grep -c 'dismissConsumedBannerForRequestPresenter' "$MF_TWEAK")" = 1 ] ||
    fail "the banner is dismissed from exactly one place"
grep -q 'SmallWindow/Interaction/MFNotificationBannerDismissal.m' "$MF_PROJECT_DIR/Makefile" ||
    fail "Makefile must build the banner dismissal"

# SpringBoard's own dismissal of its presented banner, forced past sticky,
# only for the banner that was pulled down and after the finger lets go.
grep -q '@"_dismissPresentedBannerAnimated:reason:forceIfSticky:"' "$MF_DISMISSAL" &&
    grep -q '\[MFBannerArgumentTypes(destination, dismiss) isEqualToString:@"B,@,B"\]' "$MF_DISMISSAL" ||
    fail "the destination dismissal must be checked against its exact signature"
grep -q 'destination, dismiss, YES, @"MeiFlowPullDown", YES);' "$MF_DISMISSAL" ||
    fail "the pulled banner must be dismissed animated and forced past sticky"
grep -q '(presentedRequest == pulledRequest || \[presentedRequest isEqual:pulledRequest\])' "$MF_DISMISSAL" ||
    fail "only the banner that was pulled down may be dismissed"
grep -q '@"_isPresentedBannerBeingDragged"' "$MF_DISMISSAL" &&
    grep -q 'MFBannerDragWaitMaximumAttempts = 20;' "$MF_DISMISSAL" ||
    fail "a banner still under the finger must be waited for, bounded"

# BannerKit revoke only with the exact signature, then withdraw, as fallbacks
# when the destination dismissal is unavailable; never a notification action.
grep -q '\[managerTypes isEqualToString:@"@,@,Q,B,@,^@"\]' "$MF_DISMISSAL" ||
    fail "the identification revoke must be checked against its exact signature"
grep -q '\[sourceTypes isEqualToString:@"@,@,B,@,^@"\]' "$MF_DISMISSAL" ||
    fail "the request revoke must be checked against its exact signature"
grep -q 'withdrawn = !revoked && MFBannerWithdraw(requestPresenter, destination);' "$MF_DISMISSAL" ||
    fail "withdraw is the fallback when nothing was revoked"
grep -q 'dispatch_async(dispatch_get_main_queue()' "$MF_DISMISSAL" ||
    fail "the banner must leave after the declined expansion returns"
if grep -i -E 'defaultAction|performAction|_executeAction|launch' "$MF_DISMISSAL" | grep -v '^ *//' | grep -q .; then
    fail "dismissing the banner must not run a notification action"
fi
if grep -q -E 'class_copyMethodList|MFBannerIvarNames|MFNotificationBannerDiagnosticCalls' "$MF_DISMISSAL"; then
    fail "the banner route is known: no runtime method / ivar dumps on pull-down"
fi
grep -q 'MFNotificationBannerTransitionLogLimit = 40;' "$MF_DISMISSAL" &&
    grep -q '!MFVerboseLoggingEnabled()) return;' "$MF_DISMISSAL" ||
    fail "banner stage lines are verbose-only and bounded per SpringBoard session"

echo "PASS notification banner dismiss: consumed pull-down declines the quick reply, then the destination dismisses that banner (forced past sticky, after release); revoke / withdraw fallbacks; verbose-only bounded stage lines"
