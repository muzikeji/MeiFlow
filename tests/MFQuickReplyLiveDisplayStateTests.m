#import <Foundation/Foundation.h>

#import "../QuickReply/MFQuickReplyLiveDisplayState.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQuickReplyLiveDisplayStateTests failed: %@", message);
        exit(1);
    }
}

static NSDictionary<NSString *, id> *MFItem(NSString *recordID,
                                              uint32_t ordinal,
                                              NSString *avatar,
                                              BOOL activationAvailable) {
    return @{
        @"clientRecordID": recordID,
        @"ordinal": @(ordinal),
        @"avatarData": [avatar dataUsingEncoding:NSUTF8StringEncoding],
        @"selected": @NO,
        @"hasUnread": @NO,
        @"activationAvailable": @(activationAvailable)
    };
}

static void MFTestExactSchemaAndGenerationMapping(void) {
    MFAssert([MFQuickReplyLiveDisplayChannelIdentifier
                  isEqualToString:@"publish-live-display-v1"],
             @"channel token must be exact");

    MFQuickReplyLiveDisplayState *state = [MFQuickReplyLiveDisplayState new];
    NSString *generationA = NSUUID.UUID.UUIDString;
    NSString *recordID = NSUUID.UUID.UUIDString;
    MFAssert([state resetForProcessGeneration:generationA],
             @"valid generation must reset state");

    NSError *error = nil;
    MFQuickReplyLiveDisplayPublishResult *first =
        [state applyRevision:1
                       items:@[MFItem(recordID, 0, @"avatar-a", NO)]
                       error:&error];
    MFAssert(first != nil && error == nil && first.didChange &&
                 !first.idempotent && first.mappings.count == 1,
             @"first revision must publish one mapping");
    NSString *handle = first.mappings.firstObject[@"opaqueHandle"];
    MFAssert(handle.length == 36 &&
                 [first.snapshot[@"channel"]
                     isEqualToString:@"publish-live-display-v1"] &&
                 [first.snapshot[@"items"] count] == 1,
             @"first revision must carry a live snapshot");

    MFQuickReplyLiveDisplayPublishResult *second =
        [state applyRevision:2
                       items:@[MFItem(recordID, 0, @"avatar-b", NO)]
                       error:&error];
    MFAssert([second.mappings.firstObject[@"opaqueHandle"]
                  isEqualToString:handle],
             @"same generation and client record must keep its handle");

    MFQuickReplyLiveDisplayPublishResult *clear =
        [state applyRevision:3 items:@[] error:&error];
    MFAssert(clear != nil && [clear.snapshot[@"items"] count] == 0 &&
                 [clear.snapshot[@"rebindComplete"] isEqual:@YES],
             @"positive empty publication must be authoritative clear");

    MFAssert([state resetForProcessGeneration:NSUUID.UUID.UUIDString],
             @"new generation must reset mappings");
    MFQuickReplyLiveDisplayPublishResult *newGeneration =
        [state applyRevision:1
                       items:@[MFItem(recordID, 0, @"avatar-c", NO)]
                       error:&error];
    MFAssert(![newGeneration.mappings.firstObject[@"opaqueHandle"]
                   isEqualToString:handle],
             @"new generation must mint a new handle");
}

static void MFTestReplayAndPrivacyRejection(void) {
    MFQuickReplyLiveDisplayState *state = [MFQuickReplyLiveDisplayState new];
    [state resetForProcessGeneration:NSUUID.UUID.UUIDString];
    NSString *recordID = NSUUID.UUID.UUIDString;
    NSDictionary *item = MFItem(recordID, 0, @"avatar", NO);
    NSError *error = nil;
    MFQuickReplyLiveDisplayPublishResult *first =
        [state applyRevision:7 items:@[item] error:&error];
    MFQuickReplyLiveDisplayPublishResult *retry =
        [state applyRevision:7 items:@[item] error:&error];
    MFAssert(first != nil && retry.idempotent && !retry.didChange &&
                 [retry.mappings isEqualToArray:first.mappings],
             @"same revision and payload must be idempotent");

    MFAssert([state applyRevision:7
                           items:@[MFItem(recordID, 0, @"different", NO)]
                           error:&error] == nil &&
                 error.code == MFQuickReplyLiveDisplayErrorDivergentReplay,
             @"same revision with different payload must fail closed");

    NSMutableDictionary *leaking = [item mutableCopy];
    leaking[@"identity"] = @"must-not-cross";
    MFAssert(MFQuickReplyNormalizeLiveDisplayItems(@[leaking], &error) == nil &&
                 error.code == MFQuickReplyLiveDisplayErrorInvalidItemShape,
             @"raw identity field must reject the whole item");
}

static void MFTestClientRegistryLifetime(void) {
    MFQuickReplyLiveDisplayClientRegistry *registry =
        [[MFQuickReplyLiveDisplayClientRegistry alloc]
            initWithProcessGeneration:NSUUID.UUID.UUIDString];
    NSString *first = [registry clientRecordIDForNativeSessionKey:@"native-a"
                                                  createIfMissing:YES];
    MFAssert(first.length == 36 &&
                 [[registry clientRecordIDForNativeSessionKey:@"native-a"
                                              createIfMissing:NO]
                     isEqualToString:first],
             @"App-local native key must be stable for the process generation");
}

int main(void) {
    @autoreleasepool {
        MFTestExactSchemaAndGenerationMapping();
        MFTestReplayAndPrivacyRejection();
        MFTestClientRegistryLifetime();
        NSLog(@"MFQuickReplyLiveDisplayStateTests passed");
    }
    return 0;
}
