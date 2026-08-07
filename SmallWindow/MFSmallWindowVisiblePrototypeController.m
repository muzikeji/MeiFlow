#import "MFSmallWindowVisiblePrototypeController.h"

#import "MFFlymeWindowShellPresenter.h"
#import "MFSceneHostAdapterIOS17.h"
#import "MFSmallWindowCoordinator.h"
#import "MFSmallWindowRequest.h"

static CFStringRef const MFSmallWindowPreferencesDomain =
    CFSTR("com.xcode.meiflow");
static CFStringRef const MFSmallWindowVisiblePrototypeReportKey =
    CFSTR("SmallWindowVisiblePrototypeReport");
static CFStringRef const MFSmallWindowShellOnlyPrototypeReportKey =
    CFSTR("SmallWindowShellOnlyPrototypeReport");
static NSTimeInterval const MFVisiblePrototypeDuration = 8.0;

@interface MFSmallWindowVisiblePrototypeController ()

@property (nonatomic, strong, nullable) MFSmallWindowCoordinator *coordinator;
@property (nonatomic, copy, nullable) NSString *activeRequestIdentifier;
@property (nonatomic, strong, nullable) MFFlymeWindowShellPresenter *shellOnlyPresenter;
@property (nonatomic, strong, nullable) MFSmallWindowRequest *shellOnlyRequest;
@property (nonatomic, copy, nullable) NSString *shellOnlyRequestIdentifier;

- (void)showSettingsPrototypeWithTestMode:(NSString *)testMode;

@end


static void MFPersistPrototypeReport(CFStringRef key,
                                     NSDictionary<NSString *, id> *report) {
    CFPreferencesSetAppValue(
        key,
        (__bridge CFPropertyListRef)report,
        MFSmallWindowPreferencesDomain
    );
    CFPreferencesAppSynchronize(MFSmallWindowPreferencesDomain);
}

static void MFPersistVisiblePrototypeReport(NSDictionary<NSString *, id> *report) {
    MFPersistPrototypeReport(MFSmallWindowVisiblePrototypeReportKey, report);
}

static void MFPersistShellOnlyPrototypeReport(NSDictionary<NSString *, id> *report) {
    MFPersistPrototypeReport(MFSmallWindowShellOnlyPrototypeReportKey, report);
}

@implementation MFSmallWindowVisiblePrototypeController

+ (instancetype)sharedController {
    static MFSmallWindowVisiblePrototypeController *controller;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        controller = [self new];
    });
    return controller;
}

- (void)showSettingsPrototype {
    [self showSettingsPrototypeWithTestMode:@"foreground-immediate"];
}

- (void)showSettingsPrototypeWithTestMode:(NSString *)testMode {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self showSettingsPrototypeWithTestMode:testMode];
        });
        return;
    }
    if ((self.coordinator != nil &&
         self.coordinator.state != MFSmallWindowStateClosed) ||
        self.shellOnlyPresenter != nil) {
        MFPersistVisiblePrototypeReport(@{
            @"capturedAt": [NSDate date],
            @"status": @"busy",
            @"success": @NO,
            @"testMode": testMode
        });
        return;
    }

    MFSceneHostAdapterIOS17 *adapter = [MFSceneHostAdapterIOS17 new];
    MFFlymeWindowShellPresenter *presenter = [MFFlymeWindowShellPresenter new];
    MFSmallWindowCoordinator *coordinator = [[MFSmallWindowCoordinator alloc]
        initWithSceneHost:adapter
                presenter:presenter];
    NSString *requestIdentifier = NSUUID.UUID.UUIDString;
    MFSmallWindowRequest *request = [[MFSmallWindowRequest alloc]
        initWithRequestIdentifier:requestIdentifier
                 bundleIdentifier:@"com.apple.Preferences"
           conversationIdentifier:nil
                           source:MFSmallWindowRequestSourceSettingsTest
                        createdAt:[NSDate date]];
    self.coordinator = coordinator;
    self.activeRequestIdentifier = requestIdentifier;

    MFPersistVisiblePrototypeReport(@{
        @"capturedAt": [NSDate date],
        @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
        @"requestIdentifier": requestIdentifier,
        @"status": @"opening",
        @"success": @NO,
        @"testMode": testMode,
        @"interactive": @NO,
        @"durationSeconds": @(MFVisiblePrototypeDuration)
    });

    __weak typeof(self) weakSelf = self;
    [coordinator openRequest:request completion:^(UIView *hostView, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil ||
            ![self.activeRequestIdentifier isEqualToString:requestIdentifier]) {
            return;
        }
        if (error != nil || hostView == nil) {
            MFPersistVisiblePrototypeReport(@{
                @"capturedAt": [NSDate date],
                @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
                @"requestIdentifier": requestIdentifier,
                @"status": @"open-failed",
                @"success": @NO,
                @"testMode": testMode,
                @"errorDomain": error.domain ?: @"",
                @"errorCode": @(error.code),
                @"errorDescription": error.localizedDescription ?: @""
            });
            self.coordinator = nil;
            self.activeRequestIdentifier = nil;
            return;
        }

        NSString *hostBounds = NSStringFromCGRect(hostView.bounds);
        NSString *hostFrame = NSStringFromCGRect(hostView.frame);
        NSString *hostTransform = NSStringFromCGAffineTransform(hostView.transform);
        NSDictionary<NSString *, id> *visibleSnapshot =
            [presenter diagnosticSnapshot];

        MFPersistVisiblePrototypeReport(@{
            @"capturedAt": [NSDate date],
            @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
            @"requestIdentifier": requestIdentifier,
            @"status": @"visible",
            @"success": @YES,
            @"testMode": testMode,
            @"interactive": @NO,
            @"hostViewClass": NSStringFromClass(hostView.class),
            @"hostBounds": hostBounds,
            @"hostFrame": hostFrame,
            @"hostTransform": hostTransform,
            @"nativeBoundsPreserved": @YES,
            @"hostedLayerPolicy": @"level-zero-only",
            @"hostStrategy": @"direct-context-layer-host-view",
            @"shellSnapshot": visibleSnapshot,
            @"durationSeconds": @(MFVisiblePrototypeDuration)
        });

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(MFVisiblePrototypeDuration * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (![self.activeRequestIdentifier
                    isEqualToString:requestIdentifier]) {
                return;
            }
            NSDictionary<NSString *, id> *beforeCloseSnapshot =
                [presenter diagnosticSnapshot];
            [coordinator closeWithCompletion:^(NSError *closeError) {
                NSDictionary<NSString *, id> *afterCloseSnapshot =
                    [presenter diagnosticSnapshot];
                MFPersistVisiblePrototypeReport(@{
                    @"capturedAt": [NSDate date],
                    @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
                    @"requestIdentifier": requestIdentifier,
                    @"status": closeError == nil ? @"closed" : @"close-failed",
                    @"success": @(closeError == nil),
                    @"testMode": testMode,
                    @"interactive": @NO,
                    @"hostBounds": hostBounds,
                    @"hostFrame": hostFrame,
                    @"hostTransform": hostTransform,
                    @"nativeBoundsPreserved": @YES,
                    @"hostedLayerPolicy": @"level-zero-only",
                    @"hostStrategy": @"direct-context-layer-host-view",
                    @"shellSnapshot": visibleSnapshot,
                    @"beforeCloseSnapshot": beforeCloseSnapshot,
                    @"afterCloseSnapshot": afterCloseSnapshot,
                    @"errorDomain": closeError.domain ?: @"",
                    @"errorCode": @(closeError.code)
                });
                self.coordinator = nil;
                self.activeRequestIdentifier = nil;
            }];
        });
    }];
}

- (void)showShellOnlyPrototype {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self showShellOnlyPrototype];
        });
        return;
    }
    if ((self.coordinator != nil &&
         self.coordinator.state != MFSmallWindowStateClosed) ||
        self.shellOnlyPresenter != nil) {
        MFPersistShellOnlyPrototypeReport(@{
            @"capturedAt": [NSDate date],
            @"status": @"busy",
            @"success": @NO
        });
        return;
    }

    MFFlymeWindowShellPresenter *presenter =
        [MFFlymeWindowShellPresenter new];
    NSString *requestIdentifier = NSUUID.UUID.UUIDString;
    MFSmallWindowRequest *request = [[MFSmallWindowRequest alloc]
        initWithRequestIdentifier:requestIdentifier
                 bundleIdentifier:@"com.xcode.meiflow.shell-only"
           conversationIdentifier:nil
                           source:MFSmallWindowRequestSourceSettingsTest
                        createdAt:[NSDate date]];
    UIView *placeholder = [[UIView alloc]
        initWithFrame:UIScreen.mainScreen.bounds];
    placeholder.backgroundColor = UIColor.systemBackgroundColor;

    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(
        24.0,
        floor((placeholder.bounds.size.height - 80.0) / 2.0),
        placeholder.bounds.size.width - 48.0,
        80.0
    )];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth |
        UIViewAutoresizingFlexibleTopMargin |
        UIViewAutoresizingFlexibleBottomMargin;
    label.numberOfLines = 2;
    label.textAlignment = NSTextAlignmentCenter;
    label.font = [UIFont systemFontOfSize:21.0 weight:UIFontWeightSemibold];
    label.textColor = UIColor.labelColor;
    label.text = @"MeiFlow\n空壳窗口诊断";
    [placeholder addSubview:label];

    NSError *error = nil;
    if (![presenter attachHostView:placeholder
                        forRequest:request
                             error:&error]) {
        MFPersistShellOnlyPrototypeReport(@{
            @"capturedAt": [NSDate date],
            @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
            @"requestIdentifier": requestIdentifier,
            @"status": @"open-failed",
            @"success": @NO,
            @"errorDomain": error.domain ?: @"",
            @"errorCode": @(error.code)
        });
        return;
    }
    if ([presenter respondsToSelector:
            @selector(revealHostViewForRequest:error:)] &&
        ![presenter revealHostViewForRequest:request error:&error]) {
        [presenter detachHostViewForRequest:request];
        MFPersistShellOnlyPrototypeReport(@{
            @"capturedAt": [NSDate date],
            @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
            @"requestIdentifier": requestIdentifier,
            @"status": @"reveal-failed",
            @"success": @NO,
            @"errorDomain": error.domain ?: @"",
            @"errorCode": @(error.code)
        });
        return;
    }

    self.shellOnlyPresenter = presenter;
    self.shellOnlyRequest = request;
    self.shellOnlyRequestIdentifier = requestIdentifier;
    NSDictionary<NSString *, id> *visibleSnapshot =
        [presenter diagnosticSnapshot];
    NSLog(@"[MeiFlow] small-window shell-only stage=visible request=%@",
          requestIdentifier);
    MFPersistShellOnlyPrototypeReport(@{
        @"capturedAt": [NSDate date],
        @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
        @"requestIdentifier": requestIdentifier,
        @"status": @"visible",
        @"success": @YES,
        @"durationSeconds": @(MFVisiblePrototypeDuration),
        @"shellSnapshot": visibleSnapshot
    });

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(MFVisiblePrototypeDuration * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (![self.shellOnlyRequestIdentifier
                isEqualToString:requestIdentifier]) {
            return;
        }
        NSDictionary<NSString *, id> *beforeCloseSnapshot =
            [presenter diagnosticSnapshot];
        [presenter detachHostViewForRequest:request];
        NSDictionary<NSString *, id> *afterCloseSnapshot =
            [presenter diagnosticSnapshot];
        NSLog(@"[MeiFlow] small-window shell-only stage=closed request=%@",
              requestIdentifier);
        MFPersistShellOnlyPrototypeReport(@{
            @"capturedAt": [NSDate date],
            @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
            @"requestIdentifier": requestIdentifier,
            @"status": @"closed",
            @"success": @YES,
            @"durationSeconds": @(MFVisiblePrototypeDuration),
            @"shellSnapshot": visibleSnapshot,
            @"beforeCloseSnapshot": beforeCloseSnapshot,
            @"afterCloseSnapshot": afterCloseSnapshot
        });
        self.shellOnlyPresenter = nil;
        self.shellOnlyRequest = nil;
        self.shellOnlyRequestIdentifier = nil;
    });
}

@end
