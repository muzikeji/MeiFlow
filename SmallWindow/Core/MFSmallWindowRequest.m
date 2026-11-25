#import "MFSmallWindowRequest.h"

NSString *MFSmallWindowRequestSourceName(MFSmallWindowRequestSource source) {
    switch (source) {
        case MFSmallWindowRequestSourceBarrage:
            return @"barrage";
        case MFSmallWindowRequestSourceNotificationAction:
            return @"notification-action";
        case MFSmallWindowRequestSourceEdgeGesture:
            return @"edge-gesture";
        case MFSmallWindowRequestSourceFloatingOrb:
            return @"floating-orb";
        case MFSmallWindowRequestSourceExternalApplication:
            return @"external-application";
        case MFSmallWindowRequestSourceFullscreenShrink:
            return @"fullscreen-shrink";
    }
    return @"unknown";
}

@implementation MFSmallWindowRequest

- (instancetype)initWithRequestIdentifier:(NSString *)requestIdentifier
                          bundleIdentifier:(NSString *)bundleIdentifier
                    conversationIdentifier:(NSString *)conversationIdentifier
                                    source:(MFSmallWindowRequestSource)source
                                 createdAt:(NSDate *)createdAt {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _requestIdentifier = [requestIdentifier copy];
    _bundleIdentifier = [bundleIdentifier copy];
    _conversationIdentifier = [conversationIdentifier copy];
    _source = source;
    _createdAt = [createdAt copy];
    return self;
}

- (BOOL)isValid {
    return self.requestIdentifier.length > 0 &&
        self.bundleIdentifier.length > 0 &&
        self.createdAt != nil;
}

@end

@implementation MFSmallWindowCloseRequest

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                        recordIdentifier:(NSString *)recordIdentifier
                       contextIdentifier:(NSString *)contextIdentifier
                                  reason:(NSString *)reason {
    self = [super init];
    if (self != nil) {
        _bundleIdentifier = [bundleIdentifier copy];
        _recordIdentifier = [recordIdentifier copy];
        _contextIdentifier = [contextIdentifier copy];
        _reason = [reason copy] ?: @"external-request";
    }
    return self;
}

- (BOOL)targetsBundleIdentifier:(NSString *)bundleIdentifier
               recordIdentifier:(NSString *)recordIdentifier
              contextIdentifier:(NSString *)contextIdentifier {
    return bundleIdentifier != nil && recordIdentifier != nil && contextIdentifier != nil &&
        [self.bundleIdentifier isEqualToString:bundleIdentifier] &&
        [self.recordIdentifier isEqualToString:recordIdentifier] &&
        [self.contextIdentifier isEqualToString:contextIdentifier];
}

@end

@implementation MFSmallWindowRoleRequest

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                        recordIdentifier:(NSString *)recordIdentifier
                       contextIdentifier:(NSString *)contextIdentifier
                                  action:(NSUInteger)action
               retiringContextIdentifier:(NSString *)retiringContextIdentifier {
    self = [super init];
    if (self != nil) {
        _bundleIdentifier = [bundleIdentifier copy];
        _recordIdentifier = [recordIdentifier copy];
        _contextIdentifier = [contextIdentifier copy];
        _action = action;
        _retiringContextIdentifier = [retiringContextIdentifier copy];
    }
    return self;
}

- (instancetype)requestRetiringContextIdentifier:(NSString *)retiringContextIdentifier {
    return [[MFSmallWindowRoleRequest alloc] initWithBundleIdentifier:self.bundleIdentifier
                                                     recordIdentifier:self.recordIdentifier
                                                    contextIdentifier:self.contextIdentifier
                                                               action:self.action
                                            retiringContextIdentifier:retiringContextIdentifier];
}

- (BOOL)targetsBundleIdentifier:(NSString *)bundleIdentifier
               recordIdentifier:(NSString *)recordIdentifier
              contextIdentifier:(NSString *)contextIdentifier {
    return bundleIdentifier != nil && recordIdentifier != nil && contextIdentifier != nil &&
        [self.bundleIdentifier isEqualToString:bundleIdentifier] &&
        [self.recordIdentifier isEqualToString:recordIdentifier] &&
        [self.contextIdentifier isEqualToString:contextIdentifier];
}

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return self;
}

@end

@implementation MFSmallWindowLauncherIntent

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                                  source:(MFSmallWindowRequestSource)source
                              anchorSide:(NSInteger)anchorSide
                         anchorSideValid:(BOOL)anchorSideValid
                              capturedAt:(NSDate *)capturedAt
                        intentGeneration:(NSUInteger)intentGeneration {
    self = [super init];
    if (self != nil) {
        _bundleIdentifier = [bundleIdentifier copy];
        _source = source;
        _anchorSide = anchorSide;
        _anchorSideValid = anchorSideValid;
        _capturedAt = [capturedAt copy];
        _intentGeneration = intentGeneration;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return self;
}

@end

@implementation MFSmallWindowPendingOpenRequest

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                                  source:(MFSmallWindowRequestSource)source {
    self = [super init];
    if (self != nil) {
        _bundleIdentifier = [bundleIdentifier copy];
        _source = source;
    }
    return self;
}

- (void)adoptFullscreenShrinkRequest:(MFSmallWindowPendingOpenRequest *)shrink {
    if (shrink == nil) {
        return;
    }
    self.bundleIdentifier = shrink.bundleIdentifier;
    self.source = shrink.source;
    self.anchorSide = shrink.anchorSide;
    if (shrink.interactiveShrink != nil) {
        self.interactiveShrink = shrink.interactiveShrink;
    }
}

- (id)copyWithZone:(NSZone *)zone {
    MFSmallWindowPendingOpenRequest *copy = [[MFSmallWindowPendingOpenRequest allocWithZone:zone]
        initWithBundleIdentifier:self.bundleIdentifier source:self.source];
    copy.conversationIdentifier = self.conversationIdentifier;
    copy.notificationRequestIdentifier = self.notificationRequestIdentifier;
    copy.operationRequestIdentifier = self.operationRequestIdentifier;
    copy.internalReplacementReplay = self.internalReplacementReplay;
    copy.anchorSide = self.anchorSide;
    copy.interactiveShrink = self.interactiveShrink;
    return copy;
}

@end
