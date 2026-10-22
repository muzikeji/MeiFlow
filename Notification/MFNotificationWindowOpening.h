#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// What the notification module asks of the small window (audit D3,
// 2026-10-22). SmallWindow adopts this; the notification module never imports
// SmallWindow. YES means admission only; the outcome handler receives
// immutable admission / commit / terminal snapshots asynchronously on main.
typedef NS_ENUM(NSUInteger, MFNotificationOpenGoal) {
    MFNotificationOpenGoalAppWindow = 0,
    MFNotificationOpenGoalConversationWindow = 1
};

@protocol MFNotificationWindowOpening <NSObject>
/// Pull-down admission. `conversationIdentifier` is a short-lived challenge
/// UUID for QQ / WeChat or a current opaque handle for Douyin, never a raw
/// identity; nil keeps generic per-App routing.
- (BOOL)openNotificationBundleIdentifierIfAdmissible:(NSString *)bundleIdentifier
                              conversationIdentifier:(nullable NSString *)conversationIdentifier
                                    notificationGoal:(MFNotificationOpenGoal)goal
                                      outcomeHandler:(void (^ _Nullable)(NSDictionary<NSString *, id> *snapshot))outcomeHandler;
/// A barrage tap's admission, recorded with the barrage source.
- (BOOL)openBarrageBundleIdentifierIfAdmissible:(NSString *)bundleIdentifier
                         conversationIdentifier:(nullable NSString *)conversationIdentifier
                               notificationGoal:(MFNotificationOpenGoal)goal
                                 outcomeHandler:(void (^ _Nullable)(NSDictionary<NSString *, id> *snapshot))outcomeHandler;
@end

NS_ASSUME_NONNULL_END
