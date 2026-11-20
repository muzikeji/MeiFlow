#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Douyin's last known conversation list, kept in Douyin's own container so a
// cold start can show the whole Dock before Douyin pages its list in (Douyin
// loads about 20 conversations first). The file never leaves the Douyin
// process and never reaches SpringBoard; it holds what Douyin itself stores:
// both IDs, the route types, nickname, avatar (<= 32 KB) and unread.
// <directory>/douyin-inventory-v1.plist, 0600, excluded from backup; bound to
// the pseudonym key ID, so a factory reset (new key) or another key ignores it.
// Item keys: conversationID, shortID (strings); conversationType, transferType,
// modelType, serviceType (numbers); transferTypeKnown, hasUnread (booleans);
// nickname (string); avatarData (data, may be empty); optionally
// avatarSourceKey (string: which image the avatar is, so a changed avatar is
// noticed after a restart). Array order = Dock order.

FOUNDATION_EXPORT NSUInteger const MFDouyinInventoryCacheMaximumItems;

// Valid items only, in order; @[] when the file is missing, malformed, or
// written under another key ID.
FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *MFDouyinInventoryCacheLoad(
    NSURL *directoryURL, NSString *keyID);

// Writes `items` (invalid ones dropped, at most the maximum) atomically.
FOUNDATION_EXPORT BOOL MFDouyinInventoryCacheSave(
    NSURL *directoryURL, NSString *keyID,
    NSArray<NSDictionary<NSString *, id> *> *items,
    NSError * _Nullable * _Nullable error);

// <Application Support>/MeiFlowQuickReplyIdentity of the current process.
FOUNDATION_EXPORT NSURL * _Nullable MFDouyinInventoryCacheDefaultDirectory(void);

NS_ASSUME_NONNULL_END
