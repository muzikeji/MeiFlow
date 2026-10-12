#import "../Runtime/MFLandscapeHorizontalReset.h"
#import "../SmallWindow/Geometry/MFSmallWindowPresentationGeometry.h"
#include <assert.h>
#include <math.h>

int main(void) {@autoreleasepool {
    NSString *domain=[@"com.xcode.meiflow.test.horizontal-reset." stringByAppendingString:NSUUID.UUID.UUIDString];
    CFStringRef d=(__bridge CFStringRef)domain;
    NSDictionary *values=@{
        @"SmallWindowGeometry.Global.LandscapeWorkspacePortraitContentCenterXRatio":@.5,
        @"SmallWindowGeometry.Global.LandscapeWorkspacePortraitContentHorizontalGapRevision":@348,
        @"SmallWindowGeometry.com.tencent.xin.LandscapeWorkspacePortraitContentCenterXRatio":@.5,
        @"SmallWindowGeometry.Global.LandscapeWorkspaceLandscapeContentCenterXRatio":@.7,
        @"SmallWindowGeometry.Global.LandscapeWorkspaceLandscapeContentHorizontalGapRevision":@348,
        @"SmallWindowGeometry.Global.LandscapeWorkspacePortraitContentScale":@.9947780678851175,
        @"SmallWindowGeometry.Global.LandscapeWorkspacePortraitContentCenterYRatio":@.5,
        @"SmallWindowGeometry.Global.LandscapeWorkspacePortraitContentMiniCenterYRatio":@.4,
        @"SmallWindowGeometry.Global.CenterXRatio":@.49817063012117074,
        @"QuickItems":@[@"com.tencent.xin"],@"DockPins":@[@"fixture"],
        @"Unrelated.LandscapeWorkspacePortraitContentCenterXRatio":@.9,
        @"SmallWindowGeometry.Global.LandscapeWorkspacePortraitContentCenterXRatio-extra":@.6};
    CFPreferencesSetMultiple((__bridge CFDictionaryRef)values,NULL,d,kCFPreferencesCurrentUser,kCFPreferencesAnyHost);
    assert(CFPreferencesAppSynchronize(d));
    NSDictionary *r=MFResetLandscapeHorizontalPosition(d);assert([r[@"success"] boolValue]);
    assert([r[@"removedCount"] unsignedIntegerValue]==5);
    NSDictionary *after=CFBridgingRelease(CFPreferencesCopyMultiple(NULL,d,kCFPreferencesCurrentUser,kCFPreferencesAnyHost));
    for (NSString *key in values) {
        if (MFIsLandscapeHorizontalResetKey(key)) assert(after[key]==nil);
        else assert([after[key] isEqual:values[key]]);
    }
    NSDictionary *receipt=after[@"LandscapeHorizontalResetReceipt"];
    // Replay the observed 349 scale with no saved X: the real placement
    // resolver must anchor to Dock, not recover the former screen center.
    MFSmallWindowPresentationGeometry g=MFSmallWindowCalculatePresentationGeometry(
        (MFSmallWindowGeometryRect){0,0,852,393},(MFSmallWindowGeometryRect){0,0,852,393},
        (MFSmallWindowGeometrySize){393,852},.8759829024574465,.5,.5,-1);
    double roleScale=[after[@"SmallWindowGeometry.Global.LandscapeWorkspacePortraitContentScale"] doubleValue];
    MFSmallWindowLandscapeRestoredPlacement p=MFSmallWindowResolveLandscapeRestoredPlacement(g,NAN,roleScale,0);
    assert(p.valid && fabs((p.centerX-g.shellSize.width*roleScale*.5)-g.shellVisualFrame.x)<1e-6);
    assert([receipt[@"removedValues"] count]==5);
    r=MFResetLandscapeHorizontalPosition(d);assert([r[@"success"] boolValue] && [r[@"removedCount"] integerValue]==0);
    NSDictionary *receipt2=CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("LandscapeHorizontalResetReceipt"),d));
    assert([receipt2 isEqual:receipt]);
    NSArray *keys=CFBridgingRelease(CFPreferencesCopyKeyList(d,kCFPreferencesCurrentUser,kCFPreferencesAnyHost));
    CFPreferencesSetMultiple(NULL,(__bridge CFArrayRef)keys,d,kCFPreferencesCurrentUser,kCFPreferencesAnyHost);
    CFPreferencesAppSynchronize(d);
    puts("PASS landscape horizontal reset: actual isolated preferences, global+legacy X only, scale/Y/Mini/portrait/Dock preserved, recoverable receipt, repeat idempotent");
}return 0;}
