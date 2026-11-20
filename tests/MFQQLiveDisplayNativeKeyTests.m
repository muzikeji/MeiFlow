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
        // "My Computer" (chat type 8) has no account number: its list row
        // reports 0. No other special chat type becomes a member.
        MFQQLiveDisplayNativeKey *myComputer = [[MFQQLiveDisplayNativeKey alloc]
            initWithChatType:8 peerUID:@"u_my_computer_fixed_uid_" peerUIN:0];
        MFAssert(myComputer != nil && myComputer.chatType == 8 && myComputer.peerUIN == 0 &&
                 [myComputer isEqual:[[MFQQLiveDisplayNativeKey alloc]
                     initWithChatType:8 peerUID:@"u_my_computer_fixed_uid_" peerUIN:0]],
                 @"My Computer must be a member identified by its UID");
        MFAssert([[MFQQLiveDisplayNativeKey alloc]
                     initWithChatType:8 peerUID:@"" peerUIN:0] == nil &&
                 [[MFQQLiveDisplayNativeKey alloc]
                     initWithChatType:8 peerUID:@"u_my_computer_fixed_uid_" peerUIN:-1] == nil &&
                 [[MFQQLiveDisplayNativeKey alloc]
                     initWithChatType:16 peerUID:@"u_my_computer_fixed_uid_" peerUIN:0] == nil &&
                 [[MFQQLiveDisplayNativeKey alloc]
                     initWithChatType:103 peerUID:@"u_my_computer_fixed_uid_" peerUIN:123456789] == nil,
                 @"other special rows and odd My Computer rows must fail closed");
        NSLog(@"MFQQLiveDisplayNativeKeyTests passed");
    }
    return 0;
}
