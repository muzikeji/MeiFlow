#import "MFScenePresentationLease.h"
#import "Runtime/MFLiveObjects.h"

#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

static NSErrorDomain const MFScenePresentationLeaseErrorDomain =
    @"com.xcode.meiflow.scene-presentation-lease";

static BOOL MFScenePresentationLeaseSendVoid(id receiver,
                                              NSString *selectorName,
                                              NSError **error) {
    SEL selector = NSSelectorFromString(selectorName);
    Method method = receiver == nil ? NULL :
        class_getInstanceMethod([receiver class], selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    if (types == NULL || strcmp(types, "v16@0:8") != 0) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:
                MFScenePresentationLeaseErrorDomain
                code:1
                userInfo:@{NSLocalizedDescriptionKey:
                    @"The presenter lifecycle ABI did not match v16@0:8.",
                    @"selector": selectorName ?: @""}];
        }
        return NO;
    }
    @try {
        void (*sendVoid)(id, SEL) = (void *)objc_msgSend;
        sendVoid(receiver, selector);
        return YES;
    } @catch (NSException *exception) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:
                MFScenePresentationLeaseErrorDomain
                code:2
                userInfo:@{
                    NSLocalizedDescriptionKey:
                        @"The presenter lifecycle call raised an exception.",
                    @"selector": selectorName ?: @"",
                    @"exceptionName": exception.name ?: @"",
                    @"exceptionReason": exception.reason ?: @""
                }];
        }
        return NO;
    }
}

@interface MFScenePresentationLease ()

@property (nonatomic, strong, readwrite) id scene;
@property (nonatomic, strong, readwrite) id presenter;
@property (nonatomic, strong, readwrite) UIView *presentationView;
@property (nonatomic, assign, readwrite) uint32_t contextIdentifier;
@property (nonatomic, assign, readwrite, getter=isActive) BOOL active;

@end

@implementation MFScenePresentationLease
MF_LIVE_OBJECTS_TRACK(MFScenePresentationLease)

- (instancetype)initWithScene:(id)scene
                     presenter:(id)presenter
              presentationView:(UIView *)presentationView
             contextIdentifier:(uint32_t)contextIdentifier {
    NSParameterAssert(scene != nil);
    NSParameterAssert(presenter != nil);
    NSParameterAssert(presentationView != nil);
    self = [super init];
    if (self != nil) {
        _scene = scene;
        _presenter = presenter;
        _presentationView = presentationView;
        _contextIdentifier = contextIdentifier;
        _active = YES;
    }
    return self;
}

- (BOOL)invalidateWithError:(NSError **)error {
    if (!NSThread.isMainThread) {
        __block BOOL result = NO;
        __block NSError *blockError = nil;
        dispatch_sync(dispatch_get_main_queue(), ^{
            result = [self invalidateWithError:&blockError];
        });
        if (error != NULL) {
            *error = blockError;
        }
        return result;
    }
    if (!self.active) {
        return YES;
    }
    [self.presentationView removeFromSuperview];
    NSError *firstError = nil;
    BOOL deactivated = MFScenePresentationLeaseSendVoid(
        self.presenter, @"deactivate", &firstError);
    NSError *invalidateError = nil;
    BOOL invalidated = MFScenePresentationLeaseSendVoid(
        self.presenter, @"invalidate", &invalidateError);
    if (error != NULL) {
        *error = firstError ?: invalidateError;
    }
    if (deactivated && invalidated) {
        self.active = NO;
        self.presentationView = nil;
        self.presenter = nil;
        self.scene = nil;
    }
    return deactivated && invalidated;
}

- (NSDictionary<NSString *,id> *)diagnosticSnapshot {
    return @{
        @"active": @(self.active),
        @"contextIdentifier": @(self.contextIdentifier),
        @"sceneToken": self.scene == nil ? @"" :
            [NSString stringWithFormat:@"%p", (__bridge void *)self.scene],
        @"presenterToken": self.presenter == nil ? @"" :
            [NSString stringWithFormat:@"%p", (__bridge void *)self.presenter],
        @"presentationViewToken": self.presentationView == nil ? @"" :
            [NSString stringWithFormat:@"%p",
                (__bridge void *)self.presentationView],
        @"presentationViewBounds": self.presentationView == nil ? @"" :
            NSStringFromCGRect(self.presentationView.bounds)
    };
}

@end
