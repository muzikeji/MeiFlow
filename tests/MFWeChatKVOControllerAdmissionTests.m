#import <Foundation/Foundation.h>
#import <objc/runtime.h>

@interface NewMainFrameViewController : NSObject
@end

@implementation NewMainFrameViewController
@end

@interface BaseMsgContentViewController : NSObject
@end

@implementation BaseMsgContentViewController
@end

@interface MFUnrelatedController : NSObject
@end

@implementation MFUnrelatedController
@end

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFWeChatKVOControllerAdmissionTests failed: %@", message);
        abort();
    }
}

static BOOL MFControllerMatchesExpectedClass(id controller,
                                             Class expectedClass) {
    return controller != nil && expectedClass != Nil &&
        [controller isKindOfClass:expectedClass];
}

static void MFTestExactNameNonSubclassIsRejected(
    const char *runtimeName,
    Class expectedClass
) {
    Class pretender = objc_allocateClassPair(NSObject.class, runtimeName, 0);
    MFAssert(pretender != Nil,
             @"exact-name non-subclass must be constructible");
    objc_registerClassPair(pretender);
    @autoreleasepool {
        id object = [[pretender alloc] init];
        MFAssert(!MFControllerMatchesExpectedClass(object, expectedClass),
                 @"an exact runtime name without inheritance must be rejected");
        object = nil;
    }
    objc_disposeClassPair(pretender);
}

static void MFTestExactNamedDynamicSubclassIsAccepted(
    const char *runtimeName,
    Class expectedClass
) {
    Class dynamicSubclass = objc_allocateClassPair(
        expectedClass,
        runtimeName,
        0
    );
    MFAssert(dynamicSubclass != Nil,
             @"exact KVO-style dynamic subclass must be constructible");
    objc_registerClassPair(dynamicSubclass);
    @autoreleasepool {
        id object = [[dynamicSubclass alloc] init];
        MFAssert(MFControllerMatchesExpectedClass(object, expectedClass),
                 @"a real KVO-style dynamic subclass must be admitted");
        object = nil;
    }
    objc_disposeClassPair(dynamicSubclass);
}

int main(void) {
    @autoreleasepool {
        const char *listKVOName =
            "NSKVONotifying_NewMainFrameViewController";
        const char *chatKVOName =
            "NSKVONotifying_BaseMsgContentViewController";

        // A matching runtime name is not evidence. It must first fail when its
        // actual superclass is unrelated, then pass only as a real subclass.
        MFTestExactNameNonSubclassIsRejected(
            listKVOName,
            NewMainFrameViewController.class
        );
        MFTestExactNamedDynamicSubclassIsAccepted(
            listKVOName,
            NewMainFrameViewController.class
        );
        MFTestExactNameNonSubclassIsRejected(
            chatKVOName,
            BaseMsgContentViewController.class
        );
        MFTestExactNamedDynamicSubclassIsAccepted(
            chatKVOName,
            BaseMsgContentViewController.class
        );

        MFUnrelatedController *unrelated = [MFUnrelatedController new];
        MFAssert(!MFControllerMatchesExpectedClass(
                     unrelated,
                     NewMainFrameViewController.class),
                 @"an unrelated list controller must be rejected");
        MFAssert(!MFControllerMatchesExpectedClass(
                     unrelated,
                     BaseMsgContentViewController.class),
                 @"an unrelated chat controller must be rejected");

        NewMainFrameViewController *list =
            [NewMainFrameViewController new];
        BaseMsgContentViewController *chat =
            [BaseMsgContentViewController new];
        MFAssert(!MFControllerMatchesExpectedClass(
                     list,
                     BaseMsgContentViewController.class),
                 @"list and chat base classes must not be interchangeable");
        MFAssert(!MFControllerMatchesExpectedClass(
                     chat,
                     NewMainFrameViewController.class),
                 @"chat and list base classes must not be interchangeable");

        NSLog(@"MFWeChatKVOControllerAdmissionTests passed");
    }
    return 0;
}
