#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// A message that reaches WeChat over its own connection while WeChat runs in
// the background is announced by WeChat itself as a local notification. The
// Notification Service Extension never sees it, so that notification carries
// no identity envelope and its pull-down cannot reach the conversation.
// In the main WeChat process only, this hook gives each local request the
// same envelope the extension attaches to pushes (pseudonym of userInfo "u").
// The identifier, trigger and every other content field stay as WeChat set
// them; anything unexpected adds the original request unchanged.
@interface MFWeChatLocalNotificationIdentityProducer : NSObject

+ (void)installIfPossible;

@end

// The request to add: a copy carrying the envelope, or `request` itself when
// it has no username, already carries an envelope, or the material or a copy
// is unavailable. `reasonCode` names the outcome ("attached" on success).
FOUNDATION_EXPORT id
MFWeChatLocalNotificationRequestByAttachingIdentityEnvelope(
    id request,
    NSURL * _Nullable materialDirectoryURL,
    NSString * _Nullable * _Nullable reasonCode
);

// Top-level userInfo key names for the diagnostic log: names only, sorted,
// at most 16, anything outside [A-Za-z0-9_.-] or longer than 32 shown as "?".
FOUNDATION_EXPORT NSArray<NSString *> *
MFWeChatLocalNotificationUserInfoKeyNames(id _Nullable userInfo);

NS_ASSUME_NONNULL_END
