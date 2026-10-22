#import "MFWeChatAvatarProvider.h"
#import "MFWeChatAvatarCachePolicy.h"
#import "../Shared/MFQuickReplyPlatform.h"
#import "../Shared/MFQuickReplyLimits.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static NSString * const MFWeChatAvatarContactClassName = @"CContact";
static NSString * const MFWeChatAvatarBaseContactClassName = @"CBaseContact";
static NSString * const MFWeChatAvatarSelectorName = @"getContactHeadImage";
static const char * const MFWeChatAvatarExpectedTypes = "@16@0:8";
static unsigned int const MFWeChatAvatarExpectedArgumentCount = 2;
static CGFloat const MFWeChatAvatarEncodedSide = 96.0;
typedef id (*MFWeChatAvatarGetterIMP)(id, SEL);

@interface MFWeChatAvatarProviderResult ()

@property (nonatomic, assign, readwrite) BOOL contractMatched;
@property (nonatomic, assign, readwrite) BOOL privateInvocationPerformed;
@property (nonatomic, assign, readwrite) BOOL avatarAccepted;
@property (nonatomic, assign, readwrite) BOOL cacheHit;
@property (nonatomic, assign, readwrite)
    MFWeChatAvatarCacheDecision cacheDecision;
@property (nonatomic, copy, readwrite, nullable) NSData *avatarData;
@property (nonatomic, assign, readwrite) NSUInteger sourcePixelWidth;
@property (nonatomic, assign, readwrite) NSUInteger sourcePixelHeight;
@property (nonatomic, assign, readwrite) MFWeChatAvatarProviderReason reason;

@end

@implementation MFWeChatAvatarProviderResult
@end

@interface MFWeChatAvatarCacheEntry : NSObject
@property (nonatomic, weak, nullable) UIImage *sourceImage;
@property (nonatomic, assign) uintptr_t sourceCGImageIdentity;
@property (nonatomic, copy) NSData *avatarData;
@end

@implementation MFWeChatAvatarCacheEntry
@end

@interface MFWeChatAvatarProviderCache ()
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFWeChatAvatarCacheEntry *> *entries;
@end

static MFWeChatAvatarProviderResult *MFWeChatAvatarFailure(
    MFWeChatAvatarProviderReason reason
) {
    MFWeChatAvatarProviderResult *result =
        [MFWeChatAvatarProviderResult new];
    result.reason = reason;
    return result;
}

static const void *MFWeChatAvatarNormalizedImplementation(
    IMP implementation
) {
    if (implementation == NULL) {
        return NULL;
    }
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static NSData *MFWeChatAvatarEncodedData(UIImage *image) {
    CGImageRef cgImage = image.CGImage;
    if (cgImage == NULL || CGImageGetWidth(cgImage) == 0 ||
        CGImageGetHeight(cgImage) == 0) {
        return nil;
    }
    CGSize sourceSize = image.size;
    if (sourceSize.width <= 0.0 || sourceSize.height <= 0.0) {
        sourceSize = CGSizeMake((CGFloat)CGImageGetWidth(cgImage),
                                (CGFloat)CGImageGetHeight(cgImage));
    }
    CGFloat scale = MAX(MFWeChatAvatarEncodedSide / sourceSize.width,
                        MFWeChatAvatarEncodedSide / sourceSize.height);
    CGSize drawSize = CGSizeMake(sourceSize.width * scale,
                                 sourceSize.height * scale);
    CGRect drawRect = CGRectMake((MFWeChatAvatarEncodedSide -
                                  drawSize.width) * 0.5,
                                 (MFWeChatAvatarEncodedSide -
                                  drawSize.height) * 0.5,
                                 drawSize.width,
                                 drawSize.height);
    UIGraphicsBeginImageContextWithOptions(
        CGSizeMake(MFWeChatAvatarEncodedSide, MFWeChatAvatarEncodedSide),
        YES,
        1.0
    );
    [image drawInRect:drawRect];
    UIImage *normalized = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (normalized == nil) {
        return nil;
    }
    NSData *data = UIImageJPEGRepresentation(normalized, 0.84);
    if (data.length > MFQuickReplyAvatarByteLimit) {
        data = UIImageJPEGRepresentation(normalized, 0.68);
    }
    return data;
}

static MFWeChatAvatarProviderResult *
MFWeChatCopyConversationAvatarUsingCache(
    id conversationObject,
    IMP admittedImplementation,
    MFWeChatAvatarProviderCache *cache,
    NSString *cacheKey
) {
    if (!NSThread.isMainThread) {
        return MFWeChatAvatarFailure(
            MFWeChatAvatarProviderReasonWrongExecutionContext);
    }
    if (!MFQuickReplyCurrentProcessMatchesPlatform(
            MFQuickReplyPlatformWeChat)) {
        return MFWeChatAvatarFailure(
            MFWeChatAvatarProviderReasonHostMismatch);
    }
    Class contactClass = NSClassFromString(MFWeChatAvatarContactClassName);
    Class baseClass = NSClassFromString(MFWeChatAvatarBaseContactClassName);
    SEL selector = NSSelectorFromString(MFWeChatAvatarSelectorName);
    if (contactClass == Nil || baseClass == Nil || selector == NULL ||
        admittedImplementation == NULL || conversationObject == nil ||
        object_getClass(conversationObject) != contactClass ||
        ![conversationObject isKindOfClass:baseClass]) {
        return MFWeChatAvatarFailure(
            MFWeChatAvatarProviderReasonReceiverMismatch);
    }
    Method method = class_getInstanceMethod(contactClass, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    IMP dispatchImplementation = class_getMethodImplementation(
        contactClass, selector);
    if (method == NULL || types == NULL ||
        strcmp(types, MFWeChatAvatarExpectedTypes) != 0 ||
        method_getNumberOfArguments(method) !=
            MFWeChatAvatarExpectedArgumentCount ||
        MFWeChatAvatarNormalizedImplementation(dispatchImplementation) !=
            MFWeChatAvatarNormalizedImplementation(admittedImplementation)) {
        return MFWeChatAvatarFailure(
            MFWeChatAvatarProviderReasonImplementationMismatch);
    }
    MFWeChatAvatarProviderResult *result =
        [MFWeChatAvatarProviderResult new];
    result.contractMatched = YES;
    result.privateInvocationPerformed = YES;
    @try {
        id value = ((MFWeChatAvatarGetterIMP)(void *)admittedImplementation)(
            conversationObject, selector);
        if (![value isKindOfClass:UIImage.class]) {
            result.reason = MFWeChatAvatarProviderReasonResultMismatch;
            return result;
        }
        UIImage *image = value;
        CGImageRef cgImage = image.CGImage;
        if (cgImage == NULL || CGImageGetWidth(cgImage) == 0 ||
            CGImageGetHeight(cgImage) == 0) {
            result.reason = MFWeChatAvatarProviderReasonResultMismatch;
            return result;
        }
        result.sourcePixelWidth = CGImageGetWidth(cgImage);
        result.sourcePixelHeight = CGImageGetHeight(cgImage);
        BOOL cacheEligible = cache != nil && cacheKey.length > 0 &&
            cacheKey.length <= 256;
        MFWeChatAvatarCacheEntry *entry = cacheEligible ?
            cache.entries[cacheKey] : nil;
        UIImage *cachedSourceImage = entry.sourceImage;
        MFWeChatAvatarCacheDecision cacheDecision =
            MFWeChatAvatarCacheDecisionMake(
                (MFWeChatAvatarCacheReuseInput){
                .entryPresent = entry != nil,
                .cachedSourceAlive = cachedSourceImage != nil,
                .cachedImageIdentity =
                    (uintptr_t)(__bridge const void *)cachedSourceImage,
                .currentImageIdentity =
                    (uintptr_t)(__bridge const void *)image,
                .cachedCGImageIdentity = entry.sourceCGImageIdentity,
                .currentCGImageIdentity = (uintptr_t)cgImage,
                .cachedAvatarByteCount = entry.avatarData.length,
                .maximumAvatarByteCount =
                    MFQuickReplyAvatarByteLimit,
            });
        result.cacheDecision = cacheDecision;
        BOOL canReuse =
            cacheDecision == MFWeChatAvatarCacheDecisionHitExactImage ||
            cacheDecision == MFWeChatAvatarCacheDecisionHitSharedCGImage;
        if (canReuse) {
            result.avatarData = entry.avatarData;
            result.avatarAccepted = YES;
            result.cacheHit = YES;
            result.reason = MFWeChatAvatarProviderReasonNone;
            return result;
        }
        NSData *avatarData = MFWeChatAvatarEncodedData(image);
        if (avatarData.length == 0 ||
            avatarData.length > MFQuickReplyAvatarByteLimit) {
            result.reason = avatarData.length == 0 ?
                MFWeChatAvatarProviderReasonEncodingFailed :
                MFWeChatAvatarProviderReasonPayloadTooLarge;
            return result;
        }
        if (cacheEligible) {
            MFWeChatAvatarCacheEntry *nextEntry =
                [MFWeChatAvatarCacheEntry new];
            nextEntry.sourceImage = image;
            nextEntry.sourceCGImageIdentity = (uintptr_t)cgImage;
            nextEntry.avatarData = avatarData;
            cache.entries[cacheKey] = nextEntry;
        }
        result.avatarData = avatarData;
        result.avatarAccepted = YES;
        result.reason = MFWeChatAvatarProviderReasonNone;
        return result;
    } @catch (__unused NSException *exception) {
        result.reason = MFWeChatAvatarProviderReasonInvocationException;
        return result;
    }
}

@implementation MFWeChatAvatarProviderCache

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _entries = [NSMutableDictionary dictionary];
    }
    return self;
}

- (MFWeChatAvatarProviderResult *)avatarForConversationObject:
        (id)conversationObject
                                  admittedImplementation:
        (IMP)admittedImplementation
                                                cacheKey:
        (NSString *)cacheKey {
    return MFWeChatCopyConversationAvatarUsingCache(
        conversationObject, admittedImplementation, self, cacheKey);
}

- (NSUInteger)retainOnlyCacheKeys:(NSSet<NSString *> *)cacheKeys {
    if (!NSThread.isMainThread ||
        ![cacheKeys isKindOfClass:NSSet.class]) {
        return 0;
    }
    NSUInteger removed = 0;
    for (NSString *key in self.entries.allKeys.copy) {
        if ([cacheKeys containsObject:key]) {
            continue;
        }
        [self.entries removeObjectForKey:key];
        removed += 1;
    }
    return removed;
}

@end


MFWeChatAvatarProviderResult *
MFWeChatCopyConversationAvatarUsingImplementation(
    id conversationObject,
    IMP admittedImplementation
) {
    return MFWeChatCopyConversationAvatarUsingCache(
        conversationObject, admittedImplementation, nil, @"");
}
