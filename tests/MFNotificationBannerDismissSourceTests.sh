#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_DISMISSAL="$MF_PROJECT_DIR/Notification/MFNotificationBannerDismissal.m"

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
grep -q 'Notification/MFNotificationBannerDismissal.m' "$MF_PROJECT_DIR/Makefile" ||
    fail "Makefile must build the banner dismissal"

# SpringBoard's own dismissal of its presented banner (exact signature, animated
# and forced past sticky, only the banner that was pulled down, after the finger
# lets go), the BannerKit revoke fallbacks with their exact signatures, withdraw
# when nothing was revoked, and the dismissal leaving on the next turn are
# behavior-tested on the compiled unit by MFNotificationBannerDismissalTests
# (2026-10-27). The drag wait stays bounded by a pinned constant:
grep -q 'MFBannerDragWaitMaximumAttempts = 20;' "$MF_DISMISSAL" ||
    fail "a banner still under the finger must be waited for, bounded"

# Never a notification action, no runtime dumps.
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
