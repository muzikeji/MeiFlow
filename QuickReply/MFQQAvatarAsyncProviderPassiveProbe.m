#import "MFQQAvatarAsyncProviderPassiveProbe.h"

#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdatomic.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

#if __has_include(<substrate.h>)
#import <substrate.h>
#else
extern void MSHookMessageEx(Class _class, SEL message, IMP hook, IMP *old);
#endif

typedef id (*MFQQAvatarAsyncProviderIMP)(
    Class, SEL, id, int64_t, int64_t, int64_t, id);

typedef struct {
    const void *isa;
    int32_t flags;
    int32_t reserved;
    const void *invoke;
    const void *descriptor;
} MFQQAvatarBlockLiteral;

static int32_t const MFQQAvatarBlockHasCopyDispose = 1 << 25;
static int32_t const MFQQAvatarBlockHasSignature = 1 << 30;
static NSUInteger const MFQQAvatarBlockMaximumSignatureBytes = 160;
static NSUInteger const MFQQAvatarAsyncProviderMaximumEvidenceEvents = 32;

static MFQQAvatarAsyncProviderIMP MFQQAvatarAsyncProviderOriginal;
static _Atomic(uint_fast64_t) MFQQAvatarAsyncProviderSequence = 0;

@interface MFQQAvatarAsyncProviderPassiveProbe ()
@property (nonatomic, assign) BOOL installAttempted;
@property (nonatomic, assign) BOOL installed;
@end

static const void *MFQQAvatarAsyncNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static BOOL MFQQAvatarAsyncIMPEqual(IMP left, IMP right) {
    return left != NULL && right != NULL &&
        MFQQAvatarAsyncNormalizedIMP(left) ==
            MFQQAvatarAsyncNormalizedIMP(right);
}

static NSString *MFQQAvatarAsyncImplementationImage(IMP implementation) {
    const void *address = MFQQAvatarAsyncNormalizedIMP(implementation);
    Dl_info info = {0};
    if (address == NULL || dladdr(address, &info) == 0 ||
        info.dli_fname == NULL) {
        return @"";
    }
    NSString *imagePath = [NSString stringWithUTF8String:info.dli_fname];
    return imagePath.lastPathComponent ?: @"";
}

static Class MFQQAvatarAsyncDirectMethodOwner(Class candidateClass,
                                               SEL selector) {
    for (Class current = candidateClass;
         current != Nil;
         current = class_getSuperclass(current)) {
        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(current, &methodCount);
        BOOL found = NO;
        for (unsigned int index = 0; index < methodCount; index += 1) {
            if (method_getName(methods[index]) == selector) {
                found = YES;
                break;
            }
        }
        free(methods);
        if (found) {
            return current;
        }
    }
    return Nil;
}

static BOOL MFQQAvatarBlockSignatureBytesAreSafe(const char *signature,
                                                  NSUInteger length) {
    if (signature == NULL || length == 0 ||
        length > MFQQAvatarBlockMaximumSignatureBytes) {
        return NO;
    }
    for (NSUInteger index = 0; index < length; index += 1) {
        unsigned char value = (unsigned char)signature[index];
        if (value < 0x20 || value > 0x7e) {
            return NO;
        }
    }
    return YES;
}

static NSDictionary<NSString *, id> *
MFQQAvatarAsyncInspectBlock(id block) {
    NSString *blockClass = block == nil ? @"" :
        NSStringFromClass([block class]);
    BOOL blockPresent = block != nil;
    BOOL blockClassAccepted = blockPresent &&
        [blockClass rangeOfString:@"Block"].location != NSNotFound;
    BOOL invokePresent = NO;
    BOOL hasSignature = NO;
    BOOL signatureValid = NO;
    int32_t flags = 0;
    NSString *signatureValue = @"";
    NSUInteger signatureLength = 0;
    if (blockClassAccepted) {
        const MFQQAvatarBlockLiteral *literal =
            (__bridge const MFQQAvatarBlockLiteral *)block;
        flags = literal->flags;
        invokePresent = literal->invoke != NULL;
        hasSignature =
            (flags & MFQQAvatarBlockHasSignature) != 0;
        if (hasSignature && literal->descriptor != NULL) {
            const uint8_t *cursor = literal->descriptor;
            const uintptr_t *descriptorHeader =
                (const uintptr_t *)(const void *)cursor;
            uintptr_t blockSize = descriptorHeader[1];
            BOOL blockSizeValid =
                blockSize >= sizeof(MFQQAvatarBlockLiteral) &&
                blockSize <= 4096;
            cursor += sizeof(uintptr_t) * 2;
            if ((flags & MFQQAvatarBlockHasCopyDispose) != 0) {
                cursor += sizeof(const void *) * 2;
            }
            const char *signature =
                *(const char * const *)(const void *)cursor;
            signatureLength = signature == NULL ? 0 :
                strnlen(signature,
                    MFQQAvatarBlockMaximumSignatureBytes + 1);
            if (blockSizeValid &&
                MFQQAvatarBlockSignatureBytesAreSafe(
                    signature, signatureLength)) {
                NSString *decoded = [[NSString alloc]
                    initWithBytes:signature
                           length:signatureLength
                         encoding:NSUTF8StringEncoding];
                if (decoded.length == signatureLength) {
                    signatureValue = decoded;
                    signatureValid = YES;
                }
            }
        }
    }
    return @{
        @"blockPresent": @(blockPresent),
        @"blockClassAccepted": @(blockClassAccepted),
        @"blockClass": blockClass,
        @"flags": @((uint32_t)flags),
        @"invokePresent": @(invokePresent),
        @"hasSignature": @(hasSignature),
        @"signatureValid": @(signatureValid),
        @"signatureLength": @(signatureLength),
        @"signature": signatureValue,
    };
}

#if defined(MF_QQ_AVATAR_ASYNC_PASSIVE_TESTING)
NSDictionary<NSString *, id> *
MFQQAvatarAsyncProviderBlockMetadata(id block) {
    return MFQQAvatarAsyncInspectBlock(block);
}
#endif

static id MFQQAvatarAsyncProviderHook(Class receiver,
                                      SEL selector,
                                      id identity,
                                      int64_t type,
                                      int64_t size,
                                      int64_t shape,
                                      id completion) {
    uint64_t sequence = atomic_fetch_add_explicit(
        &MFQQAvatarAsyncProviderSequence, 1, memory_order_relaxed) + 1;
    BOOL logEvidence = sequence <=
        MFQQAvatarAsyncProviderMaximumEvidenceEvents;
    if (logEvidence) {
        NSDictionary<NSString *, id> *metadata =
            MFQQAvatarAsyncInspectBlock(completion);
        NSLog(@"[MeiFlow] qq-avatar-async-passive event=invoked sequence=%llu blockPresent=%d blockClassAccepted=%d blockClass=%@ flags=0x%x invokePresent=%d hasSignature=%d signatureValid=%d signatureLength=%lu signature=%@ main=%d bounded=1 maxEvents=32 observerOnly=1 versionRead=0 offsetGated=0 identityLogged=0 avatarBytesLogged=0 completionInvokedByProbe=0 selectorInvokedByProbe=0 businessBehaviorMutated=0",
              (unsigned long long)sequence,
              [metadata[@"blockPresent"] boolValue],
              [metadata[@"blockClassAccepted"] boolValue],
              metadata[@"blockClass"],
              [metadata[@"flags"] unsignedIntValue],
              [metadata[@"invokePresent"] boolValue],
              [metadata[@"hasSignature"] boolValue],
              [metadata[@"signatureValid"] boolValue],
              (unsigned long)[metadata[@"signatureLength"]
                  unsignedIntegerValue],
              metadata[@"signature"],
              NSThread.isMainThread);
    }
    id result = MFQQAvatarAsyncProviderOriginal(
        receiver, selector, identity, type, size, shape, completion);
    if (logEvidence) {
        NSLog(@"[MeiFlow] qq-avatar-async-passive event=forwarded sequence=%llu originalForwarded=1 returnValueInspected=0 bounded=1 maxEvents=32 observerOnly=1 versionRead=0 offsetGated=0 identityLogged=0 avatarBytesLogged=0 completionInvokedByProbe=0 selectorInvokedByProbe=0 businessBehaviorMutated=0",
              (unsigned long long)sequence);
    }
    return result;
}

@implementation MFQQAvatarAsyncProviderPassiveProbe

+ (instancetype)sharedProbe {
    static MFQQAvatarAsyncProviderPassiveProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFQQAvatarAsyncProviderPassiveProbe new];
    });
    return probe;
}

- (void)installIfPossible {
    NSAssert(NSThread.isMainThread,
             @"QQ avatar async provider hook installs on main.");
    if (self.installAttempted || self.installed) {
        return;
    }
    Class serviceClass = NSClassFromString(
        @"_TtC9ProAvatar16ProAvatarService");
    Class serviceMetaClass = object_getClass(serviceClass);
    if (serviceClass == Nil || serviceMetaClass == Nil) {
        NSLog(@"[MeiFlow] qq-avatar-async-passive event=install-deferred owner=ProAvatar.ProAvatarService classAvailable=%d metaClassAvailable=%d installAttempted=0 observerOnly=1 versionRead=0 offsetGated=0 identityLogged=0 avatarBytesLogged=0 completionInvokedByProbe=0 selectorInvokedByProbe=0 businessBehaviorMutated=0",
              serviceClass != Nil, serviceMetaClass != Nil);
        return;
    }
    self.installAttempted = YES;
    SEL selector = NSSelectorFromString(
        @"loadAvatarImageWithIdentity:type:size:shape:completeBlock:");
    Method method = class_getInstanceMethod(serviceMetaClass, selector);
    const char *types = method == NULL ? NULL :
        method_getTypeEncoding(method);
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    BOOL methodPresent = method != NULL;
    BOOL directOwnerMatches = methodPresent &&
        MFQQAvatarAsyncDirectMethodOwner(serviceMetaClass, selector) ==
            serviceMetaClass;
    BOOL typeMatches = types != NULL &&
        strcmp(types, "@56@0:8@16q24q32q40@?48") == 0;
    BOOL argumentCountMatches = methodPresent &&
        method_getNumberOfArguments(method) == 7;
    BOOL imageMatches =
        [MFQQAvatarAsyncImplementationImage(implementation)
            isEqualToString:@"QQ"];
    BOOL admitted = methodPresent && directOwnerMatches && typeMatches &&
        argumentCountMatches && imageMatches && implementation != NULL;
    if (admitted) {
        MFQQAvatarAsyncProviderOriginal =
            (MFQQAvatarAsyncProviderIMP)implementation;
        IMP returnedOriginal = NULL;
        MSHookMessageEx(serviceMetaClass, selector,
            (IMP)MFQQAvatarAsyncProviderHook, &returnedOriginal);
        if (returnedOriginal != NULL) {
            MFQQAvatarAsyncProviderOriginal =
                (MFQQAvatarAsyncProviderIMP)returnedOriginal;
        }
        Method installedMethod = class_getInstanceMethod(
            serviceMetaClass, selector);
        IMP installedImplementation = installedMethod == NULL ? NULL :
            method_getImplementation(installedMethod);
        self.installed = MFQQAvatarAsyncIMPEqual(
                installedImplementation,
                (IMP)MFQQAvatarAsyncProviderHook) &&
            MFQQAvatarAsyncIMPEqual(
                (IMP)MFQQAvatarAsyncProviderOriginal,
                implementation);
    }
    NSLog(@"[MeiFlow] qq-avatar-async-passive event=installed owner=ProAvatar.ProAvatarService classMethod=1 methodPresent=%d directOwnerMatches=%d typeMatches=%d argumentCountMatches=%d imageMatches=%d admitted=%d installed=%d expectedArguments=7 expectedTypes=@56@0:8@16q24q32q40@?48 main=%d observerOnly=1 versionRead=0 offsetGated=0 identityLogged=0 avatarBytesLogged=0 completionInvokedByProbe=0 selectorInvokedByProbe=0 businessBehaviorMutated=0",
          methodPresent, directOwnerMatches, typeMatches,
          argumentCountMatches, imageMatches, admitted, self.installed,
          NSThread.isMainThread);
}

@end
