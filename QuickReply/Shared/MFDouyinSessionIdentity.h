#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// A Douyin conversation as the rest of MeiFlow may see it. The raw identity
// (conversationID + conversationShortID) stays in the Douyin process; what
// leaves it is a keyed pseudonym (Dock pin / blacklist across launches) and,
// for notifications, one-time challenge tokens matched inside Douyin.

// HMAC-SHA256 under the Douyin pseudonym key of a domain-separated record of
// both IDs; nil for a key other than 32 bytes or an invalid ID.
FOUNDATION_EXPORT NSData * _Nullable MFDouyinStableSessionPseudonym(
    NSData *key,
    NSString *conversationID,
    NSString *shortID
);

// What a conversation offers a notification challenge: its 19-character short
// ID (a Douyin notification thread is 22 characters and contains it) and the
// in-process identity "douyin|<conversationID>|<shortID>".
FOUNDATION_EXPORT NSArray<NSString *> *MFDouyinNotificationIdentityCandidates(
    NSString *conversationID,
    NSString *shortID
);

// What SpringBoard offers from a notification's thread: the thread itself and,
// for a 22-character thread, each of its 19-character windows. Matching these
// against the candidates above is the containment rule SpringBoard used to
// apply to plaintext identities, without SpringBoard seeing them.
FOUNDATION_EXPORT NSArray<NSString *> *MFDouyinNotificationThreadCandidates(
    NSString * _Nullable threadIdentifier
);

NS_ASSUME_NONNULL_END
