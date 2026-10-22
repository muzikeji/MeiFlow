#import "MFQQLiveDisplayNativeKey.h"
#import "MFQQNativeSessionIdentity.h"

@implementation MFQQLiveDisplayNativeKey

- (nullable instancetype)initWithChatType:(int32_t)chatType
                                  peerUID:(NSString *)peerUID
                                  peerUIN:(int64_t)peerUIN {
    if (MFQQValidatedNativeUIDData(chatType, peerUID, peerUIN) == nil) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _chatType = chatType;
        _peerUID = [peerUID copy];
        _peerUIN = peerUIN;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return self;
}

- (NSUInteger)hash {
    return self.peerUID.hash ^ (NSUInteger)self.peerUIN ^
        ((NSUInteger)(uint32_t)self.chatType << 24);
}

- (BOOL)isEqual:(id)object {
    if (object == self) {
        return YES;
    }
    if (![object isKindOfClass:MFQQLiveDisplayNativeKey.class]) {
        return NO;
    }
    MFQQLiveDisplayNativeKey *other = object;
    return self.chatType == other.chatType &&
        self.peerUIN == other.peerUIN &&
        [self.peerUID isEqualToString:other.peerUID];
}

@end
