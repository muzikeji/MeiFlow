#!/bin/sh
# Fullscreen -> Mini with the keyboard up: the keyboard stays bound to the
# fullscreen presentation's layer host and never shows in the small window
# (device, 394). The router asks the App to collapse it before the hand-over
# through a shrink-scoped dismissal that needs no externalization session.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
fail() { echo "$1" >&2; exit 1; }
contains() { grep -Fq -- "$2" "$1" || fail "missing in $(basename "$1"): $3"; }
ROUTER="$MF_ROOT/SmallWindow/Service/MFSmallWindowService+Router.inc"
BRIDGE="$MF_ROOT/Runtime/MFInterprocessBridgeCore.m"
CLIENT="$MF_ROOT/Runtime/MFKeyboardClientRuntime.m"
# The request precedes any routing of the shrink, deferred or live.
ROUTE=$(sed -n '/^- (void)routeFullscreenShrinkBundleIdentifier:/,/^}/p' "$ROUTER")
printf '%s\n' "$ROUTE" | grep -Fq 'requestDismissalForBundleIdentifier:bundleIdentifier' || fail 'the shrink route must request the keyboard dismissal'
printf '%s\n' "$ROUTE" | awk '/requestDismissalForBundleIdentifier/{d=NR} /floatingIntentDeferralReason/{r=NR} END{exit !(d && r && d<r)}' || fail 'the dismissal must be requested before the deferral decision'
contains "$BRIDGE" 'MFInterprocessKeyboardDismissalShrinkScope = @"fullscreen-shrink"' 'shrink scope constant'
contains "$BRIDGE" 'if (shrinkScope) [keys addObject:@"scope"];' 'the scope key is allowed only for shrink commands'
contains "$BRIDGE" 'BOOL emptyAllowed = shrinkScope && [key isEqualToString:@"sceneIdentifier"];' 'an empty scene means every window scene'
contains "$BRIDGE" '![candidate[@"bundleIdentifier"] isEqual:clientBundleIdentifier]) return nil;' 'the exact bundle check stays for every command'
contains "$BRIDGE" '+ (void)requestKeyboardDismissalForBundleIdentifier:(NSString *)bundleIdentifier' 'SpringBoard request entry'
contains "$CLIENT" 'if ([notification.userInfo[@"scope"] isEqual:@"fullscreen-shrink"]) {' 'the client handles the shrink scope'
contains "$CLIENT" 'route=dismiss-shrink bundle=%@ scenes=%lu endedWindows=%lu exactTarget=1' 'the client logs the shrink dismissal without content'
contains "$BRIDGE" 'while (candidate == nil && attempts < 5) {' 'the dismissal fetch retries while SpringBoard is busy'
CARRIER="$MF_ROOT/SmallWindow/Presentation/MFKeyboardCarrierController.m"
contains "$CARRIER" 'if ([mountabilityReason isEqualToString:@"host-detached"] &&' 'the carrier recognises a visible keyboard without a host'
contains "$CARRIER" '[MFKeyboardStateBridge requestDismissalForActiveTarget];' 'the carrier collapses the stale keyboard window once'
contains "$CARRIER" 'stage=self-heal-dismiss reason=keyboard-visible-without-host' 'the self-heal is logged'
echo "PASS fullscreen-shrink keyboard: the router collapses the App keyboard before the hand-over through a bundle-exact, session-free dismissal"
