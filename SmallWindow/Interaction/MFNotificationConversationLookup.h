#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Which conversation a notification names, as the opaque value a request can
// carry. One answer for the three entry points: a pulled banner (its request
// presenter), a tapped barrage and a published bulletin (both a BBBulletin).
// WeChat / QQ: a one-time identity challenge registered with the transport
// from the notification's identity envelope (WeChat without an envelope falls
// back to generic field tokens). Douyin: the current opaque handle, by the
// notification's thread or, failing that, a unique stored conversation among
// the notification's own string fields. Never a raw identity. Main thread.
typedef NS_ENUM(NSUInteger, MFNotificationConversationReferenceKind) {
    MFNotificationConversationReferenceKindNone = 0,     // not a conversation platform
    MFNotificationConversationReferenceKindChallenge,    // WeChat, QQ
    MFNotificationConversationReferenceKindOpaqueHandle, // Douyin
};

@interface MFNotificationConversationReference : NSObject
@property (nonatomic, assign, readonly) MFNotificationConversationReferenceKind kind;
// "wechat", "qq" or "douyin"; "" for other Apps.
@property (nonatomic, copy, readonly) NSString *platform;
// The challenge identifier or opaque handle; nil when nothing resolved.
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
// or was not admitted. Nothing to release for the other kinds.
FOUNDATION_EXPORT void MFNotificationConversationReferenceDiscard(
    MFNotificationConversationReference * _Nullable reference,
    NSString *bundleIdentifier);

// The notification's thread: NCNotificationRequest.threadIdentifier (directly
// or through a request presenter) or BBBulletin.threadID; nil when absent or
// malformed.
FOUNDATION_EXPORT NSString * _Nullable MFNotificationThreadIdentifier(id _Nullable notificationObject);

NS_ASSUME_NONNULL_END
