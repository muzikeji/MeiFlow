// The SpringBoard landscape-reset request, compiled from its production file
// against a scratch preferences domain: a reset waits while a floating window
// could write its position back, runs once none does, answers a repeated
// request without redoing it, and resumes a request left pending before a
// SpringBoard restart.
#import <Foundation/Foundation.h>
#include <assert.h>
#import "SmallWindow/Service/MFLandscapeHorizontalResetRequest.h"

static NSString *Domain;
static id Value(NSString *key) {
    CFPreferencesAppSynchronize((__bridge CFStringRef)Domain);
    return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)Domain));
}
static void Set(NSString *key, id value) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, (__bridge CFStringRef)Domain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)Domain);
}
static NSString *Status(NSString *identifier) {
    NSDictionary *result = Value(MFLandscapeHorizontalResetResultKey);
    return [result[@"requestIdentifier"] isEqual:identifier] ? result[@"status"] : nil;
}

int main(void) { @autoreleasepool {
    Domain = [@"com.xcode.meiflow.test.horizontal-reset-request." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSString *x = @"SmallWindowGeometry.Global.LandscapeWorkspacePortraitContentCenterXRatio";
    NSString *scale = @"SmallWindowGeometry.Global.LandscapeWorkspacePortraitContentScale";
    Set(x, @0.2); Set(scale, @0.8);

    __block BOOL floating = YES;
    MFLandscapeHorizontalResetRequest *request = [[MFLandscapeHorizontalResetRequest alloc] initWithDomain:Domain];
    request.settleDelay = 0;
    Set(MFLandscapeHorizontalResetRequestKey, @"id-1");
    [request startWithFloatingActive:^BOOL{ return floating; }];
    assert([Status(@"id-1") isEqual:@"pending"] && Value(x) != nil && "an open floating window defers the reset");
    [request runPendingIfIdle];
    assert([Status(@"id-1") isEqual:@"pending"] && Value(x) != nil);

    floating = NO;
    [request runPendingIfIdle];
    assert([Status(@"id-1") isEqual:@"completed"] && Value(x) == nil && "the reset runs once nothing floats");
    assert([Value(scale) doubleValue] == 0.8 && "scale and every other key stay");
    assert(request.pendingIdentifier == nil);

    // A repeated notification for an answered request does nothing.
    Set(x, @0.3);
    [request handleRequest];
    assert([Status(@"id-1") isEqual:@"completed"] && Value(x) != nil && "an answered request is not redone");

    // A new request with no saved position answers already-default.
    Set(x, nil);
    Set(MFLandscapeHorizontalResetRequestKey, @"id-2");
    [request handleRequest];
    assert([Status(@"id-2") isEqual:@"already-default"]);

    // A request left pending before a restart runs when the next SpringBoard starts idle.
    Set(x, @0.4);
    Set(MFLandscapeHorizontalResetRequestKey, @"id-3");
    Set(MFLandscapeHorizontalResetResultKey, @{@"requestIdentifier": @"id-3", @"status": @"pending"});
    MFLandscapeHorizontalResetRequest *restarted = [[MFLandscapeHorizontalResetRequest alloc] initWithDomain:Domain];
    restarted.settleDelay = 0;
    [restarted startWithFloatingActive:^BOOL{ return NO; }];
    assert([Status(@"id-3") isEqual:@"completed"] && Value(x) == nil && "a pending request survives a restart");

    for (NSString *key in @[x, scale, MFLandscapeHorizontalResetRequestKey, MFLandscapeHorizontalResetResultKey,
                            @"LandscapeHorizontalResetReceipt"]) Set(key, nil);
    puts("PASS landscape reset request: deferred while floating, runs when idle, answered once, already-default, survives restart");
} return 0; }
