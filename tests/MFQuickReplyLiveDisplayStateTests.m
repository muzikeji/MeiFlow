#import <Foundation/Foundation.h>

#import "../QuickReply/Shared/MFQuickReplyLiveDisplayState.h"

@interface MFQuickReplyLiveDisplayState (SelectionDeltaTesting)
- (BOOL)applySelectedClientRecordID:(nullable NSString *)clientRecordID
                          didChange:(BOOL * _Nullable)didChange
                              error:(NSError * _Nullable * _Nullable)error;
@end

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQuickReplyLiveDisplayStateTests failed: %@", message);
        exit(1);
    }
}

static NSDictionary<NSString *, id> *MFItem(NSString *recordID,
                                              uint32_t ordinal,
                                              NSString *avatar,
                                              BOOL activationAvailable,
                                              uint8_t pseudonymByte) {
    NSMutableData *pseudonym = [NSMutableData dataWithLength:32];
    memset(pseudonym.mutableBytes, pseudonymByte, pseudonym.length);
    return @{
        @"clientRecordID": recordID,
        @"stableSessionPseudonym": pseudonym,
        @"ordinal": @(ordinal),
        @"avatarData": [avatar dataUsingEncoding:NSUTF8StringEncoding],
        @"nickname": @"当前 QQ 会话",
        @"selected": @NO,
        @"hasUnread": @NO,
        @"activationAvailable": @(activationAvailable)
    };
}

static void MFTestExactSchemaAndGenerationMapping(void) {
    MFAssert([MFQuickReplyLiveDisplayChannelIdentifier
                  isEqualToString:@"publish-live-display-v2"],
             @"channel token must be exact");

    MFQuickReplyLiveDisplayState *state = [MFQuickReplyLiveDisplayState new];
    NSString *generationA = NSUUID.UUID.UUIDString;
    NSString *keyIDA = NSUUID.UUID.UUIDString;
    NSString *recordID = NSUUID.UUID.UUIDString;
    MFAssert([state resetForProcessGeneration:generationA],
             @"valid generation must reset state");

    NSError *error = nil;
    MFQuickReplyLiveDisplayPublishResult *first =
        [state applyRevision:1
                       items:@[MFItem(recordID, 0, @"avatar-a", NO, 1)]
              pseudonymKeyID:keyIDA
                       error:&error];
    MFAssert(first != nil && error == nil && first.didChange &&
                 !first.idempotent && first.mappings.count == 1,
             @"first revision must publish one mapping");
    NSString *handle = first.mappings.firstObject[@"opaqueHandle"];
    MFAssert(handle.length == 36 &&
                 [[state currentOpaqueHandleForClientRecordID:recordID]
                    isEqualToString:handle] &&
                 [first.snapshot[@"channel"]
                     isEqualToString:@"publish-live-display-v2"] &&
                 [first.snapshot[@"pseudonymKeyID"] isEqual:keyIDA] &&
                 [first.snapshot[@"items"][0]
                     [@"stableSessionPseudonym"] length] == 32 &&
                 [first.snapshot[@"items"][0][@"nickname"]
                     isEqualToString:@"当前 QQ 会话"] &&
                 [first.snapshot[@"items"] count] == 1,
             @"first revision must carry a live snapshot");

    MFQuickReplyLiveDisplayPublishResult *second =
        [state applyRevision:2
                       items:@[MFItem(recordID, 0, @"avatar-b", NO, 1)]
              pseudonymKeyID:keyIDA
                       error:&error];
    MFAssert([second.mappings.firstObject[@"opaqueHandle"]
                  isEqualToString:handle],
             @"same generation and client record must keep its handle");

    MFQuickReplyLiveDisplayPublishResult *clear =
        [state applyRevision:3 items:@[] pseudonymKeyID:keyIDA error:&error];
    MFAssert(clear != nil && [clear.snapshot[@"items"] count] == 0 &&
                 [clear.snapshot[@"rebindComplete"] isEqual:@YES] &&
                 [state currentOpaqueHandleForClientRecordID:recordID] == nil,
             @"positive empty publication must be authoritative clear");

    MFAssert([state resetForProcessGeneration:NSUUID.UUID.UUIDString],
             @"new generation must reset mappings");
    NSString *keyIDB = NSUUID.UUID.UUIDString;
    MFQuickReplyLiveDisplayPublishResult *newGeneration =
        [state applyRevision:1
                       items:@[MFItem(recordID, 0, @"avatar-c", NO, 1)]
              pseudonymKeyID:keyIDB
                       error:&error];
    MFAssert(![newGeneration.mappings.firstObject[@"opaqueHandle"]
                   isEqualToString:handle],
             @"new generation must mint a new handle");
}

static void MFTestReplayAndPrivacyRejection(void) {
    MFQuickReplyLiveDisplayState *state = [MFQuickReplyLiveDisplayState new];
    [state resetForProcessGeneration:NSUUID.UUID.UUIDString];
    NSString *keyID = NSUUID.UUID.UUIDString;
    NSString *recordID = NSUUID.UUID.UUIDString;
    NSDictionary *item = MFItem(recordID, 0, @"avatar", NO, 7);
    NSError *error = nil;
    MFQuickReplyLiveDisplayPublishResult *first =
        [state applyRevision:7 items:@[item]
              pseudonymKeyID:keyID error:&error];
    MFQuickReplyLiveDisplayPublishResult *retry =
        [state applyRevision:7 items:@[item]
              pseudonymKeyID:keyID error:&error];
    MFAssert(first != nil && retry.idempotent && !retry.didChange &&
                 [retry.mappings isEqualToArray:first.mappings],
             @"same revision and payload must be idempotent");

    MFAssert([state applyRevision:7
                           items:@[MFItem(recordID, 0, @"different", NO, 7)]
                  pseudonymKeyID:keyID
                           error:&error] == nil &&
                 error.code == MFQuickReplyLiveDisplayErrorDivergentReplay,
             @"same revision with different payload must fail closed");

    NSMutableDictionary *leaking = [item mutableCopy];
    leaking[@"identity"] = @"must-not-cross";
    MFAssert(MFQuickReplyNormalizeLiveDisplayItems(@[leaking], &error) == nil &&
                 error.code == MFQuickReplyLiveDisplayErrorInvalidItemShape,
             @"raw identity field must reject the whole item");

    NSMutableDictionary *invalidNickname = [item mutableCopy];
    invalidNickname[@"nickname"] = @"bad\nname";
    MFAssert(MFQuickReplyNormalizeLiveDisplayItems(
                 @[invalidNickname], &error) == nil &&
                 error.code == MFQuickReplyLiveDisplayErrorInvalidItemValue,
             @"control characters in nickname must reject the whole item");

    NSDictionary *duplicatePseudonym = MFItem(
        NSUUID.UUID.UUIDString, 1, @"avatar-2", NO, 7);
    MFAssert(MFQuickReplyNormalizeLiveDisplayItems(
                 @[item, duplicatePseudonym], &error) == nil &&
                 error.code ==
                    MFQuickReplyLiveDisplayErrorDuplicatePseudonym,
             @"duplicate stable pseudonym must reject the whole snapshot");

    MFAssert([state applyRevision:8 items:@[item]
                  pseudonymKeyID:NSUUID.UUID.UUIDString
                           error:&error] == nil &&
                 error.code == MFQuickReplyLiveDisplayErrorKeyIDChanged,
             @"key ID mutation inside one generation must fail closed");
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

static void MFTestSelectionDeltaDoesNotRepublishAvatarPayload(void) {
    MFQuickReplyLiveDisplayState *state = [MFQuickReplyLiveDisplayState new];
    [state resetForProcessGeneration:NSUUID.UUID.UUIDString];
    NSString *keyID = NSUUID.UUID.UUIDString;
    NSString *recordA = NSUUID.UUID.UUIDString;
    NSString *recordB = NSUUID.UUID.UUIDString;
    NSError *error = nil;
    MFQuickReplyLiveDisplayPublishResult *published = [state
        applyRevision:1
        items:@[
            MFItem(recordA, 0, @"avatar-a", YES, 0x11),
            MFItem(recordB, 1, @"avatar-b", YES, 0x22)
        ]
        pseudonymKeyID:keyID
        error:&error];
    NSArray *originalItems = published.snapshot[@"items"];
    BOOL changed = NO;
    MFAssert([state applySelectedClientRecordID:recordB
                                      didChange:&changed
                                          error:&error] &&
             changed && error == nil,
             @"mapped current conversation was not selected");
    NSArray *selectedItems = state.latestSnapshot[@"items"];
    MFAssert(![selectedItems[0][@"selected"] boolValue] &&
             [selectedItems[1][@"selected"] boolValue] &&
             [selectedItems[0][@"avatarData"]
                isEqual:originalItems[0][@"avatarData"]] &&
             [selectedItems[1][@"avatarData"]
                isEqual:originalItems[1][@"avatarData"]] &&
             [state.latestSnapshot[@"revision"] isEqual:@1],
             @"selection delta changed inventory order, revision, or avatar data");

    changed = YES;
    MFAssert([state applySelectedClientRecordID:recordB
                                      didChange:&changed
                                          error:&error] && !changed,
             @"repeated current-conversation selection was not idempotent");
    changed = NO;
    MFAssert([state applySelectedClientRecordID:nil
                                      didChange:&changed
                                          error:&error] && changed &&
             ![state.latestSnapshot[@"items"][0][@"selected"] boolValue] &&
             ![state.latestSnapshot[@"items"][1][@"selected"] boolValue],
             @"visible non-chat page did not clear the current selection");

    NSDictionary *beforeUnknown = state.latestSnapshot;
    MFAssert(![state applySelectedClientRecordID:NSUUID.UUID.UUIDString
                                       didChange:&changed
                                           error:&error] &&
             [state.latestSnapshot isEqual:beforeUnknown],
             @"unknown conversation changed the selected state");
}

int main(void) {
    @autoreleasepool {
        MFTestExactSchemaAndGenerationMapping();
        MFTestReplayAndPrivacyRejection();
        MFTestClientRegistryLifetime();
        MFTestSelectionDeltaDoesNotRepublishAvatarPayload();
        NSLog(@"MFQuickReplyLiveDisplayStateTests passed");
    }
    return 0;
}
