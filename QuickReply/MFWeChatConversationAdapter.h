#import <Foundation/Foundation.h>

#import "MFConversationPlatformAdapter.h"

NS_ASSUME_NONNULL_BEGIN

@interface MFWeChatConversationAdapter : NSObject
    <MFConversationPlatformAdapter>

+ (instancetype)sharedAdapter;

// D1 consumes only the already-committed value snapshot. This method never
// invokes a platform-private getter and never upgrades unknown evidence.
- (BOOL)isVerifiedDockEligibleNativeConversationObject:
    (id)conversationObject;

// Exact full-Push hook entry. Manager/contact/navigation remain adapter-local
// weak anchors; deferSnapshotPublication is YES only for a Dock-initiated
// switch whose visible selection must wait for a settled ACK.
- (void)observeNativeConversationObject:(id)conversationObject
                  navigationContextObject:(id)navigationContextObject
                           managerObject:(nullable id)managerObject
                deferSnapshotPublication:(BOOL)deferSnapshotPublication
                                  atDate:(NSDate *)date;

// Value-only app-process snapshot. It contains no display name, username,
// URL, message, or native pointer. Avatar bytes are bounded and handles are
// valid only for this process generation.
- (NSDictionary<NSString *, id> *)quickReplyTransportSnapshot;
- (void)setQuickReplySnapshotUpdateHandler:
    (nullable void (^)(NSDictionary<NSString *, id> *snapshot))handler;

// Existing-surface activation for a handle from this exact generation. The
// completion becomes YES only after the native navigation settles without a
// Scene/window/nav replacement or stack growth.
- (void)activateOpaqueSessionHandle:(NSString *)opaqueSessionHandle
                         completion:(void (^)(BOOL accepted,
                                              NSString *reason))completion;

@end


NS_ASSUME_NONNULL_END
