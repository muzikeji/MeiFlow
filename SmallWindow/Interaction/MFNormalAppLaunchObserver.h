#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT CFStringRef const MFNormalAppLaunchObservationRequestNotification;

@interface MFNormalAppLaunchObserver : NSObject

+ (instancetype)sharedObserver;
- (void)start;

@end

NS_ASSUME_NONNULL_END
