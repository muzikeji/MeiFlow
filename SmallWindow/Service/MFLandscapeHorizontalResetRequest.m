#import "MFLandscapeHorizontalResetRequest.h"

#import "Runtime/MFConstants.h"
#import "Runtime/MFLandscapeHorizontalReset.h"

NSString * const MFLandscapeHorizontalResetRequestKey = @"LandscapeHorizontalResetRequest";
NSString * const MFLandscapeHorizontalResetResultKey = @"LandscapeHorizontalResetResult";

static void MFLandscapeHorizontalResetRequested(__unused CFNotificationCenterRef center, void *observer,
                                                __unused CFNotificationName name, __unused const void *object,
                                                __unused CFDictionaryRef userInfo) {
    MFLandscapeHorizontalResetRequest *request = (__bridge MFLandscapeHorizontalResetRequest *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{ [request handleRequest]; });
}

@interface MFLandscapeHorizontalResetRequest ()
@property (nonatomic, copy) NSString *domain;
@property (nonatomic, copy, nullable) BOOL (^floatingActive)(void);
@property (nonatomic, copy, readwrite, nullable) NSString *pendingIdentifier;
@property (nonatomic, assign) BOOL runScheduled;
@end

@implementation MFLandscapeHorizontalResetRequest

+ (instancetype)sharedRequest {
    static MFLandscapeHorizontalResetRequest *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[self alloc] initWithDomain:MF_NS(MF_PREFERENCES_DOMAIN)];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        (__bridge const void *)shared, MFLandscapeHorizontalResetRequested,
                                        CFSTR(MF_NOTIFY_LANDSCAPE_HORIZONTAL_RESET_REQUEST), NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
    });
    return shared;
}

- (instancetype)initWithDomain:(NSString *)domain {
    self = [super init];
    if (self != nil) {
        _domain = [domain copy] ?: @"";
        _settleDelay = 0.3;
    }
    return self;
}

- (id)copyValueForKey:(NSString *)key {
    return CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                       (__bridge CFStringRef)self.domain));
}

- (BOOL)isFloatingActive {
    return self.floatingActive != nil && self.floatingActive();
}

- (void)startWithFloatingActive:(BOOL (^)(void))floatingActive {
    NSAssert(NSThread.isMainThread, @"Landscape reset requests belong to SpringBoard main");
    self.floatingActive = floatingActive;
    [self handleRequest];
}

- (void)handleRequest {
    NSAssert(NSThread.isMainThread, @"Landscape reset requests belong to SpringBoard main");
    CFPreferencesAppSynchronize((__bridge CFStringRef)self.domain);
    NSString *identifier = [self copyValueForKey:MFLandscapeHorizontalResetRequestKey];
    if (![identifier isKindOfClass:NSString.class] || identifier.length == 0 || identifier.length > 64) return;
    NSDictionary *result = [self copyValueForKey:MFLandscapeHorizontalResetResultKey];
    BOOL answered = [result isKindOfClass:NSDictionary.class] &&
        [result[@"requestIdentifier"] isEqual:identifier] && ![result[@"status"] isEqual:@"pending"];
    if (answered || [identifier isEqualToString:self.pendingIdentifier ?: @""]) {
        [self runPendingIfIdle];
        return;
    }
    self.pendingIdentifier = identifier;
    NSLog(@"[MeiFlow] landscape-horizontal-reset stage=requested floatingActive=%d", [self isFloatingActive]);
    [self runPendingIfIdle];
}

- (void)runPendingIfIdle {
    if (self.pendingIdentifier == nil) return;
    if ([self isFloatingActive]) {
        [self publishStatus:@"pending" removedCount:0 reason:@"floating-window-open"];
        return;
    }
    if (self.runScheduled) return;
    self.runScheduled = YES;
    void (^run)(void) = ^{
        self.runScheduled = NO;
        if (self.pendingIdentifier == nil) return;
        if ([self isFloatingActive]) {
            [self publishStatus:@"pending" removedCount:0 reason:@"floating-window-open"];
            return;
        }
        NSDictionary *reset = MFResetLandscapeHorizontalPosition((__bridge CFStringRef)self.domain);
        NSUInteger removed = [reset[@"removedCount"] unsignedIntegerValue];
        NSString *status = ![reset[@"success"] boolValue] ? @"failed" : removed == 0 ? @"already-default" : @"completed";
        [self publishStatus:status removedCount:removed reason:reset[@"reason"] ?: @""];
        self.pendingIdentifier = nil;
    };
    if (self.settleDelay <= 0) {
        run();
    } else {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(self.settleDelay * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), run);
    }
}

- (void)publishStatus:(NSString *)status removedCount:(NSUInteger)removed reason:(NSString *)reason {
    NSDictionary *previous = [self copyValueForKey:MFLandscapeHorizontalResetResultKey];
    if ([status isEqualToString:@"pending"] && [previous isKindOfClass:NSDictionary.class] &&
        [previous[@"requestIdentifier"] isEqual:self.pendingIdentifier] && [previous[@"status"] isEqual:@"pending"]) {
        return;
    }
    NSDictionary *result = @{@"requestIdentifier": self.pendingIdentifier ?: @"", @"status": status,
                             @"removedCount": @(removed), @"reason": reason ?: @"", @"at": NSDate.date};
    CFPreferencesSetAppValue((__bridge CFStringRef)MFLandscapeHorizontalResetResultKey,
                             (__bridge CFPropertyListRef)result, (__bridge CFStringRef)self.domain);
    BOOL synced = CFPreferencesAppSynchronize((__bridge CFStringRef)self.domain);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR(MF_NOTIFY_LANDSCAPE_HORIZONTAL_RESET_STATUS), NULL, NULL, true);
    NSLog(@"[MeiFlow] landscape-horizontal-reset stage=%@ removedCount=%lu reason=%@ synced=%d",
          status, (unsigned long)removed, reason ?: @"", synced);
}

@end
