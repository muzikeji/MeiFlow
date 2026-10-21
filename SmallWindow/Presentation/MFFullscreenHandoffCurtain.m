#import "MFFullscreenHandoffCurtain.h"
#import "Runtime/MFLiveObjects.h"

#import <QuartzCore/QuartzCore.h>

#import "MFPassThroughWindow.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowMotion.h"

// Every curtain comes down even if neither a yield nor a detach is observed.
static NSTimeInterval const MFFullscreenHandoffCurtainLifetime = 1.5;
// A landscape App turns the display while the curtain is up; SpringBoard's
// canvas draws its first landscape frame only after the turn. The curtain
// stays this long past the last orientation change.
static NSTimeInterval const MFFullscreenHandoffCurtainRotationSettle = 0.35;
// A still whose card is this dark may have caught the App between frames (a
// game re-creating its surface for the new size); it is captured again.
static double const MFFullscreenHandoffCurtainDarkLuma = 0.15;
// SpringBoard's own status bar state for its main scene; logged only (it
// never reported hidden over a fullscreen App that hides the bar).
static BOOL MFFullscreenHandoffCurtainStatusBarHidden(void) {
    UIWindowScene *scene = MFMainSpringBoardWindowScene();
    UIStatusBarManager *manager = scene.statusBarManager;
    return manager != nil && manager.statusBarHidden;
}
// SpringBoard's Dock window stays "visible" (not hidden, alpha 1) under a
// fullscreen App; it hides its content some other way, so its state is only
// logged, never waited for.
static NSString *MFFullscreenHandoffCurtainDockState(void) {
    UIWindowScene *scene = MFMainSpringBoardWindowScene();
    for (UIWindow *window in scene.windows ?: @[]) {
        if (![NSStringFromClass(window.class) containsString:@"FloatingDockWindow"]) continue;
        UIView *content = window.rootViewController.view.subviews.firstObject ?: window.subviews.firstObject;
        return [NSString stringWithFormat:@"hidden=%d alpha=%.2f level=%.1f content=%@ contentHidden=%d contentAlpha=%.2f contentFrame=%@",
                window.hidden, window.alpha, window.windowLevel, content == nil ? @"" : NSStringFromClass(content.class),
                content.hidden, content.alpha, content == nil ? @"" : NSStringFromCGRect(content.frame)];
    }
    return @"none";
}

// Maps `from` coordinates into `to` coordinates (origin and both axes).
static CGAffineTransform MFFullscreenHandoffCurtainAffine(id<UICoordinateSpace> from, id<UICoordinateSpace> to) {
    CGPoint o = [from convertPoint:CGPointZero toCoordinateSpace:to];
    CGPoint x = [from convertPoint:CGPointMake(1, 0) toCoordinateSpace:to];
    CGPoint y = [from convertPoint:CGPointMake(0, 1) toCoordinateSpace:to];
    return CGAffineTransformMake(x.x - o.x, x.y - o.y, y.x - o.x, y.y - o.y, o.x, o.y);
}

// The curtain's root view: it rotates with the display, and tells the curtain
// so the still can stay where it is on the physical screen.
@interface MFFullscreenHandoffCurtainCanvas : UIView
@property (nonatomic, copy, nullable) void (^layoutHandler)(MFFullscreenHandoffCurtainCanvas *canvas);
@end

@implementation MFFullscreenHandoffCurtainCanvas
MF_LIVE_OBJECTS_TRACK(MFFullscreenHandoffCurtainCanvas)
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.layoutHandler) self.layoutHandler(self);
}
@end

// 464 (B34 residual): the curtain window never rotates with UIKit, like the
// launcher (458), the shell overlay (461) and the keyboard carrier (463). The
// still is placed through the fixed coordinate space already; a locked window
// removes the two-part rotation animation under a handoff and the frame
// taken from SpringBoard's main scene coordinate space, which lagged the
// display on the device. The rotation bookkeeping reads the display instead
// of the canvas, which no longer turns.
@interface MFFullscreenHandoffCurtainRootController : UIViewController
@end
@implementation MFFullscreenHandoffCurtainRootController
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}
- (BOOL)shouldAutorotate {
    return NO;
}
@end
static BOOL MFFullscreenHandoffCurtainDisplayLandscape(UIScreen *screen) {
    CGRect display = (screen ?: UIScreen.mainScreen).coordinateSpace.bounds;
    return display.size.width > display.size.height;
}

typedef struct {
    double luma;
    double alpha;
} MFFullscreenHandoffCurtainSample;

// Mean colour of the still, so the log proves whether the App's remote layers
// were captured (a transparent or black still would hide nothing).
static MFFullscreenHandoffCurtainSample MFFullscreenHandoffCurtainSampleImage(UIImage *image, CGRect region) {
    MFFullscreenHandoffCurtainSample sample = {0, 0};
    CGImageRef cgImage = image.CGImage;
    if (cgImage == NULL) return sample;
    // Judge only the region the App's card occupies.
    CGFloat scale = image.scale > 0 ? image.scale : 1;
    CGRect pixelRegion = CGRectIntegral(CGRectMake(region.origin.x * scale, region.origin.y * scale,
                                                   region.size.width * scale, region.size.height * scale));
    CGRect full = CGRectMake(0, 0, CGImageGetWidth(cgImage), CGImageGetHeight(cgImage));
    pixelRegion = CGRectIntersection(pixelRegion, full);
    CGImageRef cropped = CGRectIsEmpty(pixelRegion) || CGRectEqualToRect(pixelRegion, full) ? NULL :
        CGImageCreateWithImageInRect(cgImage, pixelRegion);
    if (cropped != NULL) cgImage = cropped;
    uint8_t pixels[8 * 8 * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, 8, 8, 8, 8 * 4, space,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (context == NULL) { if (cropped != NULL) CGImageRelease(cropped); return sample; }
    CGContextDrawImage(context, CGRectMake(0, 0, 8, 8), cgImage);
    CGContextRelease(context);
    if (cropped != NULL) CGImageRelease(cropped);
    double luma = 0, alpha = 0;
    for (NSUInteger i = 0; i < 64; i++) {
        uint8_t *p = pixels + i * 4;
        luma += 0.2126 * p[0] + 0.7152 * p[1] + 0.0722 * p[2];
        alpha += p[3];
    }
    sample.luma = luma / 64.0 / 255.0;
    sample.alpha = alpha / 64.0 / 255.0;
    return sample;
}

@interface MFFullscreenHandoffCurtain ()
@property (nonatomic, assign, readwrite, getter=isRaised) BOOL raised;
@property (nonatomic, strong, nullable) MFPassThroughWindow *window;
@property (nonatomic, strong, nullable) UIImageView *stillView;
@property (nonatomic, assign) NSUInteger generation;
@property (nonatomic, assign) CFTimeInterval raisedAt;
// The still's pixels are the source window's; this maps them into the fixed
// (physical) screen space, independent of any later display rotation.
@property (nonatomic, assign) CGAffineTransform stillSourceToFixed;
@property (nonatomic, assign) CGRect stillSourceBounds;
@property (nonatomic, assign) BOOL canvasLandscape;
@property (nonatomic, assign) CFTimeInterval orientationChangedAt;
@property (nonatomic, assign) NSUInteger rotationCount;
@property (nonatomic, assign) BOOL coversStatusBar;
@property (nonatomic, assign) NSUInteger chromeHoldCount;
@property (nonatomic, assign) NSUInteger raiseCount, rejectedCount, lowerCount, dropCount;
@property (nonatomic, copy) NSString *lastReason;
@property (nonatomic, assign) MFFullscreenHandoffCurtainSample lastSample;
@end

@implementation MFFullscreenHandoffCurtain
MF_LIVE_OBJECTS_TRACK(MFFullscreenHandoffCurtain)

+ (instancetype)sharedCurtain {
    static MFFullscreenHandoffCurtain *curtain;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ curtain = [self new]; });
    return curtain;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) _lastReason = @"";
    return self;
}

- (MFPassThroughWindow *)ensureWindowForScene:(UIWindowScene *)scene {
    if (scene == nil) return nil;
    UIScreen *screen = scene.screen ?: UIScreen.mainScreen;
    CGRect fixedBounds = screen.fixedCoordinateSpace.bounds;
    if (CGRectIsEmpty(fixedBounds)) return nil;
    if (self.window == nil || self.window.windowScene != scene) {
        MFPassThroughWindow *window = [[MFPassThroughWindow alloc] initWithWindowScene:scene];
        window.backgroundColor = UIColor.clearColor;
        window.userInteractionEnabled = NO;
        MFFullscreenHandoffCurtainRootController *root = [MFFullscreenHandoffCurtainRootController new];
        MFFullscreenHandoffCurtainCanvas *canvas =
            [[MFFullscreenHandoffCurtainCanvas alloc] initWithFrame:fixedBounds];
        canvas.backgroundColor = UIColor.clearColor;
        canvas.userInteractionEnabled = NO;
        __weak typeof(self) weakSelf = self;
        canvas.layoutHandler = ^(MFFullscreenHandoffCurtainCanvas *laidOut) { [weakSelf layoutStillInCanvas:laidOut]; };
        root.view = canvas;
        window.rootViewController = root;
        window.passThroughBackgroundView = canvas;
        self.window = window;
    }
    if (!CGRectEqualToRect(self.window.frame, fixedBounds)) self.window.frame = fixedBounds;
    // Above the floating shell, which shares the stable presentation level;
    // above SpringBoard's status bar only when the App hides it.
    self.window.windowLevel = self.coversStatusBar ? UIWindowLevelStatusBar + 1.0 :
        MFSmallWindowStablePresentationBaseWindowLevel() + 1.0;
    return self.window;
}

// Places the still so that its pixels cover the same physical screen area
// they were captured from, whatever the canvas's orientation now is. UIKit
// turns the canvas inside its rotation animation, so this counter-motion
// animates with it and the still never visibly moves.
- (void)layoutStillInCanvas:(UIView *)canvas {
    UIImageView *still = self.stillView;
    UIScreen *screen = self.window.screen;
    if (still == nil || canvas == nil || screen == nil || still.superview != canvas) return;
    CGAffineTransform fixedToCanvas = MFFullscreenHandoffCurtainAffine(screen.fixedCoordinateSpace, canvas);
    CGAffineTransform m = CGAffineTransformConcat(self.stillSourceToFixed, fixedToCanvas);
    CGRect bounds = self.stillSourceBounds;
    still.bounds = bounds;
    still.transform = CGAffineTransformMake(m.a, m.b, m.c, m.d, 0, 0);
    still.center = CGPointApplyAffineTransform(CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds)), m);
    BOOL landscape = MFFullscreenHandoffCurtainDisplayLandscape(screen);
    if (landscape != self.canvasLandscape) {
        self.canvasLandscape = landscape;
        self.orientationChangedAt = CACurrentMediaTime();
        self.rotationCount += 1;
    }
}

- (UIImage *)stillOfWindow:(UIWindow *)source drawn:(BOOL *)drawnOut {
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = source.screen.scale > 0 ? source.screen.scale : UIScreen.mainScreen.scale;
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc]
        initWithBounds:source.bounds format:format];
    __block BOOL drawn = NO;
    UIImage *still = [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
        drawn = [source drawViewHierarchyInRect:source.bounds afterScreenUpdates:NO];
    }];
    if (drawnOut) *drawnOut = drawn;
    return still;
}

// Captures the still again while the floating canvas still holds the App's
// layers, and keeps the brighter of the two.
- (void)refreshDarkStillOfWindow:(UIWindow *)source contentFrame:(CGRect)contentFrame
                      generation:(NSUInteger)generation attempt:(NSUInteger)attempt {
    if (!self.raised || self.generation != generation || source == nil || source.hidden ||
        self.stillView == nil || self.lastSample.luma >= MFFullscreenHandoffCurtainDarkLuma) return;
    BOOL drawn = NO;
    UIImage *still = [self stillOfWindow:source drawn:&drawn];
    MFFullscreenHandoffCurtainSample sample = MFFullscreenHandoffCurtainSampleImage(still, contentFrame);
    BOOL brighter = drawn && still != nil && sample.alpha > 0.85 && sample.luma > self.lastSample.luma + 0.05;
    if (brighter) {
        self.stillView.image = still;
        self.lastSample = sample;
    }
    NSLog(@"[MeiFlow] fullscreen-handoff-curtain stage=still-recaptured-v378 attempt=%lu drawn=%d alpha=%.2f luma=%.2f kept=%d",
          (unsigned long)attempt, drawn, sample.alpha, sample.luma, brighter);
    if (!brighter && attempt < 4) {
        __weak typeof(self) weakSelf = self;
        __weak UIWindow *weakSource = source;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.034 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf refreshDarkStillOfWindow:weakSource contentFrame:contentFrame generation:generation attempt:attempt + 1];
        });
    }
}

- (BOOL)raiseWithStillOfWindow:(UIWindow *)source
                  contentFrame:(CGRect)contentFrame
                        reason:(NSString *)reason {
    return [self raiseWithStillOfWindow:source contentFrame:contentFrame coversStatusBar:NO reason:reason];
}

- (BOOL)raiseWithStillOfWindow:(UIWindow *)source
                  contentFrame:(CGRect)contentFrame
               coversStatusBar:(BOOL)coversStatusBar
                        reason:(NSString *)reason {
    if (!NSThread.isMainThread || source == nil || source.hidden || CGRectIsEmpty(source.bounds)) return NO;
    self.coversStatusBar = coversStatusBar;
    if (CGRectIsNull(contentFrame) || CGRectIsEmpty(contentFrame)) contentFrame = source.bounds;
    BOOL drawn = NO;
    UIImage *still = [self stillOfWindow:source drawn:&drawn];
    MFFullscreenHandoffCurtainSample sample = MFFullscreenHandoffCurtainSampleImage(still, contentFrame);
    self.lastSample = sample;
    // A still without the App's pixels would itself be the flash.
    BOOL usable = drawn && still != nil && sample.alpha > 0.85;
    MFPassThroughWindow *window = usable ? [self ensureWindowForScene:source.windowScene] : nil;
    if (window == nil) {
        self.rejectedCount += 1;
        NSLog(@"[MeiFlow] fullscreen-handoff-curtain stage=rejected-v358 reason=%@ drawn=%d alpha=%.2f luma=%.2f contentFrame=%@",
              reason ?: @"", drawn, sample.alpha, sample.luma, NSStringFromCGRect(contentFrame));
        return NO;
    }
    [self.stillView removeFromSuperview];
    UIImageView *stillView = [[UIImageView alloc] initWithImage:still];
    stillView.userInteractionEnabled = NO;
    MFLiveSystemObjectTrack(stillView, @"curtainStillView");
    MFLiveSystemObjectTrack(still, @"curtainStillImage");
    UIView *canvas = window.rootViewController.view;
    [canvas addSubview:stillView];
    self.stillView = stillView;
    self.stillSourceToFixed = MFFullscreenHandoffCurtainAffine(source, source.screen.fixedCoordinateSpace);
    self.stillSourceBounds = source.bounds;
    self.canvasLandscape = MFFullscreenHandoffCurtainDisplayLandscape(window.screen ?: source.screen);
    self.orientationChangedAt = 0;
    self.rotationCount = 0;
    [self layoutStillInCanvas:canvas];
    [window.layer removeAllAnimations];
    window.alpha = 1;
    window.hidden = NO;
    self.generation += 1;
    self.raised = YES;
    self.raisedAt = CACurrentMediaTime();
    self.raiseCount += 1;
    self.lastReason = reason ?: @"";
    NSUInteger generation = self.generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MFFullscreenHandoffCurtainLifetime * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (self.raised && self.generation == generation) [self lowerAfterDelay:0 reason:@"lifetime"];
    });
    self.chromeHoldCount = 0;
    NSLog(@"[MeiFlow] fullscreen-handoff-curtain stage=raised-v358 reason=%@ alpha=%.2f luma=%.2f source=%@ canvas=%@ coversStatusBar=%d statusBarHidden=%d dock=[%@]",
          reason ?: @"", sample.alpha, sample.luma, NSStringFromCGSize(source.bounds.size),
          NSStringFromCGSize(canvas.bounds.size), coversStatusBar, MFFullscreenHandoffCurtainStatusBarHidden(),
          MFFullscreenHandoffCurtainDockState());
    if (sample.luma < MFFullscreenHandoffCurtainDarkLuma) {
        __weak typeof(self) weakSelf = self;
        __weak UIWindow *weakSource = source;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.017 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf refreshDarkStillOfWindow:weakSource contentFrame:contentFrame generation:generation attempt:0];
        });
    }
    return YES;
}

- (void)lowerAfterDelay:(NSTimeInterval)delay reason:(NSString *)reason {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self lowerAfterDelay:delay reason:reason]; });
        return;
    }
    if (!self.raised) return;
    NSUInteger generation = self.generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(delay, 0) * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (!self.raised || self.generation != generation) return;
        // The display turned under the curtain: SpringBoard's canvas is still
        // drawing its first frames in the new orientation. The lifetime alone
        // is not held.
        CFTimeInterval hold = self.orientationChangedAt > 0 && ![reason isEqualToString:@"lifetime"] ?
            self.orientationChangedAt + MFFullscreenHandoffCurtainRotationSettle - CACurrentMediaTime() : 0;
        if (hold > 0.005) {
            NSLog(@"[MeiFlow] fullscreen-handoff-curtain stage=held-through-rotation-v377 reason=%@ holdMs=%.0f rotations=%lu",
                  reason ?: @"", hold * 1000.0, (unsigned long)self.rotationCount);
            [self lowerAfterDelay:hold reason:reason];
            return;
        }
        self.raised = NO;
        self.lowerCount += 1;
        UIWindow *window = self.window;
        UIView *still = self.stillView;
        NSLog(@"[MeiFlow] fullscreen-handoff-curtain stage=lowered-v358 reason=%@ shownMs=%.0f rotations=%lu statusBarHidden=%d chromeHolds=%lu dock=[%@]",
              reason ?: @"", (CACurrentMediaTime() - self.raisedAt) * 1000.0, (unsigned long)self.rotationCount,
              MFFullscreenHandoffCurtainStatusBarHidden(), (unsigned long)self.chromeHoldCount,
              MFFullscreenHandoffCurtainDockState());
        [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : MF_SMALL_WINDOW_MOTION_FADE_DURATION
                              delay:0
                            options:UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ window.alpha = 0; }
                         completion:^(__unused BOOL finished) {
            if (self.raised || self.generation != generation) return;
            [still removeFromSuperview];
            if (self.stillView == still) self.stillView = nil;
            window.hidden = YES;
        }];
    });
}

- (void)dropWithReason:(NSString *)reason {
    if (!NSThread.isMainThread || !self.raised) return;
    self.raised = NO;
    self.generation += 1;
    self.dropCount += 1;
    [self.window.layer removeAllAnimations];
    [self.stillView removeFromSuperview];
    self.stillView = nil;
    self.window.hidden = YES;
    NSLog(@"[MeiFlow] fullscreen-handoff-curtain stage=dropped-v358 reason=%@", reason ?: @"");
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"raised": @(self.raised),
        @"raiseCount": @(self.raiseCount),
        @"rejectedCount": @(self.rejectedCount),
        @"lowerCount": @(self.lowerCount),
        @"dropCount": @(self.dropCount),
        @"lastReason": self.lastReason ?: @"",
        @"lastAlpha": @(self.lastSample.alpha),
        @"lastLuma": @(self.lastSample.luma)
    };
}

@end
