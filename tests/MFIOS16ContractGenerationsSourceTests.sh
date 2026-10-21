#!/bin/sh
# 1.0.2 (iOS 16.0.2 adaptation, compat/20A380/diff-from-21B91.md): the ten
# private contracts that differ between 21B91 and 20A380 are carried as two
# selector generations chosen at runtime, iOS 17-only UIKit calls stay behind
# availability guards with an iOS 16 route beside them, the version gate is a
# range, the package deploys to iOS 16.0 and depends on firmware 16.0 to 17.x.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_BANNER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationBannerDismissal.m"
MF_SUPPORT="$MF_PROJECT_DIR/Runtime/MFRuntimeSupport.m"
MF_CONTROL="$MF_PROJECT_DIR/control"
fail() { echo "iOS 16 contract generations source test failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
count() { grep -Fc -- "$2" "$1" || true; }
# Scene view controller geometry: iOS 17 dual-canvas setter, iOS 16 single-orientation setter.
require "$MF_PROVIDER" '@"setContentReferenceSize:withContentOrientation:andContainerOrientation:"' 'the iOS 17 geometry setter is gone'
require "$MF_PROVIDER" '@"setContentReferenceSize:withInterfaceOrientation:"' 'the iOS 16 geometry setter is not carried'
require "$MF_PROVIDER" '@"v40@0:8{CGSize=dd}16q32"' 'the iOS 16 geometry setter is not type-checked'
require "$MF_PROVIDER" 'singleOrientationGeometry' 'the geometry generation is not recorded'
require "$MF_PROVIDER" '@"newSceneViewWithReferenceSize:orientation:hostRequester:"' 'the iOS 16 scene-view factory is not inventoried'
# Banner: iOS 17 request-presenter stage hook, iOS 16 long-look transition hook.
require "$MF_TWEAK" 'shouldTransitionToStage:(NSInteger)stage' 'the iOS 17 banner hook is gone'
require "$MF_TWEAK" 'shouldFinishLongLookTransitionForTrigger:(NSInteger)trigger' 'the iOS 16 banner hook is not carried'
require "$MF_BANNER" '@"_requestFromPresentable:"' 'the iOS 17 presented-request route is gone'
require "$MF_BANNER" 'MFBannerReadObject(presented, @"notificationRequest")' 'the iOS 16 presented-request route (the view controller carries the request) is missing'
# Settings icon (Preferences): iOS 17 trait registration kept under an
# availability guard, iOS 16 served by the cell's own trait callback hook.
MF_SETTINGS_ICON="$MF_PROJECT_DIR/Runtime/MFSettingsIconHooks.inc"
require "$MF_SETTINGS_ICON" 'if (@available(iOS 17.0, *))' 'the iOS 17 trait registration is not availability-guarded (deploying to 16.0 fails the build)'
require "$MF_SETTINGS_ICON" 'registerForTraitChanges:' 'the iOS 17 trait registration is gone'
sed -n '/^%group MFSettingsIconHooks$/,/^%end$/p' "$MF_TWEAK" | grep -Fq -- '- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection' \
    || fail 'the iOS 16 settings-icon route (PSTableCell traitCollectionDidChange: hook) is not carried'
# Cold-open scene settings (1.0.2-002, found on device): the host reference
# angle pair is an iOS 17 generation; the provider's geometry error says which
# read-back check failed instead of one opaque sentence.
MF_COLD="$MF_PROJECT_DIR/SmallWindow/Scene/MFColdSceneOrientation.m"
require "$MF_COLD" '@"hostReferenceAngleContract"' 'the cold seed does not record which host-reference-angle generation it wrote'
require "$MF_COLD" '@"ios16-interface-orientation-only"' 'the cold seed has no iOS 16 generation without the host reference angle pair'
require "$MF_PROVIDER" '@"The mutable Scene settings did not retain the verified display geometry."' 'the geometry read-back error is gone'
require "$MF_PROVIDER" '@"nativeColdSeedAccepted": @(nativeColdSeedAccepted)' 'the geometry read-back error does not say whether the cold seed was accepted'
require "$MF_PROVIDER" '@"nativeColdOrientationSeed": nativeColdSeedDetails ?: @{}' 'the cold seed details are not carried'
require "$MF_PROVIDER" '@"failureContext": error.userInfo[MFSceneSessionFailureContextErrorKey] ?: @{}' 'the chain-failed event drops the error context, so the device record cannot say which check failed'
# Scene identity and existing-scene settings (1.0.2-003, probe v4 on device):
# FBScene has isLegacy but not _isLegacy on 20A380; the scene settings have
# no host reference angle pair but do have setBackgrounded:.
MF_PROBE="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneSessionRuntimeProbe.m"
MF_EXISTING="$MF_PROJECT_DIR/SmallWindow/Scene/MFExistingSceneSessionProvider.m"
require "$MF_PROBE" 'BOOL MFSceneSessionSceneIsLegacy(' 'the legacy-scene flag has no shared generation reader'
require "$MF_PROBE" '@"_isLegacy"' 'the iOS 17 legacy flag is gone from the reader'
require "$MF_PROBE" '@"isLegacy"' 'the iOS 16 legacy flag (isLegacy) is not read'
[ "$(grep -c 'MFSceneSessionSceneIsLegacy(scene, &legacyContract)' "$MF_PROVIDER")" = 2 ] || fail 'both provider identity sites must use the shared legacy reader'
if grep -q 'MFSceneSessionBoolGetter(scene, @"_isLegacy"' "$MF_PROVIDER"; then fail 'the provider still reads _isLegacy directly'; fi
require "$MF_EXISTING" 'static BOOL MFExistingSceneIsLegacy(' 'the existing-scene route has no legacy generation reader'
require "$MF_EXISTING" 'MFExistingSceneRead(scene,@"isLegacy",@encode(BOOL),&legacy)' 'the existing-scene route does not read the iOS 16 legacy flag'
require "$MF_EXISTING" 'hostAnglePairAccessors' 'the existing-scene geometry still demands the iOS 17 host reference angle pair'
require "$MF_EXISTING" '@"setBackgrounded:"' 'the existing-scene foreground copy ignores the iOS 16 backgrounded setter'
# Verified cold App gate (1.0.2-004, device 2026-10-21 13:54): FrontBoard's
# process manager on 20A380 still answers processForIdentity: for an App that
# has exited, so the gate refuses a *running* process, not any process object.
require "$MF_PROVIDER" '(existingProcess != nil && (!existingProcessRunningReadable || existingProcessRunning))' 'the cold App gate still refuses every existing process object instead of a running one'
require "$MF_PROVIDER" '@"existingProcessRunning": @(existingProcessRunning)' 'the cold App gate error does not say whether the existing process was running'
require "$MF_PROVIDER" '@"cold-process-gate-stale-record"' 'a stale process record accepted by the cold gate leaves no event'
# Gate and packaging.
require "$MF_SUPPORT" 'version.majorVersion == 16 || version.majorVersion == 17' 'the runtime gate is not the 16.0 to 17.x range'
grep -Eq '^Depends: firmware \(>= 16\.0\), firmware \(<< 18\.0\),' "$MF_CONTROL" || fail 'control does not depend on firmware 16.0 to 17.x'
for mk in "$MF_PROJECT_DIR/Makefile" "$MF_PROJECT_DIR/prefs/Makefile" "$MF_PROJECT_DIR/Diagnostics/Makefile"; do
    grep -Eq '^TARGET = iphone:clang:latest:16\.0$' "$mk" || fail "$(basename "$(dirname "$mk")")/Makefile does not deploy to iOS 16.0"
done
echo 'iOS 16 contract generations source tests passed'
