#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_ROOT=$(dirname "$MF_TEST_DIR")
MF_LAUNCHER="$MF_ROOT/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
MF_PICKER="$MF_ROOT/prefs/MFLauncherOrbImagePicker.m"
MF_ROOT_LIST="$MF_ROOT/prefs/MFLauncherOrbSettingsController.m"

fail() {
    echo "FAIL launcher orb image: $1" >&2
    exit 1
}

# SpringBoard: the orb applies the stored image when built and again on change;
# no custom image means the bundled panda, then the emoji, as before.
grep -q 'BOOL customOrbImage = MFLauncherApplyOrbImage(pandaOrb);' "$MF_LAUNCHER" ||
    fail "the orb must apply the stored image when it is built"
grep -q 'CFSTR(MF_NOTIFY_LAUNCHER_ORB_IMAGE_CHANGED)' "$MF_LAUNCHER" &&
    grep -q 'BOOL custom = MFLauncherApplyOrbImage(orb);' "$MF_LAUNCHER" ||
    fail "the orb must swap its image when Settings posts the change"
grep -q 'UIImage \*image = custom ?: MFLauncherPandaImage();' "$MF_LAUNCHER" ||
    fail "without a custom image the orb must stay the panda"
grep -q '\[UIImage animatedImageWithImages:images' "$MF_LAUNCHER" ||
    fail "a stored GIF must play as an animation"
grep -q 'UIViewContentModeScaleAspectFill : UIViewContentModeScaleAspectFit' "$MF_LAUNCHER" ||
    fail "a custom image fills the round orb; the panda keeps its fit"

# Settings: the orb page (switch, change, back to the panda); Photos keeps the original file
# (GIF stays GIF), Files offers jpg / png / gif; normalizing runs off main.
grep -q -- '^- (void)chooseLauncherOrbImage {' "$MF_ROOT_LIST" &&
    grep -q -- '^- (void)resetLauncherOrbImage {' "$MF_ROOT_LIST" ||
    fail "Settings must implement both orb image actions with the plist's exact selectors"
grep -q 'PHPickerConfigurationAssetRepresentationModeCurrent' "$MF_PICKER" ||
    fail "Photos must hand over the original file so a GIF stays animated"
grep -q 'initForOpeningContentTypes:@\[UTTypeJPEG, UTTypePNG, UTTypeGIF\] asCopy:YES' "$MF_PICKER" ||
    fail "Files must offer jpg, png and gif"
grep -q 'dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0)' "$MF_PICKER" ||
    fail "normalizing a picked image must stay off the main thread"
grep -q 'contentLogged=0' "$MF_PICKER" ||
    fail "the picker log must not carry image content"

# Reset all settings removes the custom image too.
grep -q '\[name isEqualToString:@"com.xcode.meiflow.launcher-orb.png"\]' "$MF_ROOT/Runtime/MFFactoryReset.m" &&
    grep -q '\[name isEqualToString:@"com.xcode.meiflow.launcher-orb.gif"\]' "$MF_ROOT/Runtime/MFFactoryReset.m" ||
    fail "reset all settings must remove the custom orb image"
grep -q 'Runtime/MFLauncherOrbImageStore.m' "$MF_ROOT/Makefile" &&
    grep -q 'MFLauncherOrbSettingsController.m MFLauncherOrbImagePicker.m ../Runtime/MFLauncherOrbImageStore.m' "$MF_ROOT/prefs/Makefile" ||
    fail "both the tweak and the settings bundle must build the image store"

echo "PASS launcher orb image: stored image applied at build and on change, panda fallback, animated GIF, Photos / Files pick off main, reset removes it"
