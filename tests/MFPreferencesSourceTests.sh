#!/bin/sh
# Audit D18 (2026-10-22): on the SpringBoard side CFPreferences is touched by
# Runtime/MFPreferences alone and com.xcode.meiflow/preferences.changed is
# observed there once; the small-window service, the barrage cache and the App
# client flags observe MFPreferencesDidChangeNotification. Audit D2: the
# environment lives in SmallWindow/System as three units and no SmallWindow
# layer below Service imports Service/ for it any more.
# Out of scope, by design: MFVerboseLogging.h (header-only, every process),
# MFFactoryReset / MFLandscapeHorizontalReset.h (the reset protocol between
# the settings App and SpringBoard), QuickReply's pseudonym preferences and
# retired data (App-process domains), and the settings App itself.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
fail() { echo "MFPreferencesSourceTests failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
for f in SmallWindow/System/MFSmallWindowPreferences.m SmallWindow/Interaction/MFSmallWindowAppCatalog.m \
         Barrage/MFBarragePreferences.m Runtime/MFAppClientFlags.m SmallWindow/Service/MFSmallWindowService.m \
         SmallWindow/Service/MFSmallWindowService+Reporting.inc; do
    ! grep -q 'CFPreferencesCopy\|CFPreferencesSet\|CFPreferencesAppSynchronize' "$MF_PROJECT_DIR/$f" || fail "$f still calls CFPreferences directly"
done
direct=$(grep -rl 'CFPreferencesCopyAppValue\|CFPreferencesCopyMultiple\|CFPreferencesSetAppValue\|CFPreferencesSetMultiple' \
    "$MF_PROJECT_DIR/SmallWindow" "$MF_PROJECT_DIR/Barrage" "$MF_PROJECT_DIR/Runtime" 2>/dev/null | sed "s|$MF_PROJECT_DIR/||" | sort | tr '\n' ' ')
[ "$direct" = "Runtime/MFFactoryReset.m Runtime/MFLandscapeHorizontalReset.h Runtime/MFPreferences.m Runtime/MFVerboseLogging.h " ] ||
    fail "unexpected direct CFPreferences readers: $direct"
observers=$(grep -rl 'CFNotificationCenterAddObserver' "$MF_PROJECT_DIR/SmallWindow" "$MF_PROJECT_DIR/Barrage" "$MF_PROJECT_DIR/Runtime" 2>/dev/null | xargs grep -l 'PREFERENCES_CHANGED_NOTIFICATION\|preferences.changed' | sed "s|$MF_PROJECT_DIR/||" | sort | tr '\n' ' ')
[ "$observers" = "Runtime/MFPreferences.m Runtime/MFVerboseLogging.h " ] ||
    fail "the change notice is observed (Darwin) outside the shared unit: $observers"
MF_PREFS="$MF_PROJECT_DIR/Runtime/MFPreferences.m"
[ "$(grep -c 'CFNotificationCenterAddObserver(' "$MF_PREFS")" -eq 1 ] || fail 'the shared unit must observe exactly once'
require "$MF_PREFS" 'postNotificationName:MFPreferencesDidChangeNotification' 'the change is not re-posted'
require "$MF_PREFS" 'dispatch_async(dispatch_get_main_queue()' 'the re-post is not on the main thread'
for f in SmallWindow/Service/MFSmallWindowComposition.m Barrage/MFBarragePreferences.m Runtime/MFAppClientFlags.m; do
    require "$MF_PROJECT_DIR/$f" 'MFPreferencesDidChangeNotification' "$f does not observe the shared change notice"
    require "$MF_PROJECT_DIR/$f" 'MFPreferencesStartObservingChanges()' "$f does not start the shared observer"
done
# D2: three units, an umbrella for the old name, nothing left in Service/
for f in MFSmallWindowSystemAdaptation MFSmallWindowOverlayState MFSmallWindowPreferences; do
    [ -f "$MF_PROJECT_DIR/SmallWindow/System/$f.h" ] && [ -f "$MF_PROJECT_DIR/SmallWindow/System/$f.m" ] || fail "SmallWindow/System/$f is missing"
    require "$MF_PROJECT_DIR/Makefile" "SmallWindow/System/$f.m" "$f is not built"
done
[ ! -f "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowEnvironment.h" ] || fail 'the old environment header is still in Service/'
! grep -rq 'CFPreferences\|MFSystemAppSwitcher\|MFOpenApplicationWithSystemWorkspace' "$MF_PROJECT_DIR/SmallWindow/System/MFSmallWindowPreferences.m" || fail 'the preferences unit carries more than preferences'
! grep -q 'MFSmallWindowPreference\|CFPreferences' "$MF_PROJECT_DIR/SmallWindow/System/MFSmallWindowSystemAdaptation.m" || fail 'the system adaptation unit reads preferences'
! grep -q 'MFSmallWindowPreference\|CFPreferences' "$MF_PROJECT_DIR/SmallWindow/System/MFSmallWindowOverlayState.m" || fail 'the overlay unit reads preferences'
below=$(grep -rl '#import "MFSmallWindowService.h"\|#import "../Service/' "$MF_PROJECT_DIR/SmallWindow/Scene" "$MF_PROJECT_DIR/SmallWindow/Presentation" "$MF_PROJECT_DIR/SmallWindow/Core" "$MF_PROJECT_DIR/SmallWindow/Interaction" 2>/dev/null | sed "s|$MF_PROJECT_DIR/||" | sort | tr '\n' ' ')
[ "$below" = "SmallWindow/Interaction/MFNotificationSmallWindowController.m " ] || fail "layers below Service import Service/: $below"
echo 'MFPreferencesSourceTests passed'
