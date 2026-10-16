#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN

/// The native executor iterates this list; activatingEntity is only an optional hint.
FOUNDATION_EXPORT id _Nullable MFNativeApplicationTargetEntity(id context);

@protocol MFNativeApplicationHosting <NSObject>
- (BOOL)acceptsNativeApplicationSource:(NSString *)source target:(NSString *)target;
/// In-process proof only. Native scene/handle objects never cross IPC or enter JSON.
- (nullable NSDictionary *)nativeRoutingStateForBundleIdentifier:(NSString *)bundle;
/// Capture possible visible hosts before an extension hands off to its app.
/// The actual return target resolves the host later; bundle prefixes do not.
- (NSArray<NSDictionary *> *)nativeRoutingSourceCandidates;
- (BOOL)openExternalApplicationBundleIdentifier:(NSString *)bundle
                                 outcomeHandler:(void (^)(NSDictionary *snapshot))handler;
- (void)cancelExternalApplicationRequestIdentifier:(NSString *)identifier;
- (void)closeNativeRoutingState:(NSDictionary *)state;
@optional
/// Adjust only an already-owned fullscreen handoff; never consumes or reissues
/// the native request. Implementations must validate the exact Scene/operation.
- (void)prepareOwnedFullscreenTransitionRequest:(id)request
                                       metadata:(NSDictionary *)metadata;
@end

@interface MFNativeApplicationRouter : NSObject
- (instancetype)initWithHost:(id<MFNativeApplicationHosting>)host;
/// YES consumes the native execution turn, retaining the complete request.
- (BOOL)interceptTransitionRequest:(id)request metadata:(NSDictionary *)metadata
                           execute:(BOOL (^)(id originalRequest))execute;
- (void)observeNativeResultForContext:(id)context error:(nullable id)error;
/// Scoped copy for a real visible floating source; unrelated callers keep their settings.
- (id)activationSettingsForUserAction:(id)settings origin:(id)origin target:(NSString *)target;
/// A More-panel function (WeChat scan, Alipay pay ...) is about to ask the
/// system to open `target` with a URL from SpringBoard itself. The next such
/// request within `lifetime` seconds opens `target` in a Lightweight window
/// and receives its URL there, exactly like an App-to-App open; one request
/// consumes the expectation. No return relation is recorded for SpringBoard.
- (void)expectFunctionOpenForTarget:(NSString *)target lifetime:(NSTimeInterval)lifetime;
/// Same, and `delivered` runs once on main: YES after the request was handed
/// to the App inside its window, NO when the window or delivery failed or the
/// expectation lapsed unused.
- (void)expectFunctionOpenForTarget:(NSString *)target lifetime:(NSTimeInterval)lifetime
                          delivered:(nullable void (^)(BOOL accepted))delivered;
@end
NS_ASSUME_NONNULL_END
