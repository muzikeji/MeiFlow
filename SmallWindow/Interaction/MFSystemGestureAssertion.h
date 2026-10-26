#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// The system gesture disable assertion (audit R10, 2026-10-26): what the
// fullscreen-shrink, corner-pan and mini recognizers each carried a copy of.
// It talks to SBSystemGestureManager through type-checked private calls,
// remembers the handle and a generation for the watchdogs, and reports the
// type encodings and exceptions it saw. Policy stays with the recognizer:
// the reason string, the route names it logs, what a watchdog does when it
// fires, whether a failed invalidate keeps the handle.
@interface MFSystemGestureAssertion : NSObject
/// The assertion in hand (held with `holdAssertion:`), nil when none.
@property (nonatomic, strong, readonly, nullable) id assertion;
/// Bumped by `bumpGeneration`; a watchdog scheduled for an older value does nothing.
@property (nonatomic, assign, readonly) NSUInteger generation;
@property (nonatomic, copy, readonly) NSString *managerGetterTypes;
@property (nonatomic, copy, readonly) NSString *acquireTypes;
@property (nonatomic, copy, readonly) NSString *invalidateTypes;
/// The last exception a private call raised; the recognizer may record the ones
/// its own private reads raise here too, so one place reports them.
@property (nonatomic, copy) NSString *exceptionName;

/// Acquire an assertion for `reason` (nil when the manager getter or the
/// acquire method does not match its contract, when the system returned nil,
/// or when it threw; `routeOut` says which). Does not hold it: the caller
/// decides with `holdAssertion:`. `detailsOut` is the contract snapshot.
- (nullable id)acquireForReason:(NSString *)reason
                          route:(NSString * _Nonnull * _Nullable)routeOut
                        details:(NSDictionary<NSString *, id> * _Nullable * _Nullable)detailsOut;
- (void)holdAssertion:(nullable id)assertion;
/// Invalidate `assertion` (YES: sent, or nothing to invalidate; NO: contract
/// unavailable or the call threw, `routeOut` says which). Touches neither the
/// held handle nor the generation.
- (BOOL)invalidateObject:(nullable id)assertion route:(NSString * _Nonnull * _Nullable)routeOut;
- (BOOL)invalidateWithRoute:(NSString * _Nonnull * _Nullable)routeOut;
- (void)clearHandle;
- (void)bumpGeneration;
/// Run `block` on the main queue after `delay` unless the generation moved or
/// the held handle is no longer `assertion`.
- (void)scheduleWatchdogAfter:(NSTimeInterval)delay
                   generation:(NSUInteger)generation
                    assertion:(nullable id)assertion
                        block:(void (^)(void))block;
@end

NS_ASSUME_NONNULL_END
