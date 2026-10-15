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
