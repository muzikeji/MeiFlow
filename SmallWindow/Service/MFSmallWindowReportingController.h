#import <Foundation/Foundation.h>
#import "MFSmallWindowService.h"

@class MFSmallWindowRouter;
@class MFSmallWindowSessionRecord;

NS_ASSUME_NONNULL_BEGIN

// The root's reporting (the Router command interface, third step, 2026-10-27):
// the root half of the Reporting slice as an object the Router owns, the
// lock-recovery recipe, with the four debounce fields that were the Router's
// last raw state -- the coalesced persistence of the root active-session index
// and the keyboard externalization fingerprint. Its body is
// MFSmallWindowReportingController.inc, compiled here. The service keeps its
// entry points as one-line forwarders; the worker slices reach the root through
// them.
@interface MFSmallWindowReportingController : NSObject
- (instancetype)initWithService:(MFSmallWindowService *)service router:(MFSmallWindowRouter *)router;
@property (nonatomic, weak, readonly, nullable) MFSmallWindowService *service;
@property (nonatomic, strong, readonly) MFSmallWindowRouter *routingComponent;

@property (nonatomic, assign) BOOL rootActiveSessionIndexPersistScheduled;
@property (nonatomic, assign) NSUInteger rootActiveSessionIndexPersistGeneration;
@property (nonatomic, assign) unsigned long long keyboardExternalizationGeneration;
@property (nonatomic, copy) NSString *keyboardExternalizationFingerprint;

- (void)requestRootActiveSessionIndexPersist;
- (void)persistRootActiveSessionIndex;
- (void)reconcileKeyboardExternalizationStateForReason:(nullable NSString *)reason;
- (NSDictionary<NSString *, id> *)rootActiveSessionIndexSnapshot;
- (NSDictionary<NSString *, id> *)compactActiveSessionEntryForRecord:(MFSmallWindowSessionRecord *)record;
- (void)clearLegacyReportKeys;
- (void)recordLauncherInteractionEvent:(NSString *)event details:(nullable NSDictionary<NSString *, id> *)details;
@end

NS_ASSUME_NONNULL_END
