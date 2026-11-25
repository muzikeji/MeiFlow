#import <Foundation/Foundation.h>

@class MFSmallWindowInteractiveShrink;

NS_ASSUME_NONNULL_BEGIN

static inline NSString * _Nullable MFSmallWindowOptionalRequestIdentifier(id _Nullable value) {
    return [value isKindOfClass:NSString.class] && [value length] > 0 ? value : nil;
}

static inline NSString *MFSmallWindowOperationRequestIdentifier(id _Nullable value) {
    return [MFSmallWindowOptionalRequestIdentifier(value) copy] ?: NSUUID.UUID.UUIDString;
}

typedef NS_ENUM(NSUInteger, MFSmallWindowRequestSource) {
    MFSmallWindowRequestSourceBarrage = 0,
    MFSmallWindowRequestSourceNotificationAction,
    MFSmallWindowRequestSourceEdgeGesture,
    MFSmallWindowRequestSourceFloatingOrb,
    MFSmallWindowRequestSourceExternalApplication,
    // The Full -> Mini gesture on a fullscreen App (and its queued replay).
    MFSmallWindowRequestSourceFullscreenShrink
};

FOUNDATION_EXPORT NSString *MFSmallWindowRequestSourceName(
    MFSmallWindowRequestSource source
);

@interface MFSmallWindowRequest : NSObject

@property (nonatomic, copy, readonly) NSString *requestIdentifier;
@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly, nullable) NSString *conversationIdentifier;
@property (nonatomic, assign, readonly) MFSmallWindowRequestSource source;
@property (nonatomic, copy, readonly) NSDate *createdAt;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithRequestIdentifier:(NSString *)requestIdentifier
                          bundleIdentifier:(NSString *)bundleIdentifier
                    conversationIdentifier:(nullable NSString *)conversationIdentifier
                                    source:(MFSmallWindowRequestSource)source
                                 createdAt:(NSDate *)createdAt NS_DESIGNATED_INITIALIZER;

- (BOOL)isValid;

@end

/// One queued close of a specific window incarnation (2026-11-25 audit D25):
/// the bundle, the registry record and the session context the close was
/// issued for, so it never lands on a newer incarnation of the same App. The
/// admission controller's close queue holds these instead of string-keyed
/// dictionaries; the caller validates the three identifiers before queueing.
@interface MFSmallWindowCloseRequest : NSObject

@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly) NSString *recordIdentifier;
@property (nonatomic, copy, readonly) NSString *contextIdentifier;
/// "external-request" when the caller gave none.
@property (nonatomic, copy, readonly) NSString *reason;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                        recordIdentifier:(NSString *)recordIdentifier
                       contextIdentifier:(NSString *)contextIdentifier
                                  reason:(nullable NSString *)reason NS_DESIGNATED_INITIALIZER;

/// Whether the close was issued for exactly this incarnation; a nil argument
/// never matches.
- (BOOL)targetsBundleIdentifier:(nullable NSString *)bundleIdentifier
               recordIdentifier:(nullable NSString *)recordIdentifier
              contextIdentifier:(nullable NSString *)contextIdentifier;

@end

/// A queued role change (Lightweight / Mini / Edge / fullscreen) of one window
/// incarnation (2026-11-25 audit D25). `action` is an MFSmallWindowRoleAction.
/// `retiringContextIdentifier` names the context whose floating role has to
/// retire before this request can move.
@interface MFSmallWindowRoleRequest : NSObject <NSCopying>

@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly) NSString *recordIdentifier;
@property (nonatomic, copy, readonly) NSString *contextIdentifier;
@property (nonatomic, assign, readonly) NSUInteger action;
@property (nonatomic, copy, readonly, nullable) NSString *retiringContextIdentifier;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                        recordIdentifier:(NSString *)recordIdentifier
                       contextIdentifier:(NSString *)contextIdentifier
                                  action:(NSUInteger)action
               retiringContextIdentifier:(nullable NSString *)retiringContextIdentifier NS_DESIGNATED_INITIALIZER;

/// The same request waiting for `retiringContextIdentifier` (nil clears it).
- (instancetype)requestRetiringContextIdentifier:(nullable NSString *)retiringContextIdentifier;

/// Whether the request was issued for exactly this incarnation; a nil argument
/// never matches.
- (BOOL)targetsBundleIdentifier:(nullable NSString *)bundleIdentifier
               recordIdentifier:(nullable NSString *)recordIdentifier
              contextIdentifier:(nullable NSString *)contextIdentifier;

@end

/// The one pending Launcher selection (2026-11-25 audit D25): which App, from
/// which entry, where its Mini anchors (an MFSmallWindowMiniAnchorSide), when
/// it was captured and under which intent generation. A newer selection
/// replaces it; the admission controller drains it when nothing defers it.
@interface MFSmallWindowLauncherIntent : NSObject <NSCopying>

@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, assign, readonly) MFSmallWindowRequestSource source;
@property (nonatomic, assign, readonly) NSInteger anchorSide;
@property (nonatomic, assign, readonly) BOOL anchorSideValid;
@property (nonatomic, copy, readonly) NSDate *capturedAt;
@property (nonatomic, assign, readonly) NSUInteger intentGeneration;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                                  source:(MFSmallWindowRequestSource)source
                              anchorSide:(NSInteger)anchorSide
                         anchorSideValid:(BOOL)anchorSideValid
                              capturedAt:(NSDate *)capturedAt
                        intentGeneration:(NSUInteger)intentGeneration NS_DESIGNATED_INITIALIZER;

@end

/// One queued open (2026-11-25 audit D25): what the admission controller keeps
/// while a transition, a lock or a cleanup defers routing. The fields are the
/// ones the string-keyed dictionary used to carry; an absent identifier stays
/// nil and an identifier the caller did not have is the empty string, as before.
@interface MFSmallWindowPendingOpenRequest : NSObject <NSCopying>

@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, assign) MFSmallWindowRequestSource source;
@property (nonatomic, copy, nullable) NSString *conversationIdentifier;
@property (nonatomic, copy, nullable) NSString *notificationRequestIdentifier;
@property (nonatomic, copy, nullable) NSString *operationRequestIdentifier;
/// The replay of an open whose slot a retiring window still holds.
@property (nonatomic, assign) BOOL internalReplacementReplay;
/// An MFSmallWindowMiniAnchorSide; read only for a queued Full -> Mini.
@property (nonatomic, assign) NSInteger anchorSide;
/// The live Full -> Mini gesture the request keeps past the finger release.
@property (nonatomic, strong, nullable) MFSmallWindowInteractiveShrink *interactiveShrink;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                                  source:(MFSmallWindowRequestSource)source NS_DESIGNATED_INITIALIZER;

/// Makes this request the queued Full -> Mini of the same App: bundle, source
/// and anchor side come from `shrink`, its gesture too when it carries one;
/// the identifiers of this request stay.
- (void)adoptFullscreenShrinkRequest:(MFSmallWindowPendingOpenRequest *)shrink;

@end

NS_ASSUME_NONNULL_END
