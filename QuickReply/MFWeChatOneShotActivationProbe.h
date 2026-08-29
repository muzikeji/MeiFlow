#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// D1 is a process-identity and capability-gated behavioral diagnostic. It
// observes a deliberate native A/B/A sequence and may issue exactly one A -> B
// activation. Platform-private objects are kept only as weak anchors.
@interface MFWeChatOneShotActivationProbe : NSObject

+ (instancetype)sharedProbe;

- (void)setFullNavigationHookAdmission:(BOOL)admitted;
- (BOOL)isActivationInvocationInProgress;

// Called by the exact full-Push hook for every outer invocation. The
// implementation is atomic-only and safe even if a rejected host call arrives
// off-main; D1 uses it solely as an intervening-navigation gate.
- (void)noteFullNavigationSequence:(uint64_t)sequence
              diagnosticActivation:(BOOL)diagnosticActivation;

- (void)observeSettledUserNavigationWithSequence:(uint64_t)sequence
                                          manager:(id)manager
                                          contact:(id)contact
                             navigationController:(id)navigationController
                                         animated:(BOOL)animated
                                   jumpWasPresent:(BOOL)jumpWasPresent
                                 beforeStackCount:(NSInteger)beforeStackCount
                                      beforeWindow:(id)beforeWindow
                                       beforeScene:(id)beforeScene
                               noLaterPushObserved:(BOOL)noLaterPushObserved;

@end

NS_ASSUME_NONNULL_END
