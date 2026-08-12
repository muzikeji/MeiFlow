#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFWeChatExistingSurfaceActivationCompletion)(
    BOOL accepted,
    NSString *reason
);

// WeChat 8.0.75.33 adapter-local connector. It changes only the official
// conversation controller in the already-existing navigation/Scene surface.
// The production path currently admits only a list-root -> native push. A
// chat-to-chat request is rejected because UIKit stack checks cannot prove
// WeChat's internal active-session lifecycle or a safe rollback. It never
// opens an App, creates a Scene/controller, rebuilds the MeiFlow shell, or
// reads message data.
@interface MFWeChatExistingSurfaceConnector : NSObject

+ (instancetype)sharedConnector;
+ (BOOL)isInvocationInProgress;

- (void)activateTargetContact:(id)targetContact
               currentContact:(nullable id)currentContact
                       manager:(id)manager
          navigationController:(id)navigationController
                    completion:
    (MFWeChatExistingSurfaceActivationCompletion)completion;

@end

NS_ASSUME_NONNULL_END
