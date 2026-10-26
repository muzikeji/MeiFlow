#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSErrorDomain const MFSmallWindowSessionRegistryErrorDomain;

typedef NS_ENUM(NSUInteger, MFSmallWindowSessionPresentation) {
    MFSmallWindowSessionPresentationNone = 0,
    MFSmallWindowSessionPresentationLightweight,
    MFSmallWindowSessionPresentationMini,
    MFSmallWindowSessionPresentationEdgeHidden
};

typedef NS_ENUM(NSUInteger, MFSmallWindowSessionSelectionKind) {
    MFSmallWindowSessionSelectionRejected = 0,
    MFSmallWindowSessionSelectionFocusExisting,
    MFSmallWindowSessionSelectionAdmitNew
};

@interface MFSmallWindowSessionRecord : NSObject

@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly) NSString *recordIdentifier;
@property (nonatomic, copy, readonly) NSDate *admittedAt;
@property (nonatomic, copy, readonly) NSDate *lastFocusedAt;
@property (nonatomic, assign, readonly) NSUInteger focusSequence;
@property (nonatomic, assign) NSUInteger operationGeneration;
@property (nonatomic, assign) MFSmallWindowSessionPresentation presentation;
@property (nonatomic, assign, getter=isTransitionInFlight) BOOL transitionInFlight;
// The same Scene is currently owned by Workspace fullscreen. It remains
// addressable for a later exact-existing fullscreen -> floating handoff but
// is not counted as a floating slot or LRU eviction candidate.
@property (nonatomic, assign) BOOL workspaceFullRetained;

// Runtime objects are opaque here and the registry does not own them (audit
// D19 follow-up, 2026-10-26): the Worker's Context holds the coordinator, the
// presenter and the open transaction, the Worker holds the Context, the
// Router holds the Worker. The record refers to them weakly — a record that
// outlives its window keeps nothing alive — and the slices still clear them
// explicitly on hand-off and close, as they did when these were strong.
@property (nonatomic, weak, nullable) id coordinator;
@property (nonatomic, weak, nullable) id presenter;
@property (nonatomic, weak, nullable) id openTransaction;
@property (nonatomic, weak, nullable) id sessionContext;
@property (nonatomic, copy) NSString *processToken;
@property (nonatomic, copy) NSString *sceneToken;
@property (nonatomic, copy) NSString *handleToken;
@property (nonatomic, copy) NSString *underlayBundleIdentifier;

- (instancetype)init NS_UNAVAILABLE;
- (BOOL)isLargeInteractive;

@end

typedef NS_ENUM(NSUInteger, MFSmallWindowRoleAction) {
    MFSmallWindowRoleActionMinimize = 0,
    MFSmallWindowRoleActionYieldToWorkspace,
    MFSmallWindowRoleActionHideAtEdge,
    MFSmallWindowRoleActionRestoreMini,
    MFSmallWindowRoleActionFullscreen
};
typedef NS_ENUM(NSUInteger, MFSmallWindowRoleChangeKind) {
    MFSmallWindowRoleChangeRejected = 0,
    MFSmallWindowRoleChangeMove,
    MFSmallWindowRoleChangeExchange,
    MFSmallWindowRoleChangeRetireThenMove,
    MFSmallWindowRoleChangeEnterFullscreen
};
@interface MFSmallWindowRoleChangePlan : NSObject
@property (nonatomic, assign, readonly) MFSmallWindowRoleChangeKind kind;
@property (nonatomic, assign, readonly) MFSmallWindowSessionPresentation targetPresentation;
@property (nonatomic, strong, readonly, nullable) MFSmallWindowSessionRecord *otherRecord;
@property (nonatomic, copy, readonly) NSString *rejectionReason;
@end

// A plan is read-only and makes every required role change explicit. The
// caller completes shell/owner work before committing registry mutations.
@interface MFSmallWindowSessionSelectionPlan : NSObject

@property (nonatomic, assign, readonly) MFSmallWindowSessionSelectionKind kind;
@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, strong, readonly, nullable)
    MFSmallWindowSessionRecord *existingRecord;
@property (nonatomic, strong, readonly, nullable)
    MFSmallWindowSessionRecord *interactiveRecordToMount;
@property (nonatomic, strong, readonly, nullable)
    MFSmallWindowSessionRecord *interactiveRecordToReplace;
@property (nonatomic, strong, readonly, nullable) MFSmallWindowSessionRecord *miniRecordToReplace;
@property (nonatomic, assign, readonly) BOOL requiresAtomicRoleExchange;
@property (nonatomic, copy, readonly) NSString *rejectionReason;

@end

@interface MFSmallWindowSessionRegistry : NSObject

@property (nonatomic, assign, readonly) NSUInteger maximumFloatingSessionCount;
@property (nonatomic, copy, readonly)
    NSArray<MFSmallWindowSessionRecord *> *records;
@property (nonatomic, strong, readonly, nullable)
    MFSmallWindowSessionRecord *focusedRecord;
@property (nonatomic, strong, readonly, nullable)
    MFSmallWindowSessionRecord *interactiveRecord;
@property (nonatomic, strong, readonly, nullable)
    MFSmallWindowSessionRecord *miniRecord;
@property (nonatomic, strong, readonly, nullable)
    MFSmallWindowSessionRecord *edgeHiddenRecord;
// Compatibility name for the Mini role only; EdgeHidden has its own slot.
@property (nonatomic, strong, readonly, nullable)
    MFSmallWindowSessionRecord *mountedRecord;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithMaximumFloatingSessionCount:(NSUInteger)maximumCount
    NS_DESIGNATED_INITIALIZER;

// Intent, not display orientation, determines conflicts and retirement.
- (MFSmallWindowRoleChangePlan *)roleChangePlanForRecord:
    (MFSmallWindowSessionRecord *)record action:(MFSmallWindowRoleAction)action;

- (nullable MFSmallWindowSessionRecord *)recordForBundleIdentifier:
    (NSString *)bundleIdentifier;

// Pure policy: no record is added, removed, minimized, frozen, or closed.
- (MFSmallWindowSessionSelectionPlan *)selectionPlanForBundleIdentifier:
    (NSString *)bundleIdentifier
                                             atDate:(NSDate *)date;

- (MFSmallWindowSessionSelectionPlan *)miniSelectionPlanForBundleIdentifier:(NSString *)bundleIdentifier atDate:(NSDate *)date;

// Admission creates a transaction-owned None record. The caller commits a
// concrete presentation (or WorkspaceFull retention) before clearing
// transitionInFlight. Other commit methods are accepted only after the caller
// has completed every prerequisite returned by the selection plan.
- (nullable MFSmallWindowSessionRecord *)admitBundleIdentifier:
    (NSString *)bundleIdentifier
                                          atDate:(NSDate *)date
                                           error:(NSError **)error;
- (BOOL)removeRecord:(MFSmallWindowSessionRecord *)record
                error:(NSError **)error;
- (BOOL)markRecordFocused:(MFSmallWindowSessionRecord *)record
                    atDate:(NSDate *)date
                     error:(NSError **)error;
- (BOOL)updateRecord:(MFSmallWindowSessionRecord *)record
         presentation:(MFSmallWindowSessionPresentation)presentation
                error:(NSError **)error;

// Commits Mini -> Lightweight and Lightweight -> Mini as one
// synchronous registry mutation. The caller performs both shell transitions
// first, then commits their roles here so no invalid intermediate registry
// state is observable.
- (BOOL)exchangeInteractiveRecord:
    (MFSmallWindowSessionRecord *)interactiveRecord
                    withMountedRecord:
    (MFSmallWindowSessionRecord *)mountedRecord
                         focusedAtDate:(NSDate *)date
                                 error:(NSError **)error;

// Validates the exact admitted object after a transaction commits. A stable
// None record must be retained by WorkspaceFull; floating presentations must
// not retain WorkspaceFull ownership.
- (BOOL)validateStableRecord:(MFSmallWindowSessionRecord *)record
        expectedPresentation:
            (MFSmallWindowSessionPresentation)expectedPresentation
                       error:(NSError **)error;
- (BOOL)validateInvariantsWithError:(NSError **)error;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
