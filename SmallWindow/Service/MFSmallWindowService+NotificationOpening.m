#import "MFSmallWindowService+NotificationOpening.h"

static MFSmallWindowRequestGoal MFSmallWindowRequestGoalForNotificationGoal(MFNotificationOpenGoal goal) {
    return goal == MFNotificationOpenGoalConversationWindow ?
        MFSmallWindowRequestGoalConversationWindow : MFSmallWindowRequestGoalAppWindow;
}

@implementation MFSmallWindowService (NotificationOpening)

- (BOOL)openNotificationBundleIdentifierIfAdmissible:(NSString *)bundleIdentifier
                              conversationIdentifier:(NSString *)conversationIdentifier
                                    notificationGoal:(MFNotificationOpenGoal)goal
                                      outcomeHandler:(void (^)(NSDictionary<NSString *, id> *))outcomeHandler {
    return [self openNotificationBundleIdentifierIfAdmissible:bundleIdentifier
                                       conversationIdentifier:conversationIdentifier
                                                         goal:MFSmallWindowRequestGoalForNotificationGoal(goal)
                                               outcomeHandler:outcomeHandler];
}

- (BOOL)openBarrageBundleIdentifierIfAdmissible:(NSString *)bundleIdentifier
                         conversationIdentifier:(NSString *)conversationIdentifier
                               notificationGoal:(MFNotificationOpenGoal)goal
                                 outcomeHandler:(void (^)(NSDictionary<NSString *, id> *))outcomeHandler {
    return [self openBarrageBundleIdentifierIfAdmissible:bundleIdentifier
                                  conversationIdentifier:conversationIdentifier
                                                    goal:MFSmallWindowRequestGoalForNotificationGoal(goal)
                                          outcomeHandler:outcomeHandler];
}

@end
