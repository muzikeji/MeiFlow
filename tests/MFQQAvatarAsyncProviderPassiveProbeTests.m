#import <Foundation/Foundation.h>
#import <objc/runtime.h>

#define MF_QQ_AVATAR_ASYNC_PASSIVE_TESTING 1
#import "../QuickReply/MFQQAvatarAsyncProviderPassiveProbe.h"

void MSHookMessageEx(Class cls, SEL selector, IMP hook, IMP *original) {
    (void)cls;
    (void)selector;
    (void)hook;
    if (original != NULL) {
        *original = NULL;
    }
}

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQQAvatarAsyncProviderPassiveProbeTests failed: %@",
              message);
        exit(1);
    }
}

static void MFAssertMetadata(NSDictionary<NSString *, id> *metadata,
                             NSString *expectedSignature,
                             NSString *message) {
    MFAssert([metadata[@"blockPresent"] boolValue],
             [message stringByAppendingString:@": block missing"]);
    MFAssert([metadata[@"blockClassAccepted"] boolValue],
             [message stringByAppendingString:@": class rejected"]);
    MFAssert([metadata[@"invokePresent"] boolValue],
             [message stringByAppendingString:@": invoke missing"]);
    MFAssert([metadata[@"hasSignature"] boolValue],
             [message stringByAppendingString:@": signature flag missing"]);
    MFAssert([metadata[@"signatureValid"] boolValue],
             [message stringByAppendingString:@": signature invalid"]);
    MFAssert([metadata[@"signature"] isEqualToString:expectedSignature],
             [message stringByAppendingFormat:@": expected %@ got %@",
                 expectedSignature, metadata[@"signature"]]);
}

int main(void) {
    @autoreleasepool {
        __block id observed = nil;
        void (^oneObject)(id) = ^(id value) {
            observed = value;
        };
        NSDictionary *oneObjectMetadata =
            MFQQAvatarAsyncProviderBlockMetadata(oneObject);
        MFAssertMetadata(oneObjectMetadata, @"v16@?0@8",
                         @"one-object completion");

        void (^twoObjects)(id, id) = ^(id first, id second) {
            observed = first ?: second;
        };
        NSDictionary *twoObjectMetadata =
            MFQQAvatarAsyncProviderBlockMetadata(twoObjects);
        MFAssertMetadata(twoObjectMetadata, @"v24@?0@8@16",
                         @"two-object completion");

        NSDictionary *nonBlockMetadata =
            MFQQAvatarAsyncProviderBlockMetadata([NSObject new]);
        MFAssert([nonBlockMetadata[@"blockPresent"] boolValue],
                 @"non-block object presence must be reported");
        MFAssert(![nonBlockMetadata[@"blockClassAccepted"] boolValue] &&
                     ![nonBlockMetadata[@"hasSignature"] boolValue] &&
                     ![nonBlockMetadata[@"signatureValid"] boolValue],
                 @"non-block object must fail closed before ABI reads");

        NSDictionary *nilMetadata =
            MFQQAvatarAsyncProviderBlockMetadata(nil);
        MFAssert(![nilMetadata[@"blockPresent"] boolValue] &&
                     ![nilMetadata[@"blockClassAccepted"] boolValue] &&
                     ![nilMetadata[@"signatureValid"] boolValue],
                 @"nil completion must fail closed");

        MFAssert(observed == nil,
                 @"metadata inspection must never invoke a completion");
        NSLog(@"MFQQAvatarAsyncProviderPassiveProbeTests passed");
    }
    return 0;
}
