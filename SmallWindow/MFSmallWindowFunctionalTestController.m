#import "MFSmallWindowFunctionalTestController.h"

#import "MFFlymeWindowShellPresenter.h"
#import "MFSceneSessionProviderIOS17.h"
#import "MFSmallWindowCoordinator.h"
#import "MFSmallWindowRequest.h"

static CFStringRef const MFFunctionalTestPreferencesDomain =
    CFSTR("com.xcode.meiflow");
static CFStringRef const MFFunctionalTestReportKey =
    CFSTR("SmallWindowFunctionalSessionReport");
static NSTimeInterval const MFFunctionalTestVisibleDuration = 8.0;
static NSString *const MFFunctionalTestReportMirrorPath =
    @"/var/mobile/MeiFlow-0.7.42-schema38-report.plist";

static NSDictionary<NSString *, id> *MFFunctionalErrorSnapshot(
    NSError *error,
    NSUInteger depth
) {
    if (error == nil || depth >= 4) {
        return @{};
    }
    NSError *underlying = error.userInfo[NSUnderlyingErrorKey];
    id providerEvents = error.userInfo[@"MFSceneSessionProviderEvents"];
    id runtimeContracts = error.userInfo[@"MFSceneSessionRuntimeContracts"];
    id failureContext = error.userInfo[@"MFSceneSessionFailureContext"];
    return @{
        @"domain": error.domain ?: @"",
        @"code": @(error.code),
        @"description": error.localizedDescription ?: @"",
        @"failureContext": [failureContext isKindOfClass:NSDictionary.class] ?
            failureContext : @{},
        @"providerEvents": [providerEvents isKindOfClass:NSArray.class] ?
            providerEvents : @[],
        @"runtimeContracts":
            [runtimeContracts isKindOfClass:NSDictionary.class] ?
                runtimeContracts : @{},
        @"underlying": MFFunctionalErrorSnapshot(underlying, depth + 1)
    };
}

static NSDictionary<NSString *, id> *MFFunctionalSessionSnapshot(
    id<MFHostedSceneSession> session
) {
    if (session == nil ||
        ![session respondsToSelector:@selector(diagnosticSnapshot)]) {
        return @{};
    }
    return session.diagnosticSnapshot ?: @{};
}

@interface MFSmallWindowFunctionalTestController ()

@property (nonatomic, strong, nullable) MFSmallWindowCoordinator *coordinator;
@property (nonatomic, strong, nullable) MFFlymeWindowShellPresenter *presenter;
@property (nonatomic, copy, nullable) NSString *requestIdentifier;
@property (nonatomic, strong) NSMutableArray<NSDictionary<NSString *, id> *> *events;
@property (nonatomic, strong, nullable) NSDate *startedAt;

@end

@implementation MFSmallWindowFunctionalTestController

+ (instancetype)sharedController {
    static MFSmallWindowFunctionalTestController *controller;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        controller = [self new];
        controller.events = [NSMutableArray array];
    });
    return controller;
}

- (void)appendEvent:(NSString *)stage details:(NSDictionary *)details {
    NSMutableDictionary<NSString *, id> *event = [@{
        @"capturedAt": [NSDate date],
        @"stage": stage,
        @"offsetSeconds": self.startedAt == nil ? @0 :
            @(-[self.startedAt timeIntervalSinceNow])
    } mutableCopy];
    [event addEntriesFromDictionary:details ?: @{}];
    [self.events addObject:[event copy]];
    if (self.events.count > 24) {
        [self.events removeObjectAtIndex:0];
    }
    [self persistStatus:stage success:[stage isEqualToString:@"closed"]];
}

- (void)persistStatus:(NSString *)status success:(BOOL)success {
    NSDictionary<NSString *, id> *report = @{
        @"capturedAt": [NSDate date],
        @"packageVersion": @"0.7.42",
        @"reportSchemaVersion": @38,
        @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
        @"requestIdentifier": self.requestIdentifier ?: @"",
        @"bundleIdentifier": @"com.tencent.xin",
        @"status": status,
        @"success": @(success),
        @"visibleDurationSeconds": @(MFFunctionalTestVisibleDuration),
        @"presentationContract":
            @"workspace-process-update-transaction-to-system-presenter",
        @"ownerInputContractSource":
            @"0.7.40-schema36-and-0.7.41-schema37",
        @"presentationContextAppearanceStyle": @2,
        @"presenterCloseOrder": @[@"deactivate", @"invalidate"],
        @"requiresSceneManagerIdentityMatch": @YES,
        @"requiresLegacySourceScene": @YES,
        @"usesIndependentSceneIdentity": @YES,
        @"directFrontBoardWriteEnabled": @YES,
        @"directFrontBoardWritePolicy":
            @"only inside the verified system entity, workspace context, process identity, and update transaction owner chain; no fallback",
        @"events": [self.events copy]
    };
    CFPreferencesSetAppValue(
        MFFunctionalTestReportKey,
        (__bridge CFPropertyListRef)report,
        MFFunctionalTestPreferencesDomain
    );
    CFPreferencesAppSynchronize(MFFunctionalTestPreferencesDomain);
    if ([status isEqualToString:@"closed"] ||
        [status isEqualToString:@"open-failed"] ||
        [status isEqualToString:@"close-failed"]) {
        [report writeToFile:MFFunctionalTestReportMirrorPath atomically:YES];
    }
}

- (void)openManagedWeChatSession {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self openManagedWeChatSession];
        });
        return;
    }
    if (self.coordinator != nil &&
        self.coordinator.state != MFSmallWindowStateClosed) {
        [self appendEvent:@"busy" details:@{}];
        return;
    }

    self.startedAt = [NSDate date];
    [self.events removeAllObjects];
    self.requestIdentifier = NSUUID.UUID.UUIDString;
    MFSceneSessionProviderIOS17 *provider =
        [MFSceneSessionProviderIOS17 new];
    MFFlymeWindowShellPresenter *presenter =
        [MFFlymeWindowShellPresenter new];
    MFSmallWindowCoordinator *coordinator = [[MFSmallWindowCoordinator alloc]
        initWithSessionProvider:provider presenter:presenter];
    self.presenter = presenter;
    self.coordinator = coordinator;

    MFSmallWindowRequest *request = [[MFSmallWindowRequest alloc]
        initWithRequestIdentifier:self.requestIdentifier
                 bundleIdentifier:@"com.tencent.xin"
           conversationIdentifier:nil
                           source:MFSmallWindowRequestSourceSettingsTest
                        createdAt:[NSDate date]];
    [self appendEvent:@"waiting-for-settings-background" details:@{}];
    NSString *requestIdentifier = self.requestIdentifier;
    __weak typeof(self) weakSelf = self;
    [coordinator openRequest:request completion:^(UIView *hostView,
                                                  NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil ||
            ![self.requestIdentifier isEqualToString:requestIdentifier]) {
            return;
        }
        if (error != nil || hostView == nil) {
            [self appendEvent:@"open-failed" details:@{
                @"errorDomain": error.domain ?: @"",
                @"errorCode": @(error.code),
                @"errorDescription": error.localizedDescription ?: @"",
                @"errorChain": MFFunctionalErrorSnapshot(error, 0)
            }];
            self.coordinator = nil;
            self.presenter = nil;
            self.requestIdentifier = nil;
            return;
        }
        [self appendEvent:@"visible" details:@{
            @"hostClass": NSStringFromClass(hostView.class),
            @"hostBounds": NSStringFromCGRect(hostView.bounds),
            @"hostFrame": NSStringFromCGRect(hostView.frame),
            @"presenter": [presenter diagnosticSnapshot],
            @"session": MFFunctionalSessionSnapshot(coordinator.activeSession)
        }];
        NSLog(@"[MeiFlow] functional-scene-session stage=visible request=%@",
              requestIdentifier);
        dispatch_after(dispatch_time(
            DISPATCH_TIME_NOW,
            (int64_t)(MFFunctionalTestVisibleDuration * NSEC_PER_SEC)
        ), dispatch_get_main_queue(), ^{
            if (![self.requestIdentifier isEqualToString:requestIdentifier]) {
                return;
            }
            [self appendEvent:@"closing" details:@{
                @"presenter": [presenter diagnosticSnapshot],
                @"session": MFFunctionalSessionSnapshot(coordinator.activeSession)
            }];
            id<MFHostedSceneSession> closingSession = coordinator.activeSession;
            [coordinator closeWithCompletion:^(NSError *closeError) {
                [self appendEvent:closeError == nil ? @"closed" : @"close-failed"
                          details:@{
                    @"errorDomain": closeError.domain ?: @"",
                    @"errorCode": @(closeError.code),
                    @"errorDescription": closeError.localizedDescription ?: @"",
                    @"presenter": [presenter diagnosticSnapshot],
                    @"session": MFFunctionalSessionSnapshot(closingSession)
                }];
                NSLog(@"[MeiFlow] functional-scene-session stage=%@ request=%@",
                      closeError == nil ? @"closed" : @"close-failed",
                      requestIdentifier);
                self.coordinator = nil;
                self.presenter = nil;
                self.requestIdentifier = nil;
            }];
        });
    }];
}

@end
