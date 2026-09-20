#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

typedef id (*MFWeChatIdentityObjectGetterIMP)(id, SEL);

static inline BOOL MFWeChatIdentityGetterSignatureMatches(
    id receiver,
    NSString *selectorName
) {
    NSMethodSignature *signature = nil;
    @try {
        signature = [receiver methodSignatureForSelector:
            NSSelectorFromString(selectorName)];
    } @catch (__unused NSException *exception) {
        return NO;
    }
    return signature != nil && signature.numberOfArguments == 2 &&
        strcmp(signature.methodReturnType, "@") == 0 &&
        strcmp([signature getArgumentTypeAtIndex:0], "@") == 0 &&
        strcmp([signature getArgumentTypeAtIndex:1], ":") == 0;
}

static inline id MFWeChatIdentityReadObject(id receiver,
                                            NSString *selectorName) {
    if (!MFWeChatIdentityGetterSignatureMatches(receiver, selectorName)) {
        return nil;
    }
    @try {
        MFWeChatIdentityObjectGetterIMP getter =
            (MFWeChatIdentityObjectGetterIMP)(void *)objc_msgSend;
        return getter(receiver, NSSelectorFromString(selectorName));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static inline id MFWeChatIdentityContactForChatController(
    UIViewController *controller,
    BOOL *contractExactOut
) {
    if (contractExactOut != NULL) {
        *contractExactOut = NO;
    }
    Class chatClass = NSClassFromString(@"BaseMsgContentViewController");
    if (chatClass == Nil || controller == nil ||
        ![controller isKindOfClass:chatClass]) {
        return nil;
    }
    id contact = MFWeChatIdentityReadObject(controller, @"GetContact");
    Class contactClass = NSClassFromString(@"CContact");
    BOOL exact = contactClass != Nil && contact != nil &&
        [contact isKindOfClass:contactClass];
    if (contractExactOut != NULL) {
        *contractExactOut = exact;
    }
    return exact ? contact : nil;
}

static inline NSString *MFWeChatIdentityUsernameForContact(id contact) {
    id value = MFWeChatIdentityReadObject(contact, @"m_nsUsrName");
    if (![value isKindOfClass:NSString.class]) {
        return nil;
    }
    NSString *username = value;
    BOOL valid = username.length > 0 && username.length <= 256 &&
        [username lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 512 &&
        [username rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location == NSNotFound;
    return valid ? username : nil;
}

static inline NSString *MFWeChatIdentityUsernameForChatController(
    UIViewController *controller,
    BOOL *contractExactOut
) {
    BOOL contactExact = NO;
    id contact = MFWeChatIdentityContactForChatController(
        controller, &contactExact);
    BOOL usernameContractExact = contactExact &&
        MFWeChatIdentityGetterSignatureMatches(contact, @"m_nsUsrName");
    if (contractExactOut != NULL) {
        *contractExactOut = usernameContractExact;
    }
    return usernameContractExact
        ? MFWeChatIdentityUsernameForContact(contact)
        : nil;
}
