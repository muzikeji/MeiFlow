#pragma once
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

// Explicit user action only: old erroneous and intentional centered profiles
// cannot be distinguished by coordinates. Never run this during installation.
static inline BOOL MFIsLandscapeHorizontalResetKey(NSString *key) {
    if (![key isKindOfClass:NSString.class] || ![key hasPrefix:@"SmallWindowGeometry."]) return NO;
    for (NSString *component in @[
        @"LandscapeWorkspacePortraitContentCenterXRatio",
        @"LandscapeWorkspaceLandscapeContentCenterXRatio",
        @"LandscapeWorkspacePortraitContentHorizontalGapRevision",
        @"LandscapeWorkspaceLandscapeContentHorizontalGapRevision"]) {
        if ([key hasSuffix:[@"." stringByAppendingString:component]]) return YES;
    }
    return NO;
}

static inline NSDictionary *MFResetLandscapeHorizontalPosition(CFStringRef domain) {
    if (!domain || !NSThread.isMainThread) return @{@"success":@NO,@"reason":@"invalid-context"};
    CFPreferencesAppSynchronize(domain);
    NSDictionary *before=CFBridgingRelease(CFPreferencesCopyMultiple(NULL,domain,
        kCFPreferencesCurrentUser,kCFPreferencesAnyHost)) ?: @{};
    NSMutableDictionary *removed=[NSMutableDictionary new];
    for (NSString *key in before) if (MFIsLandscapeHorizontalResetKey(key)) removed[key]=before[key];
    if (removed.count == 0) return @{@"success":@YES,@"removedCount":@0,@"reason":@"already-default"};
    NSDictionary *receipt=@{@"identifier":NSUUID.UUID.UUIDString,@"at":NSDate.date,
        @"scope":@"landscape-horizontal-only",@"removedValues":removed.copy};
    NSDictionary *updates=@{@"LandscapeHorizontalResetReceipt":receipt};
    // Keep a recoverable copy; do not touch scale/Y/Mini/portrait or reports.
    CFPreferencesSetMultiple((__bridge CFDictionaryRef)updates,(__bridge CFArrayRef)removed.allKeys,
        domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost);
    BOOL synced=CFPreferencesAppSynchronize(domain);
    NSDictionary *after=CFBridgingRelease(CFPreferencesCopyMultiple((__bridge CFArrayRef)removed.allKeys,
        domain,kCFPreferencesCurrentUser,kCFPreferencesAnyHost)) ?: @{};
    BOOL absent=YES;
    for (NSString *key in removed) if (after[key] != nil) absent=NO;
    NSLog(@"[MeiFlow] landscape-horizontal-reset-v350 success=%d removedCount=%lu preserveScaleYMiniPortrait=1 nextOpenOnly=1",
        synced && absent,(unsigned long)removed.count);
    return @{@"success":@(synced && absent),@"removedCount":@(removed.count),
        @"reason":synced && absent ? @"reset-verified" : @"preference-write-unconfirmed"};
}
