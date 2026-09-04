#import "MFQQAvatarParameterBuilder.h"

NSDictionary *MFQQAvatarParameterForChatType(int chatType) {
    switch (chatType) {
        case 1:
            return @{
                @"isC2C": @YES,
                @"isRecentScene": @YES,
            };
        case 2:
            return @{
                @"isRecentScene": @YES,
            };
        default:
            return nil;
    }
}

BOOL MFQQAvatarParameterMatchesBuilder(int chatType, id parameter) {
    NSDictionary *expected = MFQQAvatarParameterForChatType(chatType);
    return expected != nil && [parameter isKindOfClass:NSDictionary.class] &&
        [expected isEqualToDictionary:parameter];
}

BOOL MFQQAvatarProviderTupleForChatType(int chatType,
                                        int64_t *typeOut,
                                        int64_t *sceneIDOut,
                                        int64_t *sizeOut,
                                        int64_t *shapeOut) {
    if ((chatType != 1 && chatType != 2) || typeOut == NULL ||
        sceneIDOut == NULL || sizeOut == NULL || shapeOut == NULL) {
        return NO;
    }
    *typeOut = chatType == 1 ? 1 : 4;
    *sceneIDOut = 100;
    *sizeOut = 140;
    *shapeOut = 0;
    return YES;
}
