#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Candidate 106 only observes App-native global conversation routes. It never
// initiates navigation, changes Dock state, or reads/logs identity values.
@interface MFNativeGlobalTransferObserver : NSObject

+ (instancetype)sharedObserver;
- (void)start;

@end

NS_ASSUME_NONNULL_END
