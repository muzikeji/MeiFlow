#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, MFSceneHostSelectionFailureReason) {
    MFSceneHostSelectionFailureNone = 0,
    MFSceneHostSelectionFailureNoForegroundCandidate,
    MFSceneHostSelectionFailureAmbiguousKeyWindows,
    MFSceneHostSelectionFailureAmbiguousFallbackWindows,
};

typedef struct {
    __strong UIWindowScene *scene;
    __strong UIWindow *window;
    __strong NSString *sceneIdentity;
    __strong NSString *windowIdentity;
    NSUInteger keyWindowCount;
    NSUInteger fallbackWindowCount;
    BOOL ambiguous;
    MFSceneHostSelectionFailureReason failureReason;
} MFSceneHostSelectionResult;

// The foreground-active window scenes in UIKit's connectedScenes order. The
// host selection below and the barrage client's render gate walk this one set
// (audit R24).
static inline NSArray<UIWindowScene *> *MFForegroundActiveWindowScenes(void) {
    NSMutableArray<UIWindowScene *> *scenes = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class] &&
            scene.activationState == UISceneActivationStateForegroundActive) {
            [scenes addObject:(UIWindowScene *)scene];
        }
    }
    return scenes;
}

// Select a host only when UIKit exposes one unambiguous foreground Scene/window
// candidate. A unique key window is authoritative; when no key exists,
// multiple normal fallbacks fail closed. Enumeration order is never used as an
// ownership signal.
static inline MFSceneHostSelectionResult MFSceneHostSelection(void) {
    MFSceneHostSelectionResult result = {0};
    UIWindowScene *selectedScene = nil;
    UIWindow *selectedKeyWindow = nil;
    UIWindow *selectedFallbackWindow = nil;

    for (UIWindowScene *scene in MFForegroundActiveWindowScenes()) {
        for (UIWindow *window in scene.windows) {
            if (window.hidden || window.alpha <= 0.01 ||
                window.windowLevel != UIWindowLevelNormal ||
                window.rootViewController == nil) {
                continue;
            }
            if (window.isKeyWindow) {
                selectedScene = scene;
                selectedKeyWindow = window;
                result.keyWindowCount += 1;
            } else {
                selectedScene = scene;
                selectedFallbackWindow = window;
                result.fallbackWindowCount += 1;
            }
        }
    }

    if (result.keyWindowCount == 1) {
        result.window = selectedKeyWindow;
    } else if (result.keyWindowCount > 1) {
        result.ambiguous = YES;
        result.failureReason = MFSceneHostSelectionFailureAmbiguousKeyWindows;
        return result;
    } else if (result.fallbackWindowCount == 1) {
        result.window = selectedFallbackWindow;
    } else if (result.fallbackWindowCount > 1) {
        result.ambiguous = YES;
        result.failureReason = MFSceneHostSelectionFailureAmbiguousFallbackWindows;
        return result;
    } else {
        result.failureReason = MFSceneHostSelectionFailureNoForegroundCandidate;
        return result;
    }

    result.scene = result.window.windowScene ?: selectedScene;
    // Keep identity available on older/fake UIKit surfaces as well; pointer
    // identity is stable for the lifetime of the selected objects and avoids
    // depending on scene-session APIs that are unavailable in test fixtures.
    result.sceneIdentity = [NSString stringWithFormat:@"%p", result.scene];
    result.windowIdentity = [NSString stringWithFormat:@"%p", result.window];
    return result;
}

// Compatibility helper for callers that only need the selected window.
static inline __attribute__((unused)) UIWindow *MFSceneHostWindowSelection(void) {
    return MFSceneHostSelection().window;
}
