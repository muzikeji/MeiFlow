#import <Foundation/Foundation.h>

#import "../Barrage/MFBridgeTransport.h"

static void MFRequire(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFBridgeForegroundStateTests failed: %@", message);
        abort();
    }
}

static NSDictionary<NSString *, id> *MFSample(NSString *bundleIdentifier,
                                               BOOL active,
                                               BOOL landscape,
                                               double width,
                                               double height,
                                               NSDate *capturedAt) {
    return @{
        @"bundleIdentifier": bundleIdentifier,
        @"active": @(active),
        @"landscape": @(landscape),
        @"width": @(width),
        @"height": @(height),
        @"capturedAt": capturedAt
    };
}

int main(void) {
    @autoreleasepool {
        NSDate *now = [NSDate dateWithTimeIntervalSince1970:1000.0];
        NSDate *fresh = [NSDate dateWithTimeIntervalSince1970:999.8];
        NSMutableDictionary<NSString *, id> *activeA =
            [MFSample(@"com.example.a", YES, YES, 844.0, 390.0, fresh)
                mutableCopy];
        activeA[@"secret"] = @"must-not-cross-the-boundary";
        activeA[@"windowClass"] = @"PrivateWindowClass";

        NSDictionary<NSString *, id> *acceptedA =
            MFBridgeAcceptedForegroundStateCandidate(activeA, nil, now);
        MFRequire(acceptedA != nil, @"fresh active sample must be accepted");
        NSSet<NSString *> *expectedKeys = [NSSet setWithArray:@[
            @"bundleIdentifier", @"active", @"landscape", @"width",
            @"height", @"capturedAt", @"receivedAt"
        ]];
        MFRequire([[NSSet setWithArray:acceptedA.allKeys]
            isEqualToSet:expectedKeys], @"accepted state must be whitelisted");
        MFRequire(acceptedA[@"secret"] == nil &&
                  acceptedA[@"windowClass"] == nil,
                  @"extra client fields must not be retained");

        NSDictionary<NSString *, id> *stale = MFSample(
            @"com.example.a", YES, NO, 390.0, 844.0,
            [NSDate dateWithTimeIntervalSince1970:997.9]
        );
        MFRequire(MFBridgeAcceptedForegroundStateCandidate(stale, nil, now) == nil,
                  @"sample older than two seconds must be rejected");
        NSDictionary<NSString *, id> *future = MFSample(
            @"com.example.a", YES, NO, 390.0, 844.0,
            [NSDate dateWithTimeIntervalSince1970:1000.6]
        );
        MFRequire(MFBridgeAcceptedForegroundStateCandidate(future, nil, now) == nil,
                  @"sample too far in the future must be rejected");

        NSDictionary<NSString *, id> *mismatchedGeometry = MFSample(
            @"com.example.a", YES, NO, 844.0, 390.0, fresh
        );
        MFRequire(MFBridgeAcceptedForegroundStateCandidate(
            mismatchedGeometry, nil, now) == nil,
            @"landscape must agree with active window bounds");
        NSDictionary<NSString *, id> *invalidInactive = MFSample(
            @"com.example.a", NO, NO, 390.0, 844.0, fresh
        );
        MFRequire(MFBridgeAcceptedForegroundStateCandidate(
            invalidInactive, acceptedA, now) == nil,
            @"inactive sample must not carry live geometry");

        NSDate *bDate = [NSDate dateWithTimeIntervalSince1970:999.9];
        NSDictionary<NSString *, id> *activeB =
            MFSample(@"com.example.b", YES, NO, 390.0, 844.0, bDate);
        NSDictionary<NSString *, id> *acceptedB =
            MFBridgeAcceptedForegroundStateCandidate(activeB, acceptedA, now);
        MFRequire(acceptedB != nil, @"new active bundle must replace the old one");

        NSDictionary<NSString *, id> *inactiveA = MFSample(
            @"com.example.a", NO, NO, 0.0, 0.0,
            [NSDate dateWithTimeIntervalSince1970:999.95]
        );
        MFRequire(MFBridgeAcceptedForegroundStateCandidate(
            inactiveA, acceptedB, now) == nil,
            @"old app resign must not overwrite new app active state");
        NSDictionary<NSString *, id> *inactiveB = MFSample(
            @"com.example.b", NO, NO, 0.0, 0.0,
            [NSDate dateWithTimeIntervalSince1970:999.96]
        );
        MFRequire(MFBridgeAcceptedForegroundStateCandidate(
            inactiveB, acceptedB, now) != nil,
            @"current bundle inactive sample must be accepted");
        MFRequire(MFBridgeAcceptedForegroundStateCandidate(
            inactiveB, nil, now) == nil,
            @"inactive sample without a current bundle must fail closed");

        NSDictionary<NSString *, id> *olderActiveA = MFSample(
            @"com.example.a", YES, YES, 844.0, 390.0,
            [NSDate dateWithTimeIntervalSince1970:999.85]
        );
        MFRequire(MFBridgeAcceptedForegroundStateCandidate(
            olderActiveA, acceptedB, now) == nil,
            @"out-of-order active sample must not replace a newer state");

        NSLog(@"MFBridgeForegroundStateTests passed");
    }
    return 0;
}
