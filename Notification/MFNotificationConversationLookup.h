#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Which conversation a notification names, as the opaque value a request can
// carry. One answer for the three entry points: a pulled banner (its request
// presenter), a tapped barrage and a published bulletin (both a BBBulletin).
// Always a one-time identity challenge registered with the transport; the App
// matches it against its own inventory. Its tokens come from the QQ / WeChat
// identity envelope (WeChat without one falls back to generic field tokens),
// or for Douyin from the notification's thread and its short-ID windows plus
// the generic field tokens (425; Douyin used to be matched by SpringBoard
// against plaintext identities). Never a raw identity. Main thread.
typedef NS_ENUM(NSUInteger, MFNotificationConversationReferenceKind) {
    MFNotificationConversationReferenceKindNone = 0,  // not a conversation platform
    MFNotificationConversationReferenceKindChallenge, // WeChat, QQ, Douyin
};

@interface MFNotificationConversationReference : NSObject
@property (nonatomic, assign, readonly) MFNotificationConversationReferenceKind kind;
// "wechat", "qq" or "douyin"; "" for other Apps.
@property (nonatomic, copy, readonly) NSString *platform;
// The challenge identifier; nil when nothing was registered.
@property (nonatomic, copy, readonly, nullable) NSString *identifier;
// Counts and flags for logs only (visitedNodeCount, tokenCount, threadPresent…).
@property (nonatomic, copy, readonly) NSDictionary<NSString *, id> *details;
- (instancetype)initWithKind:(MFNotificationConversationReferenceKind)kind
                    platform:(NSString *)platform
                  identifier:(nullable NSString *)identifier
                     details:(NSDictionary<NSString *, id> *)details NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@end

FOUNDATION_EXPORT MFNotificationConversationReferenceKind
MFNotificationConversationReferenceKindForBundleIdentifier(NSString * _Nullable bundleIdentifier);

FOUNDATION_EXPORT MFNotificationConversationReference *
MFNotificationConversationReferenceResolve(id _Nullable notificationObject,
                                           NSString *bundleIdentifier);

// A challenge is one-time material: release it once its request is terminal
// or was not admitted.
FOUNDATION_EXPORT void MFNotificationConversationReferenceDiscard(
    MFNotificationConversationReference * _Nullable reference,
    NSString *bundleIdentifier);

// The notification's thread: NCNotificationRequest.threadIdentifier (directly
// or through a request presenter) or BBBulletin.threadID; nil when absent or
// malformed.
FOUNDATION_EXPORT NSString * _Nullable MFNotificationThreadIdentifier(id _Nullable notificationObject);

NS_ASSUME_NONNULL_END
