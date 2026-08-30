#import "MFDouyinAccountScopeMetadataProbe.h"

#import <mach/mach_time.h>

#import "MFQuickReplyPlatform.h"

static NSUInteger const MFDouyinAccountScope191MaximumSurfaceScans = 4;
static NSUInteger const MFDouyinAccountScope191MaximumObservedControllerClasses = 24;

@interface MFDouyinAccountScopeMetadataProbe ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL startupScanScheduled;
@property (nonatomic, assign) BOOL startupScanCompleted;
@property (nonatomic, assign) NSUInteger executedSurfaceScanCount;
@property (nonatomic, assign) NSUInteger observedControllerClassCount;
@property (nonatomic, assign) uint64_t processSequence;
@property (nonatomic, assign) uint64_t scanSequence;
@property (nonatomic, strong) dispatch_queue_t scanQueue;
@property (nonatomic, strong) NSMutableSet<NSString *> *observedControllerClassNames;
@property (nonatomic, strong) NSMutableSet<NSString *> *scannedAccountSurfaceClassNames;
@end

static NSString *MFDouyinAccountScope191LogValue(NSString *value, NSUInteger maximumBytes) {
    return MFAccountScopeMetadataPercentEncodeLogValue(value ?: @"", maximumBytes) ?: @"";
}

static NSString *MFDouyinAccountScope191Boolean(BOOL value) {
    return value ? @"1" : @"0";
}

static NSString *MFDouyinAccountScope191TerminalReason(
    MFAccountScopeMetadataScanResult *result
) {
    NSString *reason = MFAccountScopeMetadataTerminalReasonToken(
        result.terminalReason
    );
    if (![reason isEqualToString:@"no-candidate"]) {
        return reason;
    }
    if (result.unresolvedImageCount > 0) {
        return @"image-ownership-unresolved";
    }
    if (result.truncated) {
        return @"result-limit";
    }
    return reason;
}

MFAccountScopeMetadataScanConfiguration *MFDouyinAccountScope191Configuration(void) {
    static MFAccountScopeMetadataScanConfiguration *configuration;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        configuration = [[MFAccountScopeMetadataScanConfiguration alloc]
            initWithPlatformIdentifier:@"douyin"
            ownerDiscoveryTokens:[NSSet setWithArray:@[
                @"account", @"profile", @"passport", @"login", @"auth",
                @"authentication", @"authorization", @"identity", @"user",
                @"manager", @"service", @"center", @"context", @"current",
                @"active", @"default", @"aweme"
            ]]
            strongAccountAnchorTokens:[NSSet setWithArray:@[
                @"account", @"profile", @"passport", @"login", @"auth",
                @"authentication", @"authorization", @"identity"
            ]]
            currentTokens:[NSSet setWithArray:@[
                @"current", @"active", @"self", @"local", @"default"
            ]]
            loginTokens:[NSSet setWithArray:@[
                @"login", @"signin", @"signon", @"authorize", @"authorization"
            ]]
            logoutTokens:[NSSet setWithArray:@[
                @"logout", @"signout", @"logoff"
            ]]
            switchTokens:[NSSet setWithArray:@[
                @"switch", @"change", @"changed", @"update", @"updated",
                @"replace", @"replaced"
            ]]
            conversationExclusionTokens:[NSSet setWithArray:@[
                @"peer", @"contact", @"conversation", @"chat", @"message", @"session"
            ]]];
    });
    return configuration;
}

@implementation MFDouyinAccountScopeMetadataProbe

+ (instancetype)sharedProbe {
    static MFDouyinAccountScopeMetadataProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [[self alloc] init];
    });
    return probe;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _processSequence = 1;
        _scanQueue = dispatch_queue_create(
            "com.xcode.meiflow.account-abi-191.douyin",
            DISPATCH_QUEUE_SERIAL
        );
        _observedControllerClassNames = [NSMutableSet set];
        _scannedAccountSurfaceClassNames = [NSMutableSet set];
    }
    return self;
}

- (void)start {
    if (!MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformDouyin)) {
        return;
    }
    static dispatch_once_t startupScheduleOnceToken;
    dispatch_once(&startupScheduleOnceToken, ^{
        dispatch_async(self.scanQueue, ^{
            if (!MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformDouyin)) {
                return;
            }
            self.started = YES;
            self.startupScanScheduled = YES;
            [self executeScanForTrigger:@"startup"
                           triggerSource:@"startup-background-queue"
                      existingHookReused:NO];
            self.startupScanCompleted = YES;
        });
    });
}

- (void)observeVisibleControllerClassName:(NSString *)controllerClassName {
    if (!MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformDouyin)) {
        return;
    }
    if (![NSThread isMainThread]) {
        return;
    }
    NSString *copiedClassName = [controllerClassName copy];
    NSData *classNameData = [copiedClassName dataUsingEncoding:NSUTF8StringEncoding
                                         allowLossyConversion:NO];
    if (classNameData == nil ||
        classNameData.length == 0 ||
        classNameData.length > MFAccountScopeMetadataMaximumIdentifierBytes) {
        return;
    }
    dispatch_async(self.scanQueue, ^{
        if (!MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformDouyin)) {
            return;
        }
        if ([self.observedControllerClassNames containsObject:copiedClassName]) {
            [self emitSuppressedSummaryForReason:@"duplicate-surface"];
            return;
        }
        if (self.observedControllerClassCount >=
            MFDouyinAccountScope191MaximumObservedControllerClasses) {
            [self emitSuppressedSummaryForReason:@"observed-class-limit"];
            return;
        }
        [self.observedControllerClassNames addObject:copiedClassName];
        self.observedControllerClassCount = self.observedControllerClassNames.count;
        if (!MFAccountScopeMetadataIdentifierLooksLikeAccountSurface(copiedClassName)) {
            [self emitSuppressedSummaryForReason:@"surface-not-relevant"];
            return;
        }
        if ([self.scannedAccountSurfaceClassNames containsObject:copiedClassName]) {
            [self emitSuppressedSummaryForReason:@"duplicate-surface"];
            return;
        }
        if (self.executedSurfaceScanCount >= MFDouyinAccountScope191MaximumSurfaceScans) {
            [self emitSuppressedSummaryForReason:@"surface-scan-limit"];
            return;
        }
        [self.scannedAccountSurfaceClassNames addObject:copiedClassName];
        self.executedSurfaceScanCount += 1;
        [self executeScanForTrigger:@"account-surface"
                       triggerSource:@"existing-platform-view-did-appear"
                  existingHookReused:YES];
    });
}

- (void)executeScanForTrigger:(NSString *)trigger
                 triggerSource:(NSString *)triggerSource
            existingHookReused:(BOOL)existingHookReused {
    if (!MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformDouyin)) {
        return;
    }
    self.scanSequence += 1;
    uint64_t startTime = mach_continuous_time();
    MFAccountScopeMetadataScanResult *result =
        MFAccountScopeMetadataScanRuntime(MFDouyinAccountScope191Configuration());
    uint64_t endTime = mach_continuous_time();
    mach_timebase_info_data_t timebase;
    mach_timebase_info(&timebase);
    uint64_t durationMs = ((endTime - startTime) * timebase.numer) /
        (timebase.denom * 1000000ULL);
    NSUInteger accountValue = 0;
    NSUInteger currentAccount = 0;
    NSUInteger login = 0;
    NSUInteger logout = 0;
    NSUInteger switching = 0;
    for (MFAccountScopeMetadataCandidate *candidate in result.candidates) {
        switch (candidate.candidateKind) {
            case MFAccountScopeMetadataCandidateKindAccountValueMetadata: accountValue += 1; break;
            case MFAccountScopeMetadataCandidateKindCurrentAccountGetterMetadata: currentAccount += 1; break;
            case MFAccountScopeMetadataCandidateKindLoginTransitionNamedMetadata: login += 1; break;
            case MFAccountScopeMetadataCandidateKindLogoutTransitionNamedMetadata: logout += 1; break;
            case MFAccountScopeMetadataCandidateKindSwitchTransitionNamedMetadata: switching += 1; break;
        }
        [self emitCandidate:candidate
                    trigger:trigger
              triggerSource:triggerSource
         existingHookReused:existingHookReused];
    }
    BOOL evidenceComplete = result.evidenceComplete && !result.truncated &&
        result.unresolvedImageCount == 0;
    NSString *reason = MFDouyinAccountScope191TerminalReason(result);
    if (result.truncated || result.unresolvedImageCount > 0) {
        evidenceComplete = NO;
    }
    [self emitSummaryForTrigger:trigger
                  triggerSource:triggerSource
             existingHookReused:existingHookReused
                       executed:YES
                         reason:reason
                         result:result
                   accountValue:accountValue
                  currentAccount:currentAccount
                           login:login
                          logout:logout
                         switching:switching
                evidenceComplete:evidenceComplete
                      durationMs:durationMs];
}

- (void)emitCandidate:(MFAccountScopeMetadataCandidate *)candidate
              trigger:(NSString *)trigger
        triggerSource:(NSString *)triggerSource
   existingHookReused:(BOOL)existingHookReused {
    NSLog(@"account-abi-191 event=candidate platform=douyin processSequence=%llu scan=%llu trigger=%@ triggerSource=%@ existingHookReused=%@ category=%@ memberKind=%@ ruleVersion=%@ class=%@ member=%@ directOwner=%@ ownerIdentityMatchesScannedClass=%@ types=%@ arguments=%lu propertyAttributes=%@ ownerImage=%@ implementationImage=%@ ownerImageOrigin=%@ implementationImageOrigin=%@ offsetKnown=%@ offset=%llu offsetDiagnosticOnly=1 strongAccountAnchorMatched=%@ memberStrongAccountAnchorMatched=%@ derivedCurrentUserSubjectMatched=%@ genericContainerOnly=%@ conversationExcluded=%@ getterShapeMatched=%@ transitionNameMatched=%@ classificationRuleMatched=%@ metadataOnly=1 mainThread=0 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 kvcRead=0 ivarRead=0 objectValueRead=0 accountValueRead=0 accountValueLogged=0 uinRead=0 uinLogged=0 uidRead=0 uidLogged=0 nicknameRead=0 nicknameLogged=0 identityRead=0 identityLogged=0 hmacComputed=0 keyRead=0 secretCreated=0 scopeTokenComputed=0 scopeTokenLogged=0 opaqueHandleRead=0 opaqueHandleLogged=0 urlRead=0 urlLogged=0 pathRead=0 pathLogged=0 objectAddressLogged=0 impAddressLogged=0 contentCaptured=0 snapshotPublished=0 storeMutated=0 dockInteractionMutated=0 activationMutated=0 navigationMutated=0 transportMutated=0 newAccountScopeHookInstalled=0 hookInstallCountDelta=0 behaviorMutated=0",
        self.processSequence, self.scanSequence, trigger, triggerSource,
        MFDouyinAccountScope191Boolean(existingHookReused),
        MFAccountScopeMetadataCandidateKindToken(candidate.candidateKind),
        MFAccountScopeMetadataMemberKindToken(candidate.memberKind), candidate.ruleVersion,
        MFDouyinAccountScope191LogValue(candidate.className, MFAccountScopeMetadataMaximumIdentifierBytes),
        MFDouyinAccountScope191LogValue(candidate.memberName, MFAccountScopeMetadataMaximumIdentifierBytes),
        MFDouyinAccountScope191LogValue(candidate.directOwnerName, MFAccountScopeMetadataMaximumIdentifierBytes),
        MFDouyinAccountScope191Boolean(candidate.ownerIdentityMatchesScannedClass),
        MFDouyinAccountScope191LogValue(candidate.typeEncoding, MFAccountScopeMetadataMaximumTypeBytes),
        (unsigned long)candidate.argumentCount,
        MFDouyinAccountScope191LogValue(candidate.propertyAttributes, MFAccountScopeMetadataMaximumPropertyAttributeBytes),
        MFDouyinAccountScope191LogValue(candidate.ownerImageName, MFAccountScopeMetadataMaximumIdentifierBytes),
        MFDouyinAccountScope191LogValue(candidate.implementationImageName, MFAccountScopeMetadataMaximumIdentifierBytes),
        MFAccountScopeMetadataImageOriginToken(candidate.ownerImageOrigin),
        MFAccountScopeMetadataImageOriginToken(candidate.implementationImageOrigin),
        MFDouyinAccountScope191Boolean(candidate.implementationOffsetKnown),
        candidate.implementationOffset,
        MFDouyinAccountScope191Boolean(candidate.strongAccountAnchorMatched),
        MFDouyinAccountScope191Boolean(candidate.memberStrongAccountAnchorMatched),
        MFDouyinAccountScope191Boolean(candidate.derivedCurrentUserSubjectMatched),
        MFDouyinAccountScope191Boolean(candidate.genericContainerOnly),
        MFDouyinAccountScope191Boolean(candidate.conversationExcluded),
        MFDouyinAccountScope191Boolean(candidate.getterShapeMatched),
        MFDouyinAccountScope191Boolean(candidate.transitionNameMatched),
        MFDouyinAccountScope191Boolean(candidate.classificationRuleMatched));
}

- (void)emitSuppressedSummaryForReason:(NSString *)reason {
    [self emitSummaryForTrigger:@"account-surface"
                  triggerSource:@"existing-platform-view-did-appear"
             existingHookReused:YES
                       executed:NO
                         reason:reason
                         result:nil
                   accountValue:0
                  currentAccount:0
                           login:0
                          logout:0
                         switching:0
                evidenceComplete:YES
                      durationMs:0];
}

- (void)emitSummaryForTrigger:(NSString *)trigger
                triggerSource:(NSString *)triggerSource
           existingHookReused:(BOOL)existingHookReused
                     executed:(BOOL)executed
                       reason:(NSString *)reason
                       result:(MFAccountScopeMetadataScanResult *)result
                 accountValue:(NSUInteger)accountValue
                currentAccount:(NSUInteger)currentAccount
                         login:(NSUInteger)login
                        logout:(NSUInteger)logout
                       switching:(NSUInteger)switching
              evidenceComplete:(BOOL)evidenceComplete
                    durationMs:(uint64_t)durationMs {
    NSLog(@"account-abi-191 event=scan-summary platform=douyin processSequence=%llu scan=%llu trigger=%@ triggerSource=%@ existingHookReused=%@ executed=%@ reason=%@ ruleVersion=account-metadata-v2 runtimeClasses=%lu ownerClasses=%lu scannedClasses=%lu methods=%lu properties=%lu candidates=%lu accountValue=%lu currentAccount=%lu login=%lu logout=%lu switch=%lu conversationExcluded=%lu appOwnedImages=%lu externalImages=%lu unresolvedImages=%lu truncated=%@ evidenceComplete=%@ durationMs=%llu mainThread=0 runtimeClassLimit=32768 ownerClassLimit=2048 methodLimit=256 propertyLimit=128 resultLimit=96 surfaceScanLimit=4 observedClassLimit=24 metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 kvcRead=0 ivarRead=0 objectValueRead=0 accountValueRead=0 accountValueLogged=0 uinRead=0 uinLogged=0 uidRead=0 uidLogged=0 nicknameRead=0 nicknameLogged=0 identityRead=0 identityLogged=0 hmacComputed=0 keyRead=0 secretCreated=0 scopeTokenComputed=0 scopeTokenLogged=0 opaqueHandleRead=0 opaqueHandleLogged=0 urlRead=0 urlLogged=0 pathRead=0 pathLogged=0 objectAddressLogged=0 impAddressLogged=0 contentCaptured=0 snapshotPublished=0 storeMutated=0 dockInteractionMutated=0 activationMutated=0 navigationMutated=0 transportMutated=0 newAccountScopeHookInstalled=0 hookInstallCountDelta=0 behaviorMutated=0",
        self.processSequence, self.scanSequence, trigger, triggerSource,
        MFDouyinAccountScope191Boolean(existingHookReused),
        MFDouyinAccountScope191Boolean(executed), reason,
        (unsigned long)result.runtimeClassCount, (unsigned long)result.ownerClassCount,
        (unsigned long)result.scannedClassCount, (unsigned long)result.examinedMethodCount,
        (unsigned long)result.examinedPropertyCount, (unsigned long)result.candidates.count,
        (unsigned long)accountValue, (unsigned long)currentAccount, (unsigned long)login,
        (unsigned long)logout, (unsigned long)switching,
        (unsigned long)result.conversationExcludedMemberCount,
        (unsigned long)result.appOwnedImageCount, (unsigned long)result.externalImageCount,
        (unsigned long)result.unresolvedImageCount,
        MFDouyinAccountScope191Boolean(result.truncated),
        MFDouyinAccountScope191Boolean(evidenceComplete), durationMs);
}

@end
