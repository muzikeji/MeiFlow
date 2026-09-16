#import <Foundation/Foundation.h>

#import "../SmallWindow/Core/MFSmallWindowSessionRegistry.h"

@interface MFFocusRejectingSessionRegistry : MFSmallWindowSessionRegistry

@property (nonatomic, assign) BOOL rejectFocusUpdates;

@end

@implementation MFFocusRejectingSessionRegistry

- (BOOL)markRecordFocused:(MFSmallWindowSessionRecord *)record
                    atDate:(NSDate *)date
                     error:(NSError **)error {
    if (!self.rejectFocusUpdates) {
        return [super markRecordFocused:record atDate:date error:error];
    }
    if (error != NULL) {
        *error = [NSError errorWithDomain:MFSmallWindowSessionRegistryErrorDomain
                                     code:999
                                 userInfo:@{
            NSLocalizedDescriptionKey: @"Injected focus commit failure."
        }];
    }
    return NO;
}

@end

static NSDate *MFDate(NSTimeInterval value) {
    return [NSDate dateWithTimeIntervalSince1970:value];
}

static MFSmallWindowSessionRecord *MFAdmit(
    MFSmallWindowSessionRegistry *registry,
    NSString *bundleIdentifier,
    NSTimeInterval time
) {
    NSError *error = nil;
    MFSmallWindowSessionRecord *record = [registry
        admitBundleIdentifier:bundleIdentifier atDate:MFDate(time) error:&error];
    NSCAssert(record != nil && error == nil, @"Admission failed: %@", error);
    NSCAssert(record.presentation == MFSmallWindowSessionPresentationNone &&
              record.isTransitionInFlight &&
              !record.workspaceFullRetained,
              @"A newly admitted None record must belong to its open transaction.");
    return record;
}

static void MFSetPresentation(
    MFSmallWindowSessionRegistry *registry,
    MFSmallWindowSessionRecord *record,
    MFSmallWindowSessionPresentation presentation
) {
    NSError *error = nil;
    BOOL updated = [registry updateRecord:record
                             presentation:presentation
                                    error:&error];
    NSCAssert(updated && error == nil, @"Presentation failed: %@", error);
    record.transitionInFlight = NO;
}

static void MFCommitWorkspaceFullRetained(
    MFSmallWindowSessionRegistry *registry,
    MFSmallWindowSessionRecord *record
) {
    record.transitionInFlight = YES;
    NSError *error = nil;
    BOOL updated = [registry updateRecord:record
                             presentation:MFSmallWindowSessionPresentationNone
                                    error:&error];
    NSCAssert(updated && error == nil,
              @"WorkspaceFull presentation release failed: %@", error);
    record.workspaceFullRetained = YES;
    record.transitionInFlight = NO;
}

static void MFAssertValid(MFSmallWindowSessionRegistry *registry) {
    NSError *error = nil;
    NSCAssert([registry validateInvariantsWithError:&error],
             @"Registry invariant failed: %@", error);
}

static void MFAssertStable(
    MFSmallWindowSessionRegistry *registry,
    MFSmallWindowSessionRecord *record,
    MFSmallWindowSessionPresentation presentation
) {
    NSError *error = nil;
    NSCAssert([registry validateStableRecord:record
                        expectedPresentation:presentation
                                       error:&error],
              @"Expected exact stable role %lu: %@",
              (unsigned long)presentation,
              error);
}

static MFSmallWindowSessionRegistry *MFRegistry(void) {
    return [[MFSmallWindowSessionRegistry alloc]
        initWithMaximumFloatingSessionCount:2];
}

static void MFTestDuplicateSelectionReusesInteractiveRecord(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *wechat = MFAdmit(
        registry, @"com.tencent.xin", 1.0);
    MFSetPresentation(registry, wechat,
                      MFSmallWindowSessionPresentationLightweight);

    MFSmallWindowSessionSelectionPlan *plan = [registry
        selectionPlanForBundleIdentifier:@"com.tencent.xin"
                                   atDate:MFDate(2.0)];
    NSCAssert(plan.kind == MFSmallWindowSessionSelectionFocusExisting &&
              plan.existingRecord == wechat,
              @"Selecting the main App must reuse its exact record.");
    NSCAssert(plan.interactiveRecordToMount == nil &&
              plan.interactiveRecordToReplace == nil &&
              !plan.requiresAtomicRoleExchange,
              @"Selecting the existing main App must be a no-op.");

    NSError *duplicateError = nil;
    NSCAssert([registry admitBundleIdentifier:@"com.tencent.xin"
                                       atDate:MFDate(2.0)
                                        error:&duplicateError] == nil &&
              duplicateError != nil,
              @"Duplicate bundle admission unexpectedly succeeded.");
    MFAssertValid(registry);
}

static void MFTestSecondSelectionMountsCurrentInteractive(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *wechat = MFAdmit(registry, @"app.a", 1.0);
    MFSetPresentation(registry, wechat,
                      MFSmallWindowSessionPresentationLightweight);

    MFSmallWindowSessionSelectionPlan *plan = [registry
        selectionPlanForBundleIdentifier:@"app.b" atDate:MFDate(2.0)];
    NSCAssert(plan.kind == MFSmallWindowSessionSelectionAdmitNew &&
              plan.interactiveRecordToMount == wechat &&
              plan.interactiveRecordToReplace == nil,
              @"A second App must mount the current main App before admission.");

    MFSetPresentation(registry, wechat,
                      MFSmallWindowSessionPresentationMini);
    MFSmallWindowSessionRecord *douyin = MFAdmit(registry, @"app.b", 2.0);
    MFSetPresentation(registry, douyin,
                      MFSmallWindowSessionPresentationLightweight);
    NSCAssert(registry.interactiveRecord == douyin &&
              registry.mountedRecord == wechat &&
              registry.records.count == 2,
              @"Registry did not form one main plus one mounted role.");
    MFAssertValid(registry);
}

static void MFTestNewSelectionsRotateLightweightIntoMini(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *mini = MFAdmit(registry, @"app.a", 1.0);
    MFSetPresentation(registry, mini, MFSmallWindowSessionPresentationMini);
    MFSmallWindowSessionRecord *light = MFAdmit(registry, @"app.b", 2.0);
    MFSetPresentation(registry, light, MFSmallWindowSessionPresentationLightweight);
    for (NSString *next in @[@"app.c", @"app.d", @"app.e"]) {
        MFSmallWindowSessionSelectionPlan *plan = [registry
            selectionPlanForBundleIdentifier:next atDate:MFDate(3.0)];
        NSCAssert(plan.kind == MFSmallWindowSessionSelectionAdmitNew &&
                  plan.miniRecordToReplace == mini &&
                  plan.interactiveRecordToMount == light &&
                  plan.interactiveRecordToReplace == nil,
                  @"New task must retire old Mini, preserve current Lightweight as next Mini.");
        NSCAssert(registry.miniRecord == mini && registry.interactiveRecord == light,
                  @"Computing the plan must not mutate roles.");
        NSError *error = nil;
        NSCAssert([registry admitBundleIdentifier:next atDate:MFDate(3.0) error:&error] == nil,
                  @"Opening must wait for old Mini retirement.");
        NSCAssert(![registry updateRecord:light presentation:MFSmallWindowSessionPresentationMini error:&error],
                  @"Demotion must wait for old Mini retirement.");
        NSCAssert([registry removeRecord:mini error:&error], @"Retirement failed: %@", error);
        plan = [registry selectionPlanForBundleIdentifier:next atDate:MFDate(3.0)];
        NSCAssert(plan.miniRecordToReplace == nil && plan.interactiveRecordToMount == light,
                  @"After retirement, replay must demote the previous Lightweight.");
        MFSetPresentation(registry, light, MFSmallWindowSessionPresentationMini);
        mini = light;
        light = MFAdmit(registry, next, 3.0);
        MFSetPresentation(registry, light, MFSmallWindowSessionPresentationLightweight);
        NSCAssert(registry.miniRecord == mini && registry.interactiveRecord == light,
                  @"Repeated opens must keep the most recent two tasks in order.");
        MFAssertValid(registry);
    }
}

static void MFTestMountedSelectionUsesAtomicRoleExchange(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *mountedA = MFAdmit(registry, @"app.a", 1.0);
    MFSetPresentation(registry, mountedA,
                      MFSmallWindowSessionPresentationMini);
    MFSmallWindowSessionRecord *interactiveB = MFAdmit(
        registry, @"app.b", 2.0);
    MFSetPresentation(registry, interactiveB,
                      MFSmallWindowSessionPresentationLightweight);

    MFSmallWindowSessionSelectionPlan *plan = [registry
        selectionPlanForBundleIdentifier:@"app.a" atDate:MFDate(3.0)];
    NSCAssert(plan.kind == MFSmallWindowSessionSelectionFocusExisting &&
              plan.existingRecord == mountedA &&
              plan.interactiveRecordToMount == interactiveB &&
              plan.requiresAtomicRoleExchange,
              @"Selecting Mini must request an atomic role exchange.");

    NSError *exchangeError = nil;
    NSCAssert([registry exchangeInteractiveRecord:interactiveB
                                withMountedRecord:mountedA
                                     focusedAtDate:MFDate(3.0)
                                             error:&exchangeError],
              @"Atomic role exchange failed: %@", exchangeError);
    NSCAssert(registry.interactiveRecord == mountedA &&
              mountedA.presentation ==
                  MFSmallWindowSessionPresentationLightweight &&
              registry.mountedRecord == interactiveB &&
              interactiveB.presentation ==
                  MFSmallWindowSessionPresentationMini &&
              registry.focusedRecord == mountedA,
              @"Atomic role exchange committed the wrong roles.");
    MFAssertValid(registry);
}

static void MFTestInteractivePushUsesSameAtomicExchange(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *interactiveA = MFAdmit(
        registry, @"app.a", 1.0);
    MFSetPresentation(registry, interactiveA,
                      MFSmallWindowSessionPresentationLightweight);
    MFSmallWindowSessionRecord *mountedB = MFAdmit(registry, @"app.b", 2.0);
    MFSetPresentation(registry, mountedB,
                      MFSmallWindowSessionPresentationMini);

    NSError *sequentialError = nil;
    NSCAssert(![registry updateRecord:interactiveA
                            presentation:MFSmallWindowSessionPresentationMini
                                   error:&sequentialError] &&
              sequentialError != nil,
              @"A second mounted slot was exposed during a sequential swap.");

    NSError *exchangeError = nil;
    NSCAssert([registry exchangeInteractiveRecord:interactiveA
                                withMountedRecord:mountedB
                                     focusedAtDate:MFDate(3.0)
                                             error:&exchangeError],
              @"Main-window upward push could not atomically exchange roles: %@",
              exchangeError);
    NSCAssert(registry.interactiveRecord == mountedB &&
              registry.mountedRecord == interactiveA,
              @"Main-window upward push did not swap main and mounted roles.");
    MFAssertValid(registry);
}

static void MFTestFullscreenHandoffLeavesMountedRecordUntouched(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *mountedA = MFAdmit(registry, @"app.a", 1.0);
    MFSetPresentation(registry, mountedA,
                      MFSmallWindowSessionPresentationMini);
    MFSmallWindowSessionRecord *interactiveB = MFAdmit(
        registry, @"app.b", 2.0);
    MFSetPresentation(registry, interactiveB,
                      MFSmallWindowSessionPresentationLightweight);

    MFCommitWorkspaceFullRetained(registry, interactiveB);
    NSCAssert(registry.interactiveRecord == nil &&
              registry.mountedRecord == mountedA &&
              mountedA.presentation == MFSmallWindowSessionPresentationMini,
              @"Main-to-fullscreen handoff hid or changed the mounted sibling.");

    MFSmallWindowSessionSelectionPlan *openC = [registry
        selectionPlanForBundleIdentifier:@"app.c" atDate:MFDate(3.0)];
    NSCAssert(openC.kind == MFSmallWindowSessionSelectionAdmitNew &&
              openC.interactiveRecordToMount == nil &&
              openC.interactiveRecordToReplace == nil,
              @"A visible mounted sibling must leave the empty main slot available.");
    MFAssertValid(registry);
}

static void MFTestRetainedFullscreenRotatesCurrentRoles(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *retainedA = MFAdmit(registry, @"app.a", 1.0);
    MFCommitWorkspaceFullRetained(registry, retainedA);
    MFSmallWindowSessionRecord *mountedB = MFAdmit(registry, @"app.b", 2.0);
    MFSetPresentation(registry, mountedB,
                      MFSmallWindowSessionPresentationMini);
    MFSmallWindowSessionRecord *interactiveC = MFAdmit(
        registry, @"app.c", 3.0);
    MFSetPresentation(registry, interactiveC,
                      MFSmallWindowSessionPresentationLightweight);

    MFSmallWindowSessionSelectionPlan *plan = [registry
        selectionPlanForBundleIdentifier:@"app.a" atDate:MFDate(4.0)];
    NSCAssert(plan.kind == MFSmallWindowSessionSelectionFocusExisting &&
              plan.existingRecord == retainedA &&
              plan.miniRecordToReplace == mountedB &&
              plan.interactiveRecordToMount == interactiveC &&
              plan.interactiveRecordToReplace == nil,
              @"Retained fullscreen recovery must retire old Mini and preserve the current Lightweight.");
    MFAssertValid(registry);
}

static void MFTestIdentityUniqueness(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *first = MFAdmit(registry, @"app.a", 1.0);
    MFSmallWindowSessionRecord *second = MFAdmit(registry, @"app.b", 2.0);
    first.sceneToken = @"scene-1";
    first.handleToken = @"handle-1";
    first.processToken = @"process-1";
    second.sceneToken = @"scene-1";

    NSError *error = nil;
    NSCAssert(![registry validateInvariantsWithError:&error] && error != nil,
              @"Shared Scene identity across bundles was not rejected.");
    second.sceneToken = @"scene-2";
    second.handleToken = @"handle-2";
    second.processToken = @"process-2";
    MFAssertValid(registry);
}

static void MFTestTransitionFailsClosed(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *wechat = MFAdmit(
        registry, @"com.tencent.xin", 1.0);
    wechat.transitionInFlight = YES;
    MFSmallWindowSessionSelectionPlan *plan = [registry
        selectionPlanForBundleIdentifier:@"com.tencent.mqq"
                                   atDate:MFDate(2.0)];
    NSCAssert(plan.kind == MFSmallWindowSessionSelectionRejected &&
              [plan.rejectionReason isEqualToString:
                  @"session-transition-in-flight"],
              @"In-flight transition did not fail closed.");
    NSCAssert(registry.records.count == 1,
              @"Rejected plan mutated registry state.");
}

static void MFTestCapacityIsHardCappedAtThreeFloatingRoles(void) {
    MFSmallWindowSessionRegistry *registry =
        [[MFSmallWindowSessionRegistry alloc]
            initWithMaximumFloatingSessionCount:9];
    NSCAssert(registry.maximumFloatingSessionCount == 3,
              @"Product registry allowed more than three floating roles.");
}

static void MFTestNoneRequiresTransactionOrWorkspaceRetention(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *record = MFAdmit(registry, @"app.a", 1.0);
    MFSetPresentation(registry, record,
                      MFSmallWindowSessionPresentationLightweight);

    NSError *error = nil;
    NSCAssert(![registry updateRecord:record
                           presentation:MFSmallWindowSessionPresentationNone
                                  error:&error] && error != nil,
              @"A stable floating record escaped to unowned None.");
    NSCAssert(record.presentation ==
                  MFSmallWindowSessionPresentationLightweight,
              @"Rejected None transition mutated the stable role.");
    MFAssertStable(registry, record,
                   MFSmallWindowSessionPresentationLightweight);

    record.transitionInFlight = YES;
    error = nil;
    NSCAssert([registry updateRecord:record
                          presentation:MFSmallWindowSessionPresentationNone
                                 error:&error] && error == nil,
              @"A transaction could not temporarily own None: %@", error);
    MFAssertValid(registry);
    error = nil;
    NSCAssert(![registry validateStableRecord:record
                       expectedPresentation:
                           MFSmallWindowSessionPresentationNone
                                      error:&error] && error != nil,
              @"An in-flight None record was reported as stable.");

    record.workspaceFullRetained = YES;
    record.transitionInFlight = NO;
    MFAssertStable(registry, record, MFSmallWindowSessionPresentationNone);

    record.presentation = MFSmallWindowSessionPresentationMini;
    error = nil;
    NSCAssert(![registry validateInvariantsWithError:&error] && error != nil,
              @"WorkspaceFull retention was accepted with a floating role.");
    record.presentation = MFSmallWindowSessionPresentationNone;
    MFAssertValid(registry);
}

static void MFTestFloatingCommitClearsWorkspaceRetention(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *record = MFAdmit(registry, @"app.a", 1.0);
    MFCommitWorkspaceFullRetained(registry, record);

    record.transitionInFlight = YES;
    NSError *error = nil;
    NSCAssert([registry updateRecord:record
                          presentation:
                              MFSmallWindowSessionPresentationLightweight
                                 error:&error] && error == nil,
              @"Retained record could not re-enter floating: %@", error);
    NSCAssert(!record.workspaceFullRetained,
              @"Floating commit retained stale WorkspaceFull ownership.");
    record.transitionInFlight = NO;
    MFAssertStable(registry, record,
                   MFSmallWindowSessionPresentationLightweight);
}

static void MFTestStableRoleValidationIsExactAndTyped(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *record = MFAdmit(registry, @"app.a", 1.0);
    MFSetPresentation(registry, record,
                      MFSmallWindowSessionPresentationMini);
    MFAssertStable(registry, record, MFSmallWindowSessionPresentationMini);

    NSError *error = nil;
    NSCAssert(![registry validateStableRecord:record
                       expectedPresentation:
                           MFSmallWindowSessionPresentationEdgeHidden
                                      error:&error] && error != nil,
              @"Exact stable-role validation accepted the wrong presentation.");
    error = nil;
    NSCAssert(![registry validateStableRecord:record
                       expectedPresentation:
                           (MFSmallWindowSessionPresentation)99
                                      error:&error] && error != nil,
              @"Stable-role validation accepted an unknown typed value.");

    record.transitionInFlight = YES;
    error = nil;
    NSCAssert(![registry validateStableRecord:record
                       expectedPresentation:
                           MFSmallWindowSessionPresentationMini
                                      error:&error] && error != nil,
              @"An in-flight Mini was reported as stable.");
    record.transitionInFlight = NO;

    MFSmallWindowSessionRegistry *otherRegistry = MFRegistry();
    MFSmallWindowSessionRecord *foreign = MFAdmit(
        otherRegistry, @"app.foreign", 2.0);
    MFSetPresentation(otherRegistry, foreign,
                      MFSmallWindowSessionPresentationLightweight);
    error = nil;
    NSCAssert(![registry validateStableRecord:foreign
                       expectedPresentation:
                           MFSmallWindowSessionPresentationLightweight
                                      error:&error] && error != nil,
              @"Stable-role validation accepted a foreign record identity.");
    MFAssertValid(registry);
}

static void MFTestExchangeRollbackRestoresEveryRegistryField(void) {
    MFFocusRejectingSessionRegistry *registry =
        [[MFFocusRejectingSessionRegistry alloc]
            initWithMaximumFloatingSessionCount:2];
    MFSmallWindowSessionRecord *interactive = MFAdmit(
        registry, @"app.interactive", 1.0);
    MFSetPresentation(registry, interactive,
                      MFSmallWindowSessionPresentationLightweight);
    MFSmallWindowSessionRecord *mounted = MFAdmit(
        registry, @"app.mounted", 2.0);
    MFSetPresentation(registry, mounted,
                      MFSmallWindowSessionPresentationMini);

    MFSmallWindowSessionRecord *originalFocused = registry.focusedRecord;
    NSUInteger originalInteractiveFocus = interactive.focusSequence;
    NSUInteger originalMountedFocus = mounted.focusSequence;
    NSDate *originalMountedDate = mounted.lastFocusedAt;
    registry.rejectFocusUpdates = YES;

    NSError *error = nil;
    NSCAssert(![registry exchangeInteractiveRecord:interactive
                                  withMountedRecord:mounted
                                       focusedAtDate:MFDate(3.0)
                                               error:&error] && error != nil,
              @"Injected focus failure unexpectedly committed role exchange.");
    NSCAssert(interactive.presentation ==
                  MFSmallWindowSessionPresentationLightweight &&
              mounted.presentation ==
                  MFSmallWindowSessionPresentationMini &&
              registry.interactiveRecord == interactive &&
              registry.mountedRecord == mounted &&
              registry.focusedRecord == originalFocused &&
              interactive.focusSequence == originalInteractiveFocus &&
              mounted.focusSequence == originalMountedFocus &&
              [mounted.lastFocusedAt isEqualToDate:originalMountedDate],
              @"Failed atomic exchange did not restore exact registry state.");
    registry.rejectFocusUpdates = NO;
    MFAssertValid(registry);
}

static void MFTestExchangeRejectsUnstableInputWithoutMutation(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *interactive = MFAdmit(
        registry, @"app.interactive", 1.0);
    MFSetPresentation(registry, interactive,
                      MFSmallWindowSessionPresentationLightweight);
    MFSmallWindowSessionRecord *mounted = MFAdmit(
        registry, @"app.mounted", 2.0);
    MFSetPresentation(registry, mounted,
                      MFSmallWindowSessionPresentationMini);

    interactive.transitionInFlight = YES;
    NSError *error = nil;
    NSCAssert(![registry exchangeInteractiveRecord:interactive
                                  withMountedRecord:mounted
                                       focusedAtDate:MFDate(3.0)
                                               error:&error] && error != nil,
              @"Exchange accepted an in-flight role.");
    NSCAssert(interactive.presentation ==
                  MFSmallWindowSessionPresentationLightweight &&
              mounted.presentation == MFSmallWindowSessionPresentationMini,
              @"Rejected in-flight exchange changed roles.");
    interactive.transitionInFlight = NO;

    mounted.workspaceFullRetained = YES;
    error = nil;
    NSCAssert(![registry exchangeInteractiveRecord:interactive
                                  withMountedRecord:mounted
                                       focusedAtDate:MFDate(4.0)
                                               error:&error] && error != nil,
              @"Exchange silently repaired an invalid retained mounted role.");
    NSCAssert(interactive.presentation ==
                  MFSmallWindowSessionPresentationLightweight &&
              mounted.presentation == MFSmallWindowSessionPresentationMini &&
              mounted.workspaceFullRetained,
              @"Rejected invalid-role exchange partially mutated records.");
    mounted.workspaceFullRetained = NO;
    MFAssertValid(registry);
}

static void MFTestSelectionFailsClosedOnStableNoneWithoutOwner(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *record = MFAdmit(registry, @"app.a", 1.0);
    record.transitionInFlight = NO;

    MFSmallWindowSessionSelectionPlan *plan = [registry
        selectionPlanForBundleIdentifier:@"app.a" atDate:MFDate(2.0)];
    NSCAssert(plan.kind == MFSmallWindowSessionSelectionRejected &&
              [plan.rejectionReason isEqualToString:
                  @"session-registry-invariant-violation"],
              @"Selection continued from an unowned stable None record.");
}

static void MFTestExternalTakeoverRemovalRejectsLateRecordABA(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *retiredMini = MFAdmit(
        registry, @"com.tencent.xin", 1.0);
    MFSetPresentation(registry, retiredMini,
                      MFSmallWindowSessionPresentationMini);
    retiredMini.sceneToken = @"scene-old";
    retiredMini.handleToken = @"handle-old";
    retiredMini.processToken = @"process-old";
    retiredMini.operationGeneration = 41;
    retiredMini.transitionInFlight = YES;

    NSError *removeError = nil;
    NSCAssert([registry removeRecord:retiredMini error:&removeError] &&
              removeError == nil && registry.records.count == 0,
              @"Exact external takeover could not terminally remove Mini: %@",
              removeError);

    MFSmallWindowSessionRecord *replacement = MFAdmit(
        registry, @"com.tencent.xin", 2.0);
    MFSetPresentation(registry, replacement,
                      MFSmallWindowSessionPresentationLightweight);
    replacement.sceneToken = @"scene-new";
    replacement.handleToken = @"handle-new";
    replacement.processToken = @"process-new";
    replacement.operationGeneration = 42;

    NSError *lateRemovalError = nil;
    NSCAssert(![registry removeRecord:retiredMini
                              error:&lateRemovalError] &&
              lateRemovalError != nil,
              @"A late old-generation callback removed the replacement.");
    MFSmallWindowSessionSelectionPlan *plan = [registry
        selectionPlanForBundleIdentifier:@"com.tencent.xin"
                                   atDate:MFDate(3.0)];
    NSCAssert([registry recordForBundleIdentifier:@"com.tencent.xin"] ==
                  replacement &&
              registry.interactiveRecord == replacement &&
              registry.focusedRecord == replacement &&
              replacement.presentation ==
                  MFSmallWindowSessionPresentationLightweight &&
              replacement.operationGeneration == 42 &&
              plan.kind == MFSmallWindowSessionSelectionFocusExisting &&
              plan.existingRecord == replacement,
              @"Late owner/callback ABA changed or revived the retired Mini.");
    MFAssertValid(registry);
}

static void MFTestWorkspaceFullBaseOwnerIsUnique(void) {
    MFSmallWindowSessionRegistry *registry = MFRegistry();
    MFSmallWindowSessionRecord *baseA = MFAdmit(
        registry, @"app.base-a", 1.0);
    MFCommitWorkspaceFullRetained(registry, baseA);
    MFSmallWindowSessionRecord *baseB = MFAdmit(
        registry, @"app.base-b", 2.0);
    MFCommitWorkspaceFullRetained(registry, baseB);

    NSError *error = nil;
    NSCAssert(![registry validateInvariantsWithError:&error] && error != nil,
              @"Two records simultaneously claimed the WorkspaceFull Base owner.");
}

int main(void) {
    @autoreleasepool {
        MFTestDuplicateSelectionReusesInteractiveRecord();
        MFTestSecondSelectionMountsCurrentInteractive();
        MFTestNewSelectionsRotateLightweightIntoMini();
        MFTestMountedSelectionUsesAtomicRoleExchange();
        MFTestInteractivePushUsesSameAtomicExchange();
        MFTestFullscreenHandoffLeavesMountedRecordUntouched();
        MFTestRetainedFullscreenRotatesCurrentRoles();
        MFTestIdentityUniqueness();
        MFTestTransitionFailsClosed();
        MFTestCapacityIsHardCappedAtThreeFloatingRoles();
        MFTestNoneRequiresTransactionOrWorkspaceRetention();
        MFTestFloatingCommitClearsWorkspaceRetention();
        MFTestStableRoleValidationIsExactAndTyped();
        MFTestExchangeRollbackRestoresEveryRegistryField();
        MFTestExchangeRejectsUnstableInputWithoutMutation();
        MFTestSelectionFailsClosedOnStableNoneWithoutOwner();
        MFTestExternalTakeoverRemovalRejectsLateRecordABA();
        MFTestWorkspaceFullBaseOwnerIsUnique();
        puts("MFSmallWindowSessionRegistryTests passed");
    }
    return 0;
}
