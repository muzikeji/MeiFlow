#import "MFQQAIOFactoryContextMetadataProbe.h"

#import <dlfcn.h>
#import <objc/runtime.h>

#include <math.h>

static NSUInteger const MFQQAIOFactoryMaximumMethodsPerClass = 512;
static NSUInteger const MFQQAIOFactoryMaximumPropertiesPerClass = 256;
static NSUInteger const MFQQAIOFactoryMaximumIvarsPerClass = 256;

static NSArray<NSString *> *MFQQAIOFactoryTargetClasses(void) {
    return @[
        @"QQAIOOpenService",
        @"QQNTAIOGenerateService",
        @"QQAIOViewControllerExBuilder",
        @"QQAIOBizViewControllerRouter",
        @"QQAIOBizViewControllerRouterProxy",
        @"AIOServiceImpl",
        @"AIOChatServiceRegister",
        @"GroupAIOChatServiceRegister",
        @"NTAIOHandlerBuildersProtocolServiceRegister",
    ];
}

static NSDictionary<NSString *, id> *MFQQAIOFactoryMethodMetadata(
    Method method
) {
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    Dl_info info = {0};
    BOOL imageResolved = implementation != NULL &&
        dladdr((const void *)implementation, &info) != 0 &&
        info.dli_fname != NULL && info.dli_fbase != NULL;
    NSString *image = imageResolved ?
        [[[NSString alloc] initWithUTF8String:info.dli_fname]
            lastPathComponent] : @"";
    uintptr_t offset = imageResolved ?
        (uintptr_t)implementation - (uintptr_t)info.dli_fbase : 0;
    const char *types = method == NULL ? NULL :
        method_getTypeEncoding(method);
    return @{
        @"types": types == NULL ? @"" :
            [NSString stringWithUTF8String:types],
        @"arguments": @(method == NULL ? 0 :
            method_getNumberOfArguments(method)),
        @"image": image ?: @"",
        @"imageResolved": @(imageResolved),
        @"offset": @(offset),
    };
}

static NSUInteger MFQQAIOFactoryEmitMethods(Class owner,
                                             Class methodClass,
                                             BOOL classMethod) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(methodClass, &count);
    NSUInteger emitted = MIN((NSUInteger)count,
        MFQQAIOFactoryMaximumMethodsPerClass);
    for (NSUInteger index = 0; index < emitted; index += 1) {
        Method method = methods[index];
        NSDictionary<NSString *, id> *metadata =
            MFQQAIOFactoryMethodMetadata(method);
        NSLog(@"[MeiFlow] qq-aio-factory-metadata event=method owner=%@ classMethod=%d selector=%@ types=%@ arguments=%@ image=%@ imageResolved=%d offset=%@ directOwner=1 metadataOnly=1 selectorInvoked=0 receiverRead=0 navigationMutated=0 identityLogged=0",
              NSStringFromClass(owner), classMethod,
              NSStringFromSelector(method_getName(method)),
              metadata[@"types"], metadata[@"arguments"], metadata[@"image"],
              [metadata[@"imageResolved"] boolValue], metadata[@"offset"]);
    }
    NSLog(@"[MeiFlow] qq-aio-factory-metadata event=method-summary owner=%@ classMethod=%d total=%u emitted=%lu truncated=%d metadataOnly=1 selectorInvoked=0 receiverRead=0 navigationMutated=0 identityLogged=0",
          NSStringFromClass(owner), classMethod, count,
          (unsigned long)emitted, emitted < count);
    free(methods);
    return emitted;
}

static NSUInteger MFQQAIOFactoryEmitProperties(Class owner) {
    unsigned int count = 0;
    objc_property_t *properties = class_copyPropertyList(owner, &count);
    NSUInteger emitted = MIN((NSUInteger)count,
        MFQQAIOFactoryMaximumPropertiesPerClass);
    for (NSUInteger index = 0; index < emitted; index += 1) {
        objc_property_t property = properties[index];
        const char *name = property_getName(property);
        const char *attributes = property_getAttributes(property);
        NSLog(@"[MeiFlow] qq-aio-factory-metadata event=property owner=%@ name=%@ attributes=%@ metadataOnly=1 selectorInvoked=0 receiverRead=0 navigationMutated=0 identityLogged=0",
              NSStringFromClass(owner),
              name == NULL ? @"" : [NSString stringWithUTF8String:name],
              attributes == NULL ? @"" :
                  [NSString stringWithUTF8String:attributes]);
    }
    NSLog(@"[MeiFlow] qq-aio-factory-metadata event=property-summary owner=%@ total=%u emitted=%lu truncated=%d metadataOnly=1 selectorInvoked=0 receiverRead=0 navigationMutated=0 identityLogged=0",
          NSStringFromClass(owner), count, (unsigned long)emitted,
          emitted < count);
    free(properties);
    return emitted;
}

static NSUInteger MFQQAIOFactoryEmitIvars(Class owner) {
    unsigned int count = 0;
    Ivar *ivars = class_copyIvarList(owner, &count);
    NSUInteger emitted = MIN((NSUInteger)count,
        MFQQAIOFactoryMaximumIvarsPerClass);
    for (NSUInteger index = 0; index < emitted; index += 1) {
        Ivar ivar = ivars[index];
        const char *name = ivar_getName(ivar);
        const char *types = ivar_getTypeEncoding(ivar);
        NSLog(@"[MeiFlow] qq-aio-factory-metadata event=ivar owner=%@ name=%@ types=%@ metadataOnly=1 selectorInvoked=0 receiverRead=0 navigationMutated=0 identityLogged=0",
              NSStringFromClass(owner),
              name == NULL ? @"" : [NSString stringWithUTF8String:name],
              types == NULL ? @"" : [NSString stringWithUTF8String:types]);
    }
    NSLog(@"[MeiFlow] qq-aio-factory-metadata event=ivar-summary owner=%@ total=%u emitted=%lu truncated=%d metadataOnly=1 selectorInvoked=0 receiverRead=0 navigationMutated=0 identityLogged=0",
          NSStringFromClass(owner), count, (unsigned long)emitted,
          emitted < count);
    free(ivars);
    return emitted;
}

@interface MFQQAIOFactoryContextMetadataProbe ()
@property (nonatomic, assign) BOOL started;
@end

@implementation MFQQAIOFactoryContextMetadataProbe

+ (instancetype)sharedProbe {
    static MFQQAIOFactoryContextMetadataProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFQQAIOFactoryContextMetadataProbe new];
    });
    return probe;
}

- (void)startOneShot {
    @synchronized (self) {
        if (self.started) {
            return;
        }
        self.started = YES;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @autoreleasepool {
            NSDate *startedAt = [NSDate date];
            NSUInteger available = 0;
            NSUInteger methods = 0;
            NSUInteger properties = 0;
            NSUInteger ivars = 0;
            for (NSString *className in MFQQAIOFactoryTargetClasses()) {
                Class owner = NSClassFromString(className);
                BOOL classAvailable = owner != Nil;
                NSLog(@"[MeiFlow] qq-aio-factory-metadata event=class owner=%@ available=%d superclass=%@ metadataOnly=1 selectorInvoked=0 receiverRead=0 navigationMutated=0 identityLogged=0",
                      className, classAvailable,
                      classAvailable && class_getSuperclass(owner) != Nil ?
                          NSStringFromClass(class_getSuperclass(owner)) : @"");
                if (!classAvailable) {
                    continue;
                }
                available += 1;
                methods += MFQQAIOFactoryEmitMethods(owner, owner, NO);
                methods += MFQQAIOFactoryEmitMethods(
                    owner, object_getClass(owner), YES);
                properties += MFQQAIOFactoryEmitProperties(owner);
                ivars += MFQQAIOFactoryEmitIvars(owner);
            }
            NSTimeInterval duration = -[startedAt timeIntervalSinceNow];
            NSLog(@"[MeiFlow] qq-aio-factory-metadata event=summary requested=9 available=%lu methods=%lu properties=%lu ivars=%lu durationMs=%ld bounded=1 metadataOnly=1 selectorInvoked=0 receiverRead=0 navigationMutated=0 identityLogged=0",
                  (unsigned long)available, (unsigned long)methods,
                  (unsigned long)properties, (unsigned long)ivars,
                  (long)llround(duration * 1000.0));
        }
    });
}

@end
