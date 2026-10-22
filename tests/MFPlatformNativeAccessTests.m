#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import "QuickReply/App/MFPlatformNativeAccess.h"
#include <assert.h>

static NSUInteger MFNativeTestCalls;
@interface MFNativeTestOwner : NSObject
- (id)objectValue;
- (int64_t)signedValue;
+ (id)avatar:(id)identity type:(int64_t)type size:(int64_t)size shape:(int64_t)shape;
@end
@implementation MFNativeTestOwner
- (id)objectValue { MFNativeTestCalls += 1; return @"native-value"; }
- (int64_t)signedValue { MFNativeTestCalls += 1; return -1099511627776LL; }
+ (id)avatar:(id)identity type:(int64_t)type size:(int64_t)size shape:(int64_t)shape {
    MFNativeTestCalls += 1;
    assert([identity isEqual:@"fixture"] && type == 1099511627776LL);
    assert(size == 96 && shape == 2);
    return @"avatar-value";
}
@end
@interface MFNativeTestInherited : MFNativeTestOwner
@end
@implementation MFNativeTestInherited
@end

static void MFNativeTestLocation(IMP implementation, NSString **imageOut,
                                 uint64_t *offsetOut) {
    Dl_info info = {0};
    const void *normalized = MFObservedNormalizedIMP(implementation);
    assert(dladdr(normalized, &info) != 0);
    *imageOut = [[NSString stringWithUTF8String:info.dli_fname] lastPathComponent];
    *offsetOut = (uintptr_t)normalized - (uintptr_t)info.dli_fbase;
}

int main(void) {
    @autoreleasepool {
        MFNativeTestOwner *owner = [MFNativeTestOwner new];
        SEL objectSelector = @selector(objectValue);
        IMP objectIMP = class_getMethodImplementation(MFNativeTestOwner.class, objectSelector);
        NSString *image = nil;
        uint64_t objectOffset = 0;
        MFNativeTestLocation(objectIMP, &image, &objectOffset);
        IMP admitted = NULL;
        assert(MFObservedMethodContract(MFNativeTestOwner.class, objectSelector,
            "@16@0:8", image, objectOffset, &admitted));
        assert(MFObservedIMPMatches(admitted, objectIMP));
        assert([MFObservedInvokeObjectGetter(owner, MFNativeTestOwner.class,
            @"objectValue", image, objectOffset) isEqual:@"native-value"]);
        assert(MFNativeTestCalls == 1);

        admitted = objectIMP;
        assert(!MFObservedMethodContract(MFNativeTestOwner.class, objectSelector,
            "q16@0:8", image, objectOffset, &admitted) && admitted == NULL);
        assert(!MFObservedMethodContract(MFNativeTestOwner.class, objectSelector,
            "@16@0:8", @"wrong-image", objectOffset, &admitted));
        assert(!MFObservedMethodContract(MFNativeTestOwner.class, objectSelector,
            "@16@0:8", image, objectOffset + 1, &admitted));
        assert(!MFObservedMethodContract(MFNativeTestInherited.class, objectSelector,
            "@16@0:8", image, objectOffset, &admitted));
        assert(MFObservedInvokeObjectGetter([NSObject new], MFNativeTestOwner.class,
            @"objectValue", image, objectOffset) == nil);
        assert(MFNativeTestCalls == 1 && "contract rejection must not call the IMP");

        MFObservedDynamicMethodEvidence evidence = MFObservedCollectDynamicMethodEvidence(
            MFNativeTestOwner.class, objectSelector, "@16@0:8", 2, image);
        assert(evidence.dynamicContractReady);
        evidence = MFObservedCollectDynamicMethodEvidence(
            MFNativeTestOwner.class, objectSelector, "@16@0:8", 3, image);
        assert(!evidence.dynamicContractReady && !evidence.argumentCountMatches);
        evidence = MFObservedCollectDynamicMethodEvidence(
            MFNativeTestInherited.class, objectSelector, "@16@0:8", 2, image);
        assert(!evidence.dynamicContractReady && !evidence.directOwnerMatches);

        SEL signedSelector = @selector(signedValue);
        IMP signedIMP = class_getMethodImplementation(MFNativeTestOwner.class, signedSelector);
        uint64_t signedOffset = 0;
        MFNativeTestLocation(signedIMP, &image, &signedOffset);
        int64_t value = 0;
        assert(MFObservedInvokeSignedIntegerGetter(owner, MFNativeTestOwner.class,
            @"signedValue", "q16@0:8", image, signedOffset, &value));
        assert(value == -1099511627776LL);
        assert(MFQQDisplayInvokeInt64(owner, MFNativeTestOwner.class,
            signedSelector, signedIMP, &value));
        assert(value == -1099511627776LL);
        NSUInteger calls = MFNativeTestCalls;
        assert(MFQQDisplayInvokeObjectGetter(owner, MFNativeTestOwner.class,
            objectSelector, signedIMP) == nil);
        assert(MFNativeTestCalls == calls && "dispatch mismatch must not call another method");

        SEL avatarSelector = @selector(avatar:type:size:shape:);
        IMP avatarIMP = class_getMethodImplementation(object_getClass(MFNativeTestOwner.class),
            avatarSelector);
        assert([MFQQDisplayInvokeAvatarValue(MFNativeTestOwner.class, avatarSelector,
            avatarIMP, @"fixture", 1099511627776LL, 96, 2) isEqual:@"avatar-value"]);
        calls = MFNativeTestCalls;
        assert(MFQQDisplayInvokeAvatarValue(MFNativeTestOwner.class, avatarSelector,
            NULL, @"fixture", 1099511627776LL, 96, 2) == nil);
        assert(MFNativeTestCalls == calls);
        puts("MFPlatformNativeAccessTests passed: exact rejection, direct owner and typed dispatch");
    }
    return 0;
}
