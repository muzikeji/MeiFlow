#import "MFSmallWindowSessionRegistry.h"

NSErrorDomain const MFSmallWindowSessionRegistryErrorDomain =
    @"com.xcode.meiflow.small-window.session-registry";

typedef NS_ENUM(NSInteger, MFSmallWindowSessionRegistryErrorCode) {
    MFSmallWindowSessionRegistryErrorInvalidArgument = 1,
    MFSmallWindowSessionRegistryErrorCapacity,
    MFSmallWindowSessionRegistryErrorDuplicateBundle,
    MFSmallWindowSessionRegistryErrorUnknownRecord,
    MFSmallWindowSessionRegistryErrorLargeSessionConflict,
    MFSmallWindowSessionRegistryErrorMountedSessionConflict,
    MFSmallWindowSessionRegistryErrorTransitionInFlight,
    MFSmallWindowSessionRegistryErrorIdentityConflict,
    MFSmallWindowSessionRegistryErrorInvalidPresentation,
    MFSmallWindowSessionRegistryErrorUnstableRecord
};

static NSError *MFRegistryError(MFSmallWindowSessionRegistryErrorCode code,
                                NSString *description) {
    return [NSError errorWithDomain:MFSmallWindowSessionRegistryErrorDomain
                               code:code
                           userInfo:@{
        NSLocalizedDescriptionKey: description ?: @"Session registry failure."
    }];
}

static BOOL MFRegistryPresentationIsLarge(
    MFSmallWindowSessionPresentation presentation
) {
    return presentation == MFSmallWindowSessionPresentationLightweight;
}

static BOOL MFRegistryPresentationIsKnown(
    MFSmallWindowSessionPresentation presentation
) {
    return presentation == MFSmallWindowSessionPresentationNone ||
        presentation == MFSmallWindowSessionPresentationLightweight ||
        presentation == MFSmallWindowSessionPresentationMini ||
        presentation == MFSmallWindowSessionPresentationEdgeHidden;
}

static BOOL MFRegistryPresentationIsMounted(
    MFSmallWindowSessionPresentation presentation
) {
    return presentation == MFSmallWindowSessionPresentationMini;
}

@interface MFSmallWindowSessionRecord ()

@property (nonatomic, copy, readwrite) NSString *bundleIdentifier;
@property (nonatomic, copy, readwrite) NSString *recordIdentifier;
@property (nonatomic, copy, readwrite) NSDate *admittedAt;
@property (nonatomic, copy, readwrite) NSDate *lastFocusedAt;
@property (nonatomic, assign, readwrite) NSUInteger focusSequence;

@end

@implementation MFSmallWindowSessionRecord

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                                    atDate:(NSDate *)date {
    self = [super init];
    if (self != nil) {
        _bundleIdentifier = [bundleIdentifier copy];
        _recordIdentifier = NSUUID.UUID.UUIDString;
        _admittedAt = [date copy];
        _lastFocusedAt = [date copy];
        _presentation = MFSmallWindowSessionPresentationNone;
        _transitionInFlight = YES;
        _processToken = @"";
        _sceneToken = @"";
        _handleToken = @"";
        _underlayBundleIdentifier = @"";
    }
    return self;
}

- (BOOL)isLargeInteractive {
    return MFRegistryPresentationIsLarge(self.presentation);
}

@end

@interface MFSmallWindowSessionSelectionPlan ()

@property (nonatomic, assign, readwrite) MFSmallWindowSessionSelectionKind kind;
@property (nonatomic, copy, readwrite) NSString *bundleIdentifier;
@property (nonatomic, strong, readwrite, nullable)
    MFSmallWindowSessionRecord *existingRecord;
@property (nonatomic, strong, readwrite, nullable)
    MFSmallWindowSessionRecord *interactiveRecordToMount;
@property (nonatomic, strong, readwrite, nullable)
    MFSmallWindowSessionRecord *interactiveRecordToReplace;
@property (nonatomic, strong, readwrite, nullable) MFSmallWindowSessionRecord *miniRecordToReplace;
@property (nonatomic, assign, readwrite) BOOL requiresAtomicRoleExchange;
@property (nonatomic, copy, readwrite) NSString *rejectionReason;

@end

@implementation MFSmallWindowSessionSelectionPlan
@end

@interface MFSmallWindowSessionRegistry ()

@property (nonatomic, assign, readwrite) NSUInteger maximumFloatingSessionCount;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFSmallWindowSessionRecord *> *recordsByBundle;
@property (nonatomic, strong, readwrite, nullable)
    MFSmallWindowSessionRecord *focusedRecord;
@property (nonatomic, assign) NSUInteger focusSequence;

@end


@interface MFSmallWindowRoleChangePlan ()
@property (nonatomic, assign, readwrite) MFSmallWindowRoleChangeKind kind;
@property (nonatomic, assign, readwrite) MFSmallWindowSessionPresentation targetPresentation;
@property (nonatomic, strong, readwrite, nullable) MFSmallWindowSessionRecord *otherRecord;
@property (nonatomic, copy, readwrite) NSString *rejectionReason;
@end
@implementation MFSmallWindowRoleChangePlan
@end

@implementation MFSmallWindowSessionRegistry

- (instancetype)initWithMaximumFloatingSessionCount:(NSUInteger)maximumCount {
    self = [super init];
    if (self != nil) {
        _maximumFloatingSessionCount = MIN(
            (NSUInteger)3,
            MAX((NSUInteger)1, maximumCount)
        );
        _recordsByBundle = [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSArray<MFSmallWindowSessionRecord *> *)records {
    return [[self.recordsByBundle allValues]
        sortedArrayUsingComparator:^NSComparisonResult(
            MFSmallWindowSessionRecord *first,
            MFSmallWindowSessionRecord *second
        ) {
        if (first.focusSequence < second.focusSequence) {
            return NSOrderedAscending;
        }
        if (first.focusSequence > second.focusSequence) {
            return NSOrderedDescending;
        }
        return [first.bundleIdentifier compare:second.bundleIdentifier];
    }];
}

- (MFSmallWindowSessionRecord *)recordForBundleIdentifier:
        (NSString *)bundleIdentifier {
    if (bundleIdentifier.length == 0) {
        return nil;
    }
    return self.recordsByBundle[bundleIdentifier];
}

- (MFSmallWindowSessionRecord *)interactiveRecordExcluding:
        (nullable MFSmallWindowSessionRecord *)excludedRecord {
    for (MFSmallWindowSessionRecord *record in self.records) {
        if (record != excludedRecord && record.isLargeInteractive) {
            return record;
        }
    }
    return nil;
}

- (MFSmallWindowSessionRecord *)mountedRecordExcluding:
        (nullable MFSmallWindowSessionRecord *)excludedRecord {
    for (MFSmallWindowSessionRecord *record in self.records) {
        if (record != excludedRecord &&
            MFRegistryPresentationIsMounted(record.presentation)) {
            return record;
        }
    }
    return nil;
}

- (MFSmallWindowSessionRecord *)interactiveRecord {
    return [self interactiveRecordExcluding:nil];
}

- (MFSmallWindowSessionRecord *)miniRecord {
    return [self mountedRecordExcluding:nil];
}

- (MFSmallWindowSessionRecord *)edgeHiddenRecord {
    for (MFSmallWindowSessionRecord *record in self.records) {
        if (record.presentation == MFSmallWindowSessionPresentationEdgeHidden) return record;
    }
    return nil;
}

- (MFSmallWindowSessionRecord *)mountedRecord {
    return self.miniRecord;
}

- (NSUInteger)floatingRecordCount {
    NSUInteger count = 0;
    for (MFSmallWindowSessionRecord *record in self.records) {
        if (record.presentation != MFSmallWindowSessionPresentationNone) {
            count += 1;
        }
    }
    return count;
}

- (MFSmallWindowSessionSelectionPlan *)selectionPlanForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                         atDate:(NSDate *)date {
    (void)date;
    MFSmallWindowSessionSelectionPlan *plan =
        [MFSmallWindowSessionSelectionPlan new];
    plan.bundleIdentifier = bundleIdentifier ?: @"";
    plan.rejectionReason = @"";
    if (bundleIdentifier.length == 0) {
        plan.kind = MFSmallWindowSessionSelectionRejected;
        plan.rejectionReason = @"invalid-bundle-identifier";
        return plan;
    }
    if (![self validateInvariantsWithError:NULL]) {
        plan.kind = MFSmallWindowSessionSelectionRejected;
        plan.rejectionReason = @"session-registry-invariant-violation";
        return plan;
    }
    for (MFSmallWindowSessionRecord *record in self.records) {
        if (record.isTransitionInFlight) {
            plan.kind = MFSmallWindowSessionSelectionRejected;
            plan.rejectionReason = @"session-transition-in-flight";
            return plan;
        }
    }

    MFSmallWindowSessionRecord *existing =
        [self recordForBundleIdentifier:bundleIdentifier];
    MFSmallWindowSessionRecord *interactive = self.interactiveRecord;
    MFSmallWindowSessionRecord *mounted = self.miniRecord;
    if (existing != nil) {
        plan.kind = MFSmallWindowSessionSelectionFocusExisting;
        plan.existingRecord = existing;
        if (MFRegistryPresentationIsMounted(existing.presentation) &&
            interactive != nil) {
            plan.interactiveRecordToMount = interactive;
            plan.requiresAtomicRoleExchange = YES;
            return plan;
        }
        if ((existing.presentation == MFSmallWindowSessionPresentationNone ||
             existing.presentation == MFSmallWindowSessionPresentationEdgeHidden) &&
            interactive != nil) {
            if (self.maximumFloatingSessionCount >= 2) {
                plan.interactiveRecordToMount = interactive;
                plan.miniRecordToReplace = mounted;
            } else {
                plan.interactiveRecordToReplace = interactive;
            }
        }
        return plan;
    }

    plan.kind = MFSmallWindowSessionSelectionAdmitNew;
    if (interactive != nil) {
        if (self.maximumFloatingSessionCount >= 2) {
            // The previous Lightweight becomes the new Mini. Retire an older
            // Mini first; Service re-plans after its required cleanup succeeds.
            plan.interactiveRecordToMount = interactive;
            plan.miniRecordToReplace = mounted;
        } else {
            // Explicit one-window registries cannot retain a Mini sibling.
            plan.interactiveRecordToReplace = interactive;
        }
    } else if ([self floatingRecordCount] >=
               self.maximumFloatingSessionCount) {
        // Compatibility for explicitly restricted registries. Production uses
        // three independent roles, leaving the Lightweight slot available.
        plan.interactiveRecordToReplace = mounted;
    }
    return plan;
}

- (MFSmallWindowSessionSelectionPlan *)miniSelectionPlanForBundleIdentifier:(NSString *)bundleIdentifier atDate:(NSDate *)date {
    MFSmallWindowSessionSelectionPlan *plan = [self selectionPlanForBundleIdentifier:bundleIdentifier atDate:date];
    if (plan.kind == MFSmallWindowSessionSelectionRejected) return plan;
    plan.interactiveRecordToMount=nil;
    plan.interactiveRecordToReplace=nil;
    plan.miniRecordToReplace=nil;
    plan.requiresAtomicRoleExchange=NO;
    MFSmallWindowSessionRecord *mini=self.miniRecord;
    if (mini != nil && mini != plan.existingRecord) plan.miniRecordToReplace=mini;
    return plan;
}

- (MFSmallWindowRoleChangePlan *)roleChangePlanForRecord:
        (MFSmallWindowSessionRecord *)record action:(MFSmallWindowRoleAction)action {
    MFSmallWindowRoleChangePlan *plan = [MFSmallWindowRoleChangePlan new];
    plan.rejectionReason = @"invalid-or-busy-role";
    if (![self containsExactRecord:record] || ![self validateInvariantsWithError:NULL]) return plan;
    for (MFSmallWindowSessionRecord *candidate in self.records) {
        if (candidate.isTransitionInFlight) return plan;
    }
    switch (action) {
        case MFSmallWindowRoleActionMinimize:
        case MFSmallWindowRoleActionYieldToWorkspace:
            if (record.presentation != MFSmallWindowSessionPresentationLightweight) return plan;
            plan.targetPresentation = MFSmallWindowSessionPresentationMini;
            plan.otherRecord = self.miniRecord;
            break;
        case MFSmallWindowRoleActionHideAtEdge:
            if (record.presentation != MFSmallWindowSessionPresentationMini) return plan;
            plan.targetPresentation = MFSmallWindowSessionPresentationEdgeHidden;
            plan.otherRecord = self.edgeHiddenRecord;
            break;
        case MFSmallWindowRoleActionFullscreen:
            if (record.presentation != MFSmallWindowSessionPresentationLightweight) return plan;
            // The native Workspace transaction owns the later None/retained
            // commit. The intent itself neither evicts nor exchanges a slot.
            plan.kind = MFSmallWindowRoleChangeEnterFullscreen;
            plan.targetPresentation = MFSmallWindowSessionPresentationNone;
            plan.rejectionReason = @"";
            return plan;
        case MFSmallWindowRoleActionRestoreMini:
            if (record.presentation != MFSmallWindowSessionPresentationEdgeHidden) return plan;
            plan.targetPresentation = MFSmallWindowSessionPresentationMini;
            plan.otherRecord = self.miniRecord;
            break;
        default:
            return plan;
    }
    plan.kind = plan.otherRecord == nil ? MFSmallWindowRoleChangeMove :
        MFSmallWindowRoleChangeRetireThenMove;
    plan.rejectionReason = @"";
    return plan;
}

- (MFSmallWindowSessionRecord *)admitBundleIdentifier:
        (NSString *)bundleIdentifier
                                                      atDate:(NSDate *)date
                                                       error:(NSError **)error {
    if (bundleIdentifier.length == 0 || date == nil) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorInvalidArgument,
                @"Admission requires a bundle identifier and date."
            );
        }
        return nil;
    }
    if ([self recordForBundleIdentifier:bundleIdentifier] != nil) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorDuplicateBundle,
                @"A floating session already exists for this bundle identifier."
            );
        }
        return nil;
    }
    if ([self floatingRecordCount] >= self.maximumFloatingSessionCount) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorCapacity,
                @"The floating session registry is at capacity."
            );
        }
        return nil;
    }
    MFSmallWindowSessionRecord *record = [[MFSmallWindowSessionRecord alloc]
        initWithBundleIdentifier:bundleIdentifier atDate:date];
    self.recordsByBundle[bundleIdentifier] = record;
    if (![self markRecordFocused:record atDate:date error:error]) {
        [self.recordsByBundle removeObjectForKey:bundleIdentifier];
        return nil;
    }
    return record;
}

- (BOOL)containsExactRecord:(MFSmallWindowSessionRecord *)record {
    return record != nil &&
        self.recordsByBundle[record.bundleIdentifier] == record;
}

- (BOOL)removeRecord:(MFSmallWindowSessionRecord *)record
                error:(NSError **)error {
    if (![self containsExactRecord:record]) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorUnknownRecord,
                @"Only the exact admitted record can be removed."
            );
        }
        return NO;
    }
    [self.recordsByBundle removeObjectForKey:record.bundleIdentifier];
    if (self.focusedRecord == record) {
        self.focusedRecord = self.records.lastObject;
    }
    return YES;
}

- (BOOL)markRecordFocused:(MFSmallWindowSessionRecord *)record
                    atDate:(NSDate *)date
                     error:(NSError **)error {
    if (![self containsExactRecord:record] || date == nil) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorUnknownRecord,
                @"Only an admitted record can become focused."
            );
        }
        return NO;
    }
    self.focusSequence += 1;
    record.focusSequence = self.focusSequence;
    record.lastFocusedAt = date;
    self.focusedRecord = record;
    return YES;
}

- (BOOL)updateRecord:(MFSmallWindowSessionRecord *)record
         presentation:(MFSmallWindowSessionPresentation)presentation
                error:(NSError **)error {
    if (![self containsExactRecord:record]) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorUnknownRecord,
                @"Only an admitted record can change presentation."
            );
        }
        return NO;
    }
    if (!MFRegistryPresentationIsKnown(presentation)) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorInvalidPresentation,
                @"Presentation update requires a known typed role."
            );
        }
        return NO;
    }
    if (presentation == MFSmallWindowSessionPresentationNone &&
        !record.workspaceFullRetained &&
        !record.isTransitionInFlight) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorUnstableRecord,
                @"A non-retained None presentation is valid only during a transaction."
            );
        }
        return NO;
    }
    BOOL beginsConsumingFloatingSlot =
        record.presentation == MFSmallWindowSessionPresentationNone &&
        presentation != MFSmallWindowSessionPresentationNone;
    if (beginsConsumingFloatingSlot &&
        [self floatingRecordCount] >= self.maximumFloatingSessionCount) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorCapacity,
                @"A retained WorkspaceFull session cannot re-enter until a floating slot is released."
            );
        }
        return NO;
    }
    if (MFRegistryPresentationIsLarge(presentation)) {
        MFSmallWindowSessionRecord *other =
            [self interactiveRecordExcluding:record];
        if (other != nil) {
            if (error != NULL) {
                *error = MFRegistryError(
                    MFSmallWindowSessionRegistryErrorLargeSessionConflict,
                    @"Another large interactive floating session must be minimized first."
                );
            }
            return NO;
        }
    }
    if (MFRegistryPresentationIsMounted(presentation)) {
        MFSmallWindowSessionRecord *other =
            [self mountedRecordExcluding:record];
        if (other != nil) {
            if (error != NULL) {
                *error = MFRegistryError(
                    MFSmallWindowSessionRegistryErrorMountedSessionConflict,
                    @"Another Mini session already owns the Mini slot."
                );
            }
            return NO;
        }
    }
    if (presentation == MFSmallWindowSessionPresentationEdgeHidden) {
        MFSmallWindowSessionRecord *edge = self.edgeHiddenRecord;
        if (edge != nil && edge != record) {
            if (error != NULL) *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorMountedSessionConflict,
                @"Another EdgeHidden session already owns the edge slot.");
            return NO;
        }
    }
    record.presentation = presentation;
    if (presentation != MFSmallWindowSessionPresentationNone) {
        record.workspaceFullRetained = NO;
    }
    return YES;
}

- (BOOL)exchangeInteractiveRecord:
        (MFSmallWindowSessionRecord *)interactiveRecord
                        withMountedRecord:
        (MFSmallWindowSessionRecord *)mountedRecord
                             focusedAtDate:(NSDate *)date
                                     error:(NSError **)error {
    if (![self containsExactRecord:interactiveRecord] ||
        ![self containsExactRecord:mountedRecord] ||
        interactiveRecord == mountedRecord || date == nil) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorInvalidArgument,
                @"Role exchange requires two distinct admitted records and a date."
            );
        }
        return NO;
    }
    MFSmallWindowSessionPresentation mountedPresentation =
        mountedRecord.presentation;
    if (!MFRegistryPresentationIsMounted(mountedPresentation)) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorInvalidArgument,
                @"Role exchange requires one Lightweight and one Mini record."
            );
        }
        return NO;
    }

    NSError *validationError = nil;
    if (![self validateStableRecord:interactiveRecord
                expectedPresentation:
                    MFSmallWindowSessionPresentationLightweight
                               error:&validationError] ||
        ![self validateStableRecord:mountedRecord
                expectedPresentation:mountedPresentation
                               error:&validationError]) {
        if (error != NULL) {
            *error = validationError;
        }
        return NO;
    }

    MFSmallWindowSessionPresentation originalInteractivePresentation =
        interactiveRecord.presentation;
    MFSmallWindowSessionPresentation originalMountedPresentation =
        mountedRecord.presentation;
    BOOL originalInteractiveRetained =
        interactiveRecord.workspaceFullRetained;
    BOOL originalMountedRetained = mountedRecord.workspaceFullRetained;
    MFSmallWindowSessionRecord *originalFocusedRecord = self.focusedRecord;
    NSUInteger originalRegistryFocusSequence = self.focusSequence;
    NSUInteger originalInteractiveFocusSequence =
        interactiveRecord.focusSequence;
    NSUInteger originalMountedFocusSequence = mountedRecord.focusSequence;
    NSDate *originalInteractiveFocusedAt = interactiveRecord.lastFocusedAt;
    NSDate *originalMountedFocusedAt = mountedRecord.lastFocusedAt;
    void (^rollback)(void) = ^{
        interactiveRecord.presentation = originalInteractivePresentation;
        mountedRecord.presentation = originalMountedPresentation;
        interactiveRecord.workspaceFullRetained = originalInteractiveRetained;
        mountedRecord.workspaceFullRetained = originalMountedRetained;
        self.focusedRecord = originalFocusedRecord;
        self.focusSequence = originalRegistryFocusSequence;
        interactiveRecord.focusSequence = originalInteractiveFocusSequence;
        mountedRecord.focusSequence = originalMountedFocusSequence;
        interactiveRecord.lastFocusedAt = originalInteractiveFocusedAt;
        mountedRecord.lastFocusedAt = originalMountedFocusedAt;
    };

    interactiveRecord.presentation = MFSmallWindowSessionPresentationMini;
    interactiveRecord.workspaceFullRetained = NO;
    mountedRecord.presentation = MFSmallWindowSessionPresentationLightweight;
    mountedRecord.workspaceFullRetained = NO;
    NSError *commitError = nil;
    BOOL committed = [self markRecordFocused:mountedRecord
                                      atDate:date
                                       error:&commitError] &&
        [self validateStableRecord:interactiveRecord
              expectedPresentation:MFSmallWindowSessionPresentationMini
                             error:&commitError] &&
        [self validateStableRecord:mountedRecord
              expectedPresentation:MFSmallWindowSessionPresentationLightweight
                             error:&commitError];
    if (!committed) {
        rollback();
        if (error != NULL) {
            *error = commitError ?: MFRegistryError(
                MFSmallWindowSessionRegistryErrorUnstableRecord,
                @"Role exchange could not commit an exact stable registry state."
            );
        }
        return NO;
    }
    return YES;
}

- (BOOL)validateStableRecord:(MFSmallWindowSessionRecord *)record
        expectedPresentation:
            (MFSmallWindowSessionPresentation)expectedPresentation
                       error:(NSError **)error {
    if (![self containsExactRecord:record]) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorUnknownRecord,
                @"Stable-role validation requires the exact admitted record."
            );
        }
        return NO;
    }
    if (!MFRegistryPresentationIsKnown(expectedPresentation)) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorInvalidPresentation,
                @"Stable-role validation requires a known typed presentation."
            );
        }
        return NO;
    }
    if (record.isTransitionInFlight) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorTransitionInFlight,
                @"An in-flight record cannot satisfy a stable role."
            );
        }
        return NO;
    }
    if (record.presentation != expectedPresentation) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorUnstableRecord,
                @"The record does not own the exact expected stable presentation."
            );
        }
        return NO;
    }
    BOOL retentionMatches = expectedPresentation ==
            MFSmallWindowSessionPresentationNone ?
        record.workspaceFullRetained : !record.workspaceFullRetained;
    if (!retentionMatches) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorUnstableRecord,
                @"Stable presentation and WorkspaceFull retention disagree."
            );
        }
        return NO;
    }
    return [self validateInvariantsWithError:error];
}

- (BOOL)validateInvariantsWithError:(NSError **)error {
    if (self.focusedRecord != nil &&
        ![self containsExactRecord:self.focusedRecord]) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorUnknownRecord,
                @"Focused record is not the exact admitted object."
            );
        }
        return NO;
    }
    if ([self floatingRecordCount] > self.maximumFloatingSessionCount) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorCapacity,
                @"Floating session count exceeds registry capacity."
            );
        }
        return NO;
    }
    NSUInteger interactiveCount = 0;
    NSUInteger mountedCount = 0;
    NSUInteger edgeHiddenCount = 0;
    NSUInteger workspaceFullCount = 0;
    NSMutableSet<NSString *> *processTokens = [NSMutableSet set];
    NSMutableSet<NSString *> *sceneTokens = [NSMutableSet set];
    NSMutableSet<NSString *> *handleTokens = [NSMutableSet set];
    for (MFSmallWindowSessionRecord *record in self.records) {
        if (self.recordsByBundle[record.bundleIdentifier] != record) {
            if (error != NULL) {
                *error = MFRegistryError(
                    MFSmallWindowSessionRegistryErrorDuplicateBundle,
                    @"Bundle-to-record identity is inconsistent."
                );
            }
            return NO;
        }
        if (!MFRegistryPresentationIsKnown(record.presentation)) {
            if (error != NULL) {
                *error = MFRegistryError(
                    MFSmallWindowSessionRegistryErrorInvalidPresentation,
                    @"A record contains an unknown presentation value."
                );
            }
            return NO;
        }
        if (record.workspaceFullRetained &&
            record.presentation != MFSmallWindowSessionPresentationNone) {
            if (error != NULL) {
                *error = MFRegistryError(
                    MFSmallWindowSessionRegistryErrorUnstableRecord,
                    @"WorkspaceFull retention requires presentation None."
                );
            }
            return NO;
        }
        workspaceFullCount += record.workspaceFullRetained ? 1 : 0;
        if (record.presentation == MFSmallWindowSessionPresentationNone &&
            !record.workspaceFullRetained &&
            !record.isTransitionInFlight) {
            if (error != NULL) {
                *error = MFRegistryError(
                    MFSmallWindowSessionRegistryErrorUnstableRecord,
                    @"A non-retained None record must belong to an active transaction."
                );
            }
            return NO;
        }
        interactiveCount += record.isLargeInteractive ? 1 : 0;
        mountedCount += MFRegistryPresentationIsMounted(
            record.presentation) ? 1 : 0;
        edgeHiddenCount += record.presentation == MFSmallWindowSessionPresentationEdgeHidden ? 1 : 0;
        for (NSArray *pair in @[
                @[record.processToken ?: @"", processTokens],
                @[record.sceneToken ?: @"", sceneTokens],
                @[record.handleToken ?: @"", handleTokens]
            ]) {
            NSString *token = pair[0];
            NSMutableSet<NSString *> *seen = pair[1];
            if (token.length == 0) {
                continue;
            }
            if ([seen containsObject:token]) {
                if (error != NULL) {
                    *error = MFRegistryError(
                        MFSmallWindowSessionRegistryErrorIdentityConflict,
                        @"Two floating records share a process, Scene, or handle token."
                    );
                }
                return NO;
            }
            [seen addObject:token];
        }
    }
    if (interactiveCount > 1) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorLargeSessionConflict,
                @"At most one Lightweight interactive session is allowed."
            );
        }
        return NO;
    }
    if (workspaceFullCount > 1) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorLargeSessionConflict,
                @"At most one record may represent the visible WorkspaceFull Base owner."
            );
        }
        return NO;
    }
    if (mountedCount > 1 || edgeHiddenCount > 1) {
        if (error != NULL) {
            *error = MFRegistryError(
                MFSmallWindowSessionRegistryErrorMountedSessionConflict,
                @"At most one Mini and one EdgeHidden session are allowed."
            );
        }
        return NO;
    }
    return YES;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    NSMutableArray<NSDictionary<NSString *, id> *> *records =
        [NSMutableArray array];
    for (MFSmallWindowSessionRecord *record in self.records) {
        [records addObject:@{
            @"bundleIdentifier": record.bundleIdentifier,
            @"recordIdentifier": record.recordIdentifier,
            @"presentation": @(record.presentation),
            @"largeInteractive": @(record.isLargeInteractive),
            @"transitionInFlight": @(record.isTransitionInFlight),
            @"workspaceFullRetained": @(record.workspaceFullRetained),
            @"focusSequence": @(record.focusSequence),
            @"processToken": record.processToken ?: @"",
            @"sceneToken": record.sceneToken ?: @"",
            @"handleToken": record.handleToken ?: @"",
            @"underlayBundleIdentifier":
                record.underlayBundleIdentifier ?: @""
        }];
    }
    return @{
        @"maximumFloatingSessionCount": @(self.maximumFloatingSessionCount),
        @"recordCount": @(records.count),
        @"floatingRecordCount": @([self floatingRecordCount]),
        @"focusedBundleIdentifier":
            self.focusedRecord.bundleIdentifier ?: @"",
        @"records": records,
        @"invariantsValid": @([self validateInvariantsWithError:NULL])
    };
}

@end
