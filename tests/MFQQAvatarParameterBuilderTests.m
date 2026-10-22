#import <Foundation/Foundation.h>

#import "../QuickReply/App/MFQQAvatarParameterBuilder.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQQAvatarParameterBuilderTests failed: %@", message);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        NSDictionary *c2c = MFQQAvatarParameterForChatType(1);
        NSDictionary *group = MFQQAvatarParameterForChatType(2);
        MFAssert([c2c isEqualToDictionary:@{
            @"isC2C": @YES,
            @"isRecentScene": @YES,
        }], @"C2C builder does not match the 230 canonical contract");
        MFAssert([group isEqualToDictionary:@{
            @"isRecentScene": @YES,
        }], @"Group builder does not match the 230 canonical contract");
        MFAssert(MFQQAvatarParameterForChatType(0) == nil &&
                     MFQQAvatarParameterForChatType(8) == nil,
                 @"unsupported chat types must fail closed");

        MFAssert(MFQQAvatarParameterMatchesBuilder(1, c2c) &&
                     MFQQAvatarParameterMatchesBuilder(2, group),
                 @"canonical builders must validate themselves");
        MFAssert(!MFQQAvatarParameterMatchesBuilder(1, group) &&
                     !MFQQAvatarParameterMatchesBuilder(2, c2c),
                 @"C2C and Group templates must remain partitioned");
        MFAssert(!MFQQAvatarParameterMatchesBuilder(1, @{
            @"isC2C": @YES,
            @"isRecentScene": @NO,
        }), @"changed scalar values must invalidate the builder");
        MFAssert(!MFQQAvatarParameterMatchesBuilder(2, @{
            @"isRecentScene": @YES,
            @"extra": @YES,
        }), @"extra keys must invalidate the builder");

        int64_t type = -1;
        int64_t sceneID = -1;
        int64_t size = -1;
        int64_t shape = -1;
        MFAssert(MFQQAvatarProviderTupleForChatType(
                     1, &type, &sceneID, &size, &shape) &&
                     type == 1 && sceneID == 100 && size == 140 &&
                     shape == 0,
                 @"C2C provider tuple does not match 230 evidence");
        MFAssert(MFQQAvatarProviderTupleForChatType(
                     2, &type, &sceneID, &size, &shape) &&
                     type == 4 && sceneID == 100 && size == 140 &&
                     shape == 0,
                 @"Group provider tuple does not match 230 evidence");
        MFAssert(!MFQQAvatarProviderTupleForChatType(
                     8, &type, &sceneID, &size, &shape),
                 @"unsupported provider tuple must fail closed");

        NSLog(@"MFQQAvatarParameterBuilderTests passed");
    }
    return 0;
}
