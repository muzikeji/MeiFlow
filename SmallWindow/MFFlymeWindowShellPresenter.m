#import "MFFlymeWindowShellPresenter.h"

#import <objc/message.h>
#import <objc/runtime.h>

static NSErrorDomain const MFFlymeShellErrorDomain =
    @"com.xcode.meiflow.flyme-shell";

@interface MFFlymeWindowShellPresenter ()

@property (nonatomic, strong, nullable) UIWindow *overlayWindow;
@property (nonatomic, strong, nullable) UIView *shellView;
@property (nonatomic, strong, nullable) UIView *contentCardView;
@property (nonatomic, assign) NSUInteger sceneWindowCountBeforeAttach;

@end


static NSString *MFShellMethodTypes(Class candidate, NSString *selectorName) {
    Method method = candidate == Nil ? NULL :
        class_getInstanceMethod(candidate, NSSelectorFromString(selectorName));
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static UIWindowScene *MFMainSpringBoardWindowScene(void) {
    Class workspaceClass = NSClassFromString(@"SBMainWorkspace");
    Class workspaceMetaClass = object_getClass(workspaceClass);
    if (![MFShellMethodTypes(workspaceMetaClass, @"sharedInstance")
            isEqualToString:@"@16@0:8"] ||
        ![MFShellMethodTypes(workspaceClass, @"mainWindowScene")
            isEqualToString:@"@16@0:8"]) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    id workspace = sendObject(workspaceClass, NSSelectorFromString(@"sharedInstance"));
    id scene = sendObject(workspace, NSSelectorFromString(@"mainWindowScene"));
    return [scene isKindOfClass:UIWindowScene.class] ? scene : nil;
}

static NSError *MFShellError(NSInteger code, NSString *description) {
    return [NSError errorWithDomain:MFFlymeShellErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: description}];
}

static NSArray<NSDictionary<NSString *, id> *> *MFWindowSummaries(
    UIWindowScene *windowScene
) {
    NSMutableArray<NSDictionary<NSString *, id> *> *summaries =
        [NSMutableArray array];
    for (UIWindow *window in windowScene.windows) {
        if (summaries.count >= 16) {
            break;
        }
        [summaries addObject:@{
            @"class": NSStringFromClass(window.class),
            @"frame": NSStringFromCGRect(window.frame),
            @"bounds": NSStringFromCGRect(window.bounds),
            @"level": @(window.windowLevel),
            @"hidden": @(window.hidden),
            @"key": @(window.isKeyWindow),
            @"interactive": @(window.userInteractionEnabled),
            @"rootControllerClass": window.rootViewController == nil ? @"" :
                NSStringFromClass(window.rootViewController.class)
        }];
    }
    return [summaries copy];
}

static NSArray<NSString *> *MFSubviewClassNames(UIView *view) {
    if (view == nil) {
        return @[];
    }
    NSMutableArray<NSString *> *classNames = [NSMutableArray array];
    for (UIView *subview in view.subviews) {
        if (classNames.count >= 8) {
            break;
        }
        [classNames addObject:NSStringFromClass(subview.class)];
    }
    return [classNames copy];
}

@implementation MFFlymeWindowShellPresenter

- (BOOL)attachHostView:(UIView *)hostView
            forRequest:(MFSmallWindowRequest *)request
                 error:(NSError **)error {
    (void)request;
    if (self.overlayWindow != nil || hostView == nil) {
        if (error != NULL) {
            *error = MFShellError(1, @"The prototype shell is busy or has no host view.");
        }
        return NO;
    }

    UIWindowScene *windowScene = MFMainSpringBoardWindowScene();
    if (windowScene == nil) {
        if (error != NULL) {
            *error = MFShellError(2, @"SpringBoard main UIWindowScene is unavailable.");
        }
        return NO;
    }

    CGRect sceneBounds = windowScene.coordinateSpace.bounds;
    if (CGRectIsEmpty(sceneBounds) || sceneBounds.size.width >= sceneBounds.size.height) {
        if (error != NULL) {
            *error = MFShellError(3,
                @"The 0.5.4 prototype only permits a portrait Settings Scene.");
        }
        return NO;
    }

    self.sceneWindowCountBeforeAttach = windowScene.windows.count;

    UIWindow *window = [[UIWindow alloc] initWithWindowScene:windowScene];
    window.frame = sceneBounds;
    window.backgroundColor = UIColor.clearColor;
    window.windowLevel = UIWindowLevelAlert - 1.0;
    window.userInteractionEnabled = YES;

    UIViewController *rootController = [UIViewController new];
    rootController.view.backgroundColor = UIColor.clearColor;
    rootController.view.userInteractionEnabled = YES;
    window.rootViewController = rootController;

    CGFloat contentWidth = floor(sceneBounds.size.width * 0.64);
    CGFloat contentHeight = MIN(floor(contentWidth * 2.16),
                                floor(sceneBounds.size.height * 0.68));
    CGFloat controlHeight = 22.0;
    CGRect shellFrame = CGRectMake(
        floor((sceneBounds.size.width - contentWidth) / 2.0),
        floor((sceneBounds.size.height - contentHeight - controlHeight) / 2.0),
        contentWidth,
        contentHeight + controlHeight
    );

    UIView *shell = [[UIView alloc] initWithFrame:shellFrame];
    shell.backgroundColor = UIColor.clearColor;
    shell.userInteractionEnabled = YES;
    shell.layer.shadowColor = UIColor.blackColor.CGColor;
    shell.layer.shadowOpacity = 0.28;
    shell.layer.shadowRadius = 18.0;
    shell.layer.shadowOffset = CGSizeMake(0.0, 8.0);

    UIView *contentCard = [[UIView alloc]
        initWithFrame:CGRectMake(0.0, 0.0, contentWidth, contentHeight)];
    contentCard.backgroundColor = UIColor.systemBackgroundColor;
    contentCard.userInteractionEnabled = YES;
    contentCard.layer.cornerRadius = 18.0;
    contentCard.layer.cornerCurve = kCACornerCurveContinuous;
    contentCard.clipsToBounds = YES;

    // Keep the private Scene host at its native Scene geometry. Assigning the
    // card bounds to this view feeds a second, smaller layout size into the
    // same foreground Scene and can make the source Scene oscillate between
    // full-screen and card-sized composition. Scale only the presentation;
    // never resize the host container or its context layer views.
    CGSize nativeHostSize = hostView.bounds.size;
    if (nativeHostSize.width <= 0.0 || nativeHostSize.height <= 0.0) {
        if (error != NULL) {
            *error = MFShellError(4, @"The Scene host has no native geometry.");
        }
        return NO;
    }
    CGFloat presentationScale = MIN(contentWidth / nativeHostSize.width,
                                    contentHeight / nativeHostSize.height);
    hostView.autoresizingMask = UIViewAutoresizingNone;
    hostView.center = CGPointMake(CGRectGetMidX(contentCard.bounds),
                                  CGRectGetMidY(contentCard.bounds));
    hostView.transform = CGAffineTransformMakeScale(presentationScale,
                                                    presentationScale);
    [contentCard addSubview:hostView];
    [shell addSubview:contentCard];

    UIView *grabber = [[UIView alloc] initWithFrame:CGRectMake(
        floor((contentWidth - 34.0) / 2.0),
        contentHeight + 10.0,
        34.0,
        5.0
    )];
    grabber.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.92];
    grabber.layer.cornerRadius = 2.5;
    [shell addSubview:grabber];
    [rootController.view addSubview:shell];

    // The provider has already activated the system presenter. Stage its native
    // presentation view before the coordinator reveals the Flyme shell.
    shell.alpha = 0.0;
    window.hidden = NO;

    self.overlayWindow = window;
    self.shellView = shell;
    self.contentCardView = contentCard;
    NSDictionary<NSString *, id> *snapshot = [self diagnosticSnapshot];
    NSLog(@"[MeiFlow] small-window shell stage=attached windowCountBefore=%lu windowCountNow=%@ overlayKey=%@ overlayLevel=%@ sceneBounds=%@ statusBarFrame=%@ hostBounds=%@ hostFrame=%@ hostTransform=%@",
          (unsigned long)self.sceneWindowCountBeforeAttach,
          snapshot[@"sceneWindowCount"],
          snapshot[@"overlayKey"],
          snapshot[@"overlayLevel"],
          snapshot[@"sceneBounds"],
          snapshot[@"statusBarFrame"],
          snapshot[@"hostBounds"],
          snapshot[@"hostFrame"],
          snapshot[@"hostTransform"]);
    return YES;
}

- (BOOL)revealHostViewForRequest:(MFSmallWindowRequest *)request
                           error:(NSError **)error {
    (void)request;
    if (self.overlayWindow == nil || self.shellView == nil ||
        self.contentCardView == nil) {
        if (error != NULL) {
            *error = MFShellError(
                5,
                @"The staged small-window shell is no longer attached."
            );
        }
        return NO;
    }
    [self.overlayWindow layoutIfNeeded];
    [self.shellView layoutIfNeeded];
    [UIView animateWithDuration:0.22 animations:^{
        self.shellView.alpha = 1.0;
    }];
    NSLog(@"[MeiFlow] small-window shell stage=revealed");
    return YES;
}

- (void)detachHostViewForRequest:(MFSmallWindowRequest *)request {
    (void)request;
    NSDictionary<NSString *, id> *beforeSnapshot = [self diagnosticSnapshot];
    NSLog(@"[MeiFlow] small-window shell stage=detaching sceneWindowCount=%@ overlayKey=%@ statusBarFrame=%@",
          beforeSnapshot[@"sceneWindowCount"],
          beforeSnapshot[@"overlayKey"],
          beforeSnapshot[@"statusBarFrame"]);
    [self.shellView removeFromSuperview];
    self.overlayWindow.hidden = YES;
    self.overlayWindow.rootViewController = nil;
    self.contentCardView = nil;
    self.shellView = nil;
    self.overlayWindow = nil;
    NSDictionary<NSString *, id> *afterSnapshot = [self diagnosticSnapshot];
    NSLog(@"[MeiFlow] small-window shell stage=detached sceneWindowCount=%@ statusBarFrame=%@",
          afterSnapshot[@"sceneWindowCount"],
          afterSnapshot[@"statusBarFrame"]);
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    UIWindowScene *windowScene = self.overlayWindow.windowScene ?:
        MFMainSpringBoardWindowScene();
    if (windowScene == nil) {
        return @{
            @"available": @NO,
            @"sceneWindowCountBeforeAttach": @(self.sceneWindowCountBeforeAttach)
        };
    }

    UIViewController *rootController = self.overlayWindow.rootViewController;
    UIView *hostView = self.contentCardView.subviews.firstObject;
    CGRect statusBarFrame = windowScene.statusBarManager == nil ? CGRectZero :
        windowScene.statusBarManager.statusBarFrame;
    return @{
        @"available": @YES,
        @"sceneClass": NSStringFromClass(windowScene.class),
        @"sceneBounds": NSStringFromCGRect(windowScene.coordinateSpace.bounds),
        @"screenBounds": NSStringFromCGRect(UIScreen.mainScreen.bounds),
        @"statusBarFrame": NSStringFromCGRect(statusBarFrame),
        @"sceneWindowCountBeforeAttach": @(self.sceneWindowCountBeforeAttach),
        @"sceneWindowCount": @(windowScene.windows.count),
        @"windows": MFWindowSummaries(windowScene),
        @"overlayAttached": @(self.overlayWindow != nil),
        @"overlayClass": self.overlayWindow == nil ? @"" :
            NSStringFromClass(self.overlayWindow.class),
        @"overlayFrame": self.overlayWindow == nil ? @"" :
            NSStringFromCGRect(self.overlayWindow.frame),
        @"overlayBounds": self.overlayWindow == nil ? @"" :
            NSStringFromCGRect(self.overlayWindow.bounds),
        @"overlayLevel": @(self.overlayWindow == nil ? 0.0 :
            self.overlayWindow.windowLevel),
        @"overlayHidden": @(self.overlayWindow == nil ? YES :
            self.overlayWindow.hidden),
        @"overlayKey": @(self.overlayWindow == nil ? NO :
            self.overlayWindow.isKeyWindow),
        @"rootViewFrame": rootController == nil ? @"" :
            NSStringFromCGRect(rootController.view.frame),
        @"rootSafeAreaInsets": rootController == nil ? @"" :
            NSStringFromUIEdgeInsets(rootController.view.safeAreaInsets),
        @"shellFrame": self.shellView == nil ? @"" :
            NSStringFromCGRect(self.shellView.frame),
        @"shellAlpha": @(self.shellView == nil ? 0.0 : self.shellView.alpha),
        @"contentCardFrame": self.contentCardView == nil ? @"" :
            NSStringFromCGRect(self.contentCardView.frame),
        @"hostClass": hostView == nil ? @"" : NSStringFromClass(hostView.class),
        @"hostSubviewClasses": MFSubviewClassNames(hostView),
        @"hostFrame": hostView == nil ? @"" : NSStringFromCGRect(hostView.frame),
        @"hostBounds": hostView == nil ? @"" : NSStringFromCGRect(hostView.bounds),
        @"hostWindowAttached": @(hostView.window != nil),
        @"hostTransform": hostView == nil ? @"" :
            NSStringFromCGAffineTransform(hostView.transform)
    };
}

@end
