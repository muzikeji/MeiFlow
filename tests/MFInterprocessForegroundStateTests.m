#import <Foundation/Foundation.h>

#import "../Runtime/MFInterprocessBridgeCore.h"

static void MFRequire(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFInterprocessForegroundStateTests failed: %@", message);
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
        @"sceneIdentifier": active ? @"sceneID:com.example-default" : @"",
        @"active": @(active),
        @"landscape": @(landscape),
        @"interfaceOrientation": @(active ? (landscape ? 3 : 1) : 0),
        @"width": @(width),
        @"height": @(height),
        @"geometryGeneration": @1,
        @"capturedAt": capturedAt
    };
}

static NSDictionary<NSString *, id> *MFKeyboardSample(
    NSString *bundleIdentifier,
    NSString *sceneIdentifier,
    BOOL active,
    unsigned long long generation,
    NSString *serverIdentifier,
    NSDate *publishedAt
) {
    return @{
        @"bundleIdentifier": bundleIdentifier,
        @"sceneIdentifier": sceneIdentifier,
        @"active": @(active),
        @"generation": @(generation),
        @"serverIdentifier": serverIdentifier,
        @"publishedAt": publishedAt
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
            MFInterprocessAcceptedForegroundStateCandidate(activeA, nil, now);
        MFRequire(acceptedA != nil, @"fresh active sample must be accepted");
        NSSet<NSString *> *expectedKeys = [NSSet setWithArray:@[
            @"bundleIdentifier", @"sceneIdentifier", @"active",
            @"landscape", @"interfaceOrientation", @"width", @"height",
            @"geometryGeneration", @"capturedAt", @"receivedAt"
        ]];
        MFRequire([[NSSet setWithArray:acceptedA.allKeys]
            isEqualToSet:expectedKeys], @"accepted state must be whitelisted");
        MFRequire(acceptedA[@"secret"] == nil &&
                  acceptedA[@"windowClass"] == nil,
                  @"extra client fields must not be retained");
        NSDictionary<NSString *, id> *freshnessHeartbeat =
            MFInterprocessAcceptedForegroundStateCandidate(
                MFSample(@"com.example.a", YES, YES, 844.0, 390.0,
                    [NSDate dateWithTimeIntervalSince1970:999.9]),
                acceptedA,
                now
            );
        MFRequire(freshnessHeartbeat != nil,
                  @"newer freshness heartbeat must update stored state");
        MFRequire(MFInterprocessForegroundStateSemanticallyEqual(
                    acceptedA, freshnessHeartbeat),
                  @"timestamps alone must not create a Launcher UI change");

        NSDictionary<NSString *, id> *stale = MFSample(
            @"com.example.a", YES, NO, 390.0, 844.0,
            [NSDate dateWithTimeIntervalSince1970:997.9]
        );
        MFRequire(MFInterprocessAcceptedForegroundStateCandidate(stale, nil, now) == nil,
                  @"sample older than two seconds must be rejected");
        NSDictionary<NSString *, id> *future = MFSample(
            @"com.example.a", YES, NO, 390.0, 844.0,
            [NSDate dateWithTimeIntervalSince1970:1000.6]
        );
        MFRequire(MFInterprocessAcceptedForegroundStateCandidate(future, nil, now) == nil,
                  @"sample too far in the future must be rejected");

        NSDictionary<NSString *, id> *mismatchedGeometry = MFSample(
            @"com.example.a", YES, NO, 844.0, 390.0, fresh
        );
        MFRequire(MFInterprocessAcceptedForegroundStateCandidate(
            mismatchedGeometry, nil, now) == nil,
            @"landscape must agree with active window bounds");
        NSMutableDictionary<NSString *, id> *mismatchedOrientation =
            [activeA mutableCopy];
        mismatchedOrientation[@"interfaceOrientation"] = @1;
        MFRequire(MFInterprocessAcceptedForegroundStateCandidate(
            mismatchedOrientation, nil, now) != nil,
            @"the trust boundary must preserve a real window/orientation race for native rebind admission");
        NSMutableDictionary<NSString *, id> *missingScene =
            [activeA mutableCopy];
        missingScene[@"sceneIdentifier"] = @"";
        MFRequire(MFInterprocessAcceptedForegroundStateCandidate(
            missingScene, nil, now) == nil,
            @"active state requires exact Scene identity");
        NSDictionary<NSString *, id> *invalidInactive = MFSample(
            @"com.example.a", NO, NO, 390.0, 844.0, fresh
        );
        MFRequire(MFInterprocessAcceptedForegroundStateCandidate(
            invalidInactive, acceptedA, now) == nil,
            @"inactive sample must not carry live geometry");

        NSDate *bDate = [NSDate dateWithTimeIntervalSince1970:999.9];
        NSDictionary<NSString *, id> *activeB =
            MFSample(@"com.example.b", YES, NO, 390.0, 844.0, bDate);
        NSDictionary<NSString *, id> *acceptedB =
            MFInterprocessAcceptedForegroundStateCandidate(activeB, acceptedA, now);
        MFRequire(acceptedB != nil, @"new active bundle must replace the old one");
        MFRequire(!MFInterprocessForegroundStateSemanticallyEqual(
                    acceptedA, acceptedB),
                  @"bundle and geometry changes must wake Launcher observers");

        NSDictionary<NSString *, id> *inactiveA = MFSample(
            @"com.example.a", NO, NO, 0.0, 0.0,
            [NSDate dateWithTimeIntervalSince1970:999.95]
        );
        MFRequire(MFInterprocessAcceptedForegroundStateCandidate(
            inactiveA, acceptedB, now) == nil,
            @"old app resign must not overwrite new app active state");
        NSDictionary<NSString *, id> *inactiveB = MFSample(
            @"com.example.b", NO, NO, 0.0, 0.0,
            [NSDate dateWithTimeIntervalSince1970:999.96]
        );
        MFRequire(MFInterprocessAcceptedForegroundStateCandidate(
            inactiveB, acceptedB, now) != nil,
            @"current bundle inactive sample must be accepted");
        MFRequire(MFInterprocessAcceptedForegroundStateCandidate(
            inactiveB, nil, now) == nil,
            @"inactive sample without a current bundle must fail closed");

        NSDictionary<NSString *, id> *olderActiveA = MFSample(
            @"com.example.a", YES, YES, 844.0, 390.0,
            [NSDate dateWithTimeIntervalSince1970:999.85]
        );
        MFRequire(MFInterprocessAcceptedForegroundStateCandidate(
            olderActiveA, acceptedB, now) == nil,
            @"out-of-order active sample must not replace a newer state");

        NSMutableDictionary<NSString *, id> *keyboardActive =
            [MFKeyboardSample(@"com.tencent.xin",
                              @"sceneID:com.tencent.xin-test",
                              YES,
                              1,
                              @"springboard-a",
                              fresh) mutableCopy];
        keyboardActive[@"notificationContent"] = @"must-not-cross";
        NSDictionary<NSString *, id> *acceptedKeyboard =
            MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
                keyboardActive, nil, now);
        MFRequire(acceptedKeyboard != nil,
                  @"exact active bundle/scene state must be accepted");
        MFRequire(acceptedKeyboard[@"notificationContent"] == nil,
                  @"keyboard state must retain only whitelisted identity fields");
        NSMutableDictionary<NSString *, id> *keyboardFrame = [@{
            @"bundleIdentifier": @"com.tencent.xin",
            @"sceneIdentifier": @"sceneID:com.tencent.xin-test",
            @"serverIdentifier": @"springboard-a",
            @"visible": @YES,
            @"x": @0.0,
            @"y": @510.0,
            @"width": @393.0,
            @"height": @342.0,
            @"duration": @0.25,
            @"curve": @7,
            @"generation": @1,
            @"capturedAt": fresh,
            @"notificationContent": @"must-not-cross"
        } mutableCopy];
        NSDictionary<NSString *, id> *acceptedFrame =
            MFInterprocessAcceptedKeyboardFrameCandidate(
                keyboardFrame, acceptedKeyboard, now);
        MFRequire(acceptedFrame != nil,
                  @"exact current Scene keyboard frame must be accepted");
        MFRequire(acceptedFrame[@"notificationContent"] == nil,
                  @"keyboard frame must retain only geometry and identity");
        keyboardFrame[@"frameCoordinateSpace"] = @"client-keyboard-reference-v1";
        keyboardFrame[@"referenceWidth"] = @393;
        keyboardFrame[@"referenceHeight"] = @852;
        NSDictionary *qualified = MFInterprocessAcceptedKeyboardFrameCandidate(keyboardFrame, acceptedKeyboard, now);
        MFRequire([qualified[@"referenceWidth"] isEqual:@393] &&
                  [qualified[@"referenceHeight"] isEqual:@852] &&
                  [qualified[@"frameCoordinateSpace"] isEqual:@"client-keyboard-reference-v1"],
                  @"App keyboard reference space must survive the bridge unchanged");
        keyboardFrame[@"referenceHeight"] = @0;
        MFRequire(MFInterprocessAcceptedKeyboardFrameCandidate(keyboardFrame, acceptedKeyboard, now) == nil,
                  @"zero reference size cannot qualify a keyboard frame");
        keyboardFrame[@"referenceHeight"] = @852;
        keyboardFrame[@"frameCoordinateSpace"] = @"unknown-space";
        MFRequire(MFInterprocessAcceptedKeyboardFrameCandidate(keyboardFrame, acceptedKeyboard, now) == nil,
                  @"unknown coordinate space must not silently become physical space");
        keyboardFrame[@"frameCoordinateSpace"] = @"client-keyboard-reference-v1";
        keyboardFrame[@"sceneIdentifier"] = @"sceneID:other";
        MFRequire(MFInterprocessAcceptedKeyboardFrameCandidate(
            keyboardFrame, acceptedKeyboard, now) == nil,
            @"keyboard frame for another Scene must fail closed");
        keyboardFrame[@"sceneIdentifier"] =
            @"sceneID:com.tencent.xin-test";
        keyboardFrame[@"generation"] = @0;
        MFRequire(MFInterprocessAcceptedKeyboardFrameCandidate(
            keyboardFrame, acceptedKeyboard, now) == nil,
            @"stale keyboard frame generation must fail closed");
        MFRequire(MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
            keyboardActive, acceptedKeyboard, now) == nil,
            @"same-server generation replay must be rejected");
        NSDictionary<NSString *, id> *invalidKeyboardActive =
            MFKeyboardSample(@"com.tencent.xin", @"", YES, 2,
                             @"springboard-a", fresh);
        MFRequire(MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
            invalidKeyboardActive, acceptedKeyboard, now) == nil,
            @"active keyboard state requires an exact scene identity");
        NSDictionary<NSString *, id> *keyboardInactive =
            MFKeyboardSample(@"", @"", NO, 2, @"springboard-a", fresh);
        NSDictionary<NSString *, id> *acceptedKeyboardInactive =
            MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
                keyboardInactive, acceptedKeyboard, now);
        MFRequire(acceptedKeyboardInactive != nil,
                  @"newer inactive state must revoke externalization");
        NSDictionary<NSString *, id> *newServerKeyboardActive =
            MFKeyboardSample(@"com.example.b", @"sceneID:com.example.b-test",
                             YES, 0, @"springboard-b", fresh);
        MFRequire(MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
            newServerKeyboardActive, acceptedKeyboardInactive, now) != nil,
            @"new SpringBoard epoch may restart its generation counter");

        NSLog(@"MFInterprocessForegroundStateTests passed");
    }
    return 0;
}
