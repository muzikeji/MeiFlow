#import <Foundation/Foundation.h>
#import "MFSmallWindowRequest.h"
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFSmallWindowRequestGoal) {
    MFSmallWindowRequestGoalAppWindow = 0,
    MFSmallWindowRequestGoalConversationWindow
};

FOUNDATION_EXPORT NSNotificationName const MFSmallWindowRequestOutcomeDidChangeNotification;

// Main-thread-owned business result. Admission and Surface commit are distinct
// from reaching a requested conversation. Terminal outcomes never change.
@interface MFSmallWindowRequestOutcome : NSObject
@property (nonatomic, copy, readonly) NSString *requestIdentifier;
@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, assign, readonly) MFSmallWindowRequestGoal goal;
@property (nonatomic, assign, readonly) BOOL windowCommitted;
@property (nonatomic, assign, readonly, getter=isTerminal) BOOL terminal;
@property (nonatomic, assign, readonly, getter=isSuccess) BOOL success;
@property (nonatomic, copy, readonly) NSDictionary<NSString *, id> *snapshot;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithRequestIdentifier:(NSString *)requestIdentifier
                        bundleIdentifier:(NSString *)bundleIdentifier
                                    goal:(MFSmallWindowRequestGoal)goal;
- (BOOL)markWindowCommitted;
- (instancetype)initWithRequestIdentifier:(NSString *)requestIdentifier
                        bundleIdentifier:(NSString *)bundleIdentifier
                                    goal:(MFSmallWindowRequestGoal)goal
                                  source:(MFSmallWindowRequestSource)source;
- (BOOL)finishConversationWithSuccess:(BOOL)success reason:(NSString *)reason;
- (BOOL)finishWithReason:(NSString *)reason superseded:(BOOL)superseded;
@end
NS_ASSUME_NONNULL_END
