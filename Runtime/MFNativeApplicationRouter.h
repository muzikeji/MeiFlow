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
@end
NS_ASSUME_NONNULL_END
