#import <Foundation/Foundation.h>

#import "../QuickReply/App/MFQQLiveDisplayNativeKey.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQQLiveDisplayNativeKeyTests failed: %@", message);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        MFQQLiveDisplayNativeKey *first =
            [[MFQQLiveDisplayNativeKey alloc]
                initWithChatType:1
                           peerUID:@"peeruid-0001"
                           peerUIN:123456789];
        MFQQLiveDisplayNativeKey *same =
            [[MFQQLiveDisplayNativeKey alloc]
                initWithChatType:1
                           peerUID:@"peeruid-0001"
                           peerUIN:123456789];
        MFQQLiveDisplayNativeKey *different =
            [[MFQQLiveDisplayNativeKey alloc]
                initWithChatType:2
                           peerUID:@"peeruid-0001"
                           peerUIN:123456789];
        MFAssert(first != nil && [first isEqual:same] &&
                     first.hash == same.hash && ![first isEqual:different] &&
                     [[first copy] isEqual:first],
                 @"typed values must own equality/hash/copy semantics");
        MFQQLiveDisplayNativeKey *shortGroup = [[MFQQLiveDisplayNativeKey alloc]
            initWithChatType:2 peerUID:@"1234567" peerUIN:1234567];
        MFAssert(shortGroup != nil && [shortGroup.peerUID isEqual:@"1234567"],
                 @"a native group UID of seven characters must remain a current member");
        MFAssert([[MFQQLiveDisplayNativeKey alloc]
                     initWithChatType:8
                                peerUID:@"peeruid-0001"
                                peerUIN:123456789] == nil &&
                     [[MFQQLiveDisplayNativeKey alloc]
                         initWithChatType:1
                                    peerUID:@""
                                    peerUIN:123456789] == nil &&
                     [[MFQQLiveDisplayNativeKey alloc]
                         initWithChatType:1
                                    peerUID:@"peer|uid-0001"
                                    peerUIN:123456789] == nil &&
                     [[MFQQLiveDisplayNativeKey alloc]
                         initWithChatType:1
                                    peerUID:@"peeruid-0001"
                                    peerUIN:0] == nil,
                 @"invalid QQ key parts must fail closed");
        NSLog(@"MFQQLiveDisplayNativeKeyTests passed");
    }
    return 0;
}
