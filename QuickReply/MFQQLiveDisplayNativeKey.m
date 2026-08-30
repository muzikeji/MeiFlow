#import "MFQQLiveDisplayNativeKey.h"

@implementation MFQQLiveDisplayNativeKey

- (nullable instancetype)initWithChatType:(int32_t)chatType
                                  peerUID:(NSString *)peerUID
                                  peerUIN:(int64_t)peerUIN {
    NSUInteger bytes = [peerUID lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    if ((chatType != 1 && chatType != 2) || peerUIN <= 0 ||
        ![peerUID isKindOfClass:NSString.class] || peerUID.length < 8 ||
        peerUID.length > 128 || bytes == 0 || bytes > 256 ||
        [peerUID rangeOfString:@"|"].location != NSNotFound ||
        [peerUID rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location != NSNotFound) {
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
