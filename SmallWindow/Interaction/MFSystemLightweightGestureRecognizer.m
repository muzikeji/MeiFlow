#import "MFSystemLightweightGestureRecognizer.h"
#import "MFSystemMiniGestureRecognizer+Subclassing.h"
#import "MFSmallWindowInteractionGeometry.h"
#include <math.h>
@implementation MFSystemLightweightGestureTarget
@end
static MFSmallWindowGeometryRect MFInputRect(CGRect r) {
    return (MFSmallWindowGeometryRect){r.origin.x,r.origin.y,r.size.width,r.size.height};
}
@interface MFSystemLightweightGestureRecognizer ()
@property (nonatomic, assign, readwrite) MFSmallWindowInputRegion latchedRegion;
@property (nonatomic, copy) NSString *lastWhiteTapIdentity;
@property (nonatomic, assign) NSUInteger lastWhiteTapGeneration;
@property (nonatomic, assign) NSTimeInterval lastWhiteTapEnded;
@property (nonatomic, assign) CGPoint lastWhiteTapPoint;
// Outside (Background) taps pair separately from white-bar taps.
@property (nonatomic, copy) NSString *lastOutsideTapIdentity;
@property (nonatomic, assign) NSUInteger lastOutsideTapGeneration;
@property (nonatomic, assign) NSTimeInterval lastOutsideTapEnded;
@property (nonatomic, assign) CGPoint lastOutsideTapPoint;
@property (nonatomic, assign) CGPoint latchedWhiteBarOutwardNormal;
@end
@implementation MFSystemLightweightGestureRecognizer
+ (instancetype)sharedRecognizer {
    static MFSystemLightweightGestureRecognizer *recognizer;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ recognizer=[[self alloc] initPrivate]; });
    return recognizer;
}
- (BOOL)target:(MFSystemMiniGestureTarget *)target admitsPoint:(CGPoint)point {
    if (![target isKindOfClass:MFSystemLightweightGestureTarget.class]) return NO;
    MFSystemLightweightGestureTarget *light=(id)target;
    BOOL excluded = light.pointExclusionHandler != nil && light.pointExclusionHandler(point);
    for (NSValue *value in target.excludedRects) {
        if (CGRectContainsPoint(value.CGRectValue,point)) {excluded=YES;break;}
    }
    self.latchedRegion=MFSmallWindowClassifyInput(
        (MFSmallWindowGeometryPoint){point.x,point.y},MFInputRect(light.backgroundBounds),
        MFInputRect(light.visualFrame),MFInputRect(light.contentFrame),MFInputRect(light.whiteBarFrame),excluded);
    self.latchedWhiteBarOutwardNormal=light.whiteBarOutwardNormal;
    if (self.latchedRegion!=MFSmallWindowInputRegionWhiteBar) self.lastWhiteTapIdentity=nil;
    if (self.latchedRegion!=MFSmallWindowInputRegionBackground) self.lastOutsideTapIdentity=nil;
    return self.latchedRegion!=MFSmallWindowInputRegionExcluded;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    // Rejected additional fingers cannot change the first touch's ownership.
    if (self.trackingGestureActive) return NO;
    // Passive UIKit identity checks only. Keyboard keys, text-effect controls
    // and our optional carrier must never be treated as underlying App input.
    NSString *windowClass=NSStringFromClass(touch.window.class);
    BOOL keyboard=[windowClass isEqualToString:@"UITextEffectsWindow"] ||
        [windowClass isEqualToString:@"MFKeyboardCarrierWindow"] ||
        [windowClass containsString:@"KeyboardWindow"];
    UIView *view=touch.view;
    for (NSUInteger depth=0; view!=nil && depth<24 && !keyboard; depth++,view=view.superview) {
        NSString *name=NSStringFromClass(view.class);
        keyboard=[name hasPrefix:@"UIKeyboard"] || [name hasPrefix:@"_UIKeyboard"] ||
            [name hasPrefix:@"UIInputSet"] || [name hasPrefix:@"UIRemoteKeyboard"] ||
            [name hasPrefix:@"_UIRemoteKeyboard"];
    }
    if (keyboard) {self.lastWhiteTapIdentity=nil;self.lastOutsideTapIdentity=nil;return NO;}
    BOOL accepted=[super gestureRecognizer:gestureRecognizer shouldReceiveTouch:touch];
    if (!accepted) { self.lastWhiteTapIdentity=nil; self.lastOutsideTapIdentity=nil; self.latchedRegion=MFSmallWindowInputRegionExcluded; }
    return accepted;
}
- (void)withdrawTargetIdentity:(NSString *)identity generation:(NSUInteger)generation {
    if ([self.lastWhiteTapIdentity isEqualToString:identity] && self.lastWhiteTapGeneration==generation) self.lastWhiteTapIdentity=nil;
    if ([self.lastOutsideTapIdentity isEqualToString:identity] && self.lastOutsideTapGeneration==generation) self.lastOutsideTapIdentity=nil;
    [super withdrawTargetIdentity:identity generation:generation];
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    self.lastWhiteTapIdentity=nil;self.lastOutsideTapIdentity=nil;
    [super touchesCancelled:touches withEvent:event];
}
- (BOOL)isArmedForTargetIdentity:(NSString *)identity generation:(NSUInteger)generation {
    if (![super isArmedForTargetIdentity:identity generation:generation] || self.targetProvider==nil) return NO;
    MFSystemLightweightGestureTarget *target=(id)self.targetProvider();
    if (![target isKindOfClass:MFSystemLightweightGestureTarget.class]) return NO;
    CGPoint point=CGPointMake(CGRectGetMidX(target.whiteBarFrame),CGRectGetMidY(target.whiteBarFrame));
    return MFSmallWindowClassifyInput((MFSmallWindowGeometryPoint){point.x,point.y},MFInputRect(target.backgroundBounds),
        MFInputRect(target.visualFrame),MFInputRect(target.contentFrame),MFInputRect(target.whiteBarFrame),false)==MFSmallWindowInputRegionWhiteBar;
}
- (CGPoint)whiteBarProjectedVector:(CGPoint)vector {
    MFSmallWindowGeometryPoint projected=MFSmallWindowWhiteBarProjectVector(
        (MFSmallWindowGeometryPoint){vector.x,vector.y},
        (MFSmallWindowGeometryPoint){self.latchedWhiteBarOutwardNormal.x,self.latchedWhiteBarOutwardNormal.y});
    return CGPointMake(projected.x,projected.y);
}
- (CGPoint)whiteBarTranslation {
    return [self whiteBarProjectedVector:self.displayTranslation];
}
- (MFSystemMiniGestureIntent)releaseIntentForTouch:(UITouch *)touch {
    if (self.latchedRegion==MFSmallWindowInputRegionBackground) {
        // 1.0.4-001: behind the switch, a tap pair outside the window closes.
        // The first tap of a pair still yields (Lightweight -> Mini); the shell
        // holds that yield for the pair window and drops it when Close arrives.
        MFSystemLightweightGestureTarget *light=self.targetProvider ? (id)self.targetProvider() : nil;
        BOOL closes=[light isKindOfClass:MFSystemLightweightGestureTarget.class] && light.outsideDoubleTapCloses;
        NSTimeInterval duration=touch.timestamp-self.touchStartTimestamp;
        BOOL tap=self.maximumDistanceFromStart<=MF_SMALL_WINDOW_WHITE_BAR_TAP_MAXIMUM_MOVEMENT && duration>=0 && duration<=0.65;
        if (closes && tap) {
            BOOL pair=MFSmallWindowWhiteBarTapPairMatches(
                self.lastOutsideTapEnded,self.touchStartTimestamp,
                (MFSmallWindowGeometryPoint){self.lastOutsideTapPoint.x,self.lastOutsideTapPoint.y},
                (MFSmallWindowGeometryPoint){self.displayStartPoint.x,self.displayStartPoint.y},
                [self.lastOutsideTapIdentity isEqualToString:self.latchedTargetIdentity] &&
                    self.lastOutsideTapGeneration==self.latchedTargetGeneration);
            if (pair) {self.lastOutsideTapIdentity=nil;return MFSystemMiniGestureIntentClose;}
            self.lastOutsideTapIdentity=self.latchedTargetIdentity;
            self.lastOutsideTapGeneration=self.latchedTargetGeneration;
            self.lastOutsideTapEnded=touch.timestamp;
            self.lastOutsideTapPoint=self.displayPoint;
        } else {
            self.lastOutsideTapIdentity=nil;
        }
        return MFSystemMiniGestureIntentYieldToWorkspace;
    }
    if (self.latchedRegion!=MFSmallWindowInputRegionWhiteBar) return MFSystemMiniGestureIntentNone;
    NSTimeInterval duration=touch.timestamp-self.touchStartTimestamp;
    if (self.maximumDistanceFromStart<=MF_SMALL_WINDOW_WHITE_BAR_TAP_MAXIMUM_MOVEMENT && duration>=0 && duration<=0.65) {
        BOOL pair=MFSmallWindowWhiteBarTapPairMatches(
            self.lastWhiteTapEnded,self.touchStartTimestamp,
            (MFSmallWindowGeometryPoint){self.lastWhiteTapPoint.x,self.lastWhiteTapPoint.y},
            (MFSmallWindowGeometryPoint){self.displayStartPoint.x,self.displayStartPoint.y},
            [self.lastWhiteTapIdentity isEqualToString:self.latchedTargetIdentity] &&
                self.lastWhiteTapGeneration==self.latchedTargetGeneration);
        if (pair) {self.lastWhiteTapIdentity=nil;return MFSystemMiniGestureIntentClose;}
        self.lastWhiteTapIdentity=self.latchedTargetIdentity;
        self.lastWhiteTapGeneration=self.latchedTargetGeneration;
        self.lastWhiteTapEnded=touch.timestamp;
        self.lastWhiteTapPoint=self.displayPoint;
        return MFSystemMiniGestureIntentNone;
    }
    self.lastWhiteTapIdentity=nil;
    // This is only a directional candidate. The Presenter owns the actual
    // source/target geometry and decides completion from release progress.
    MFSmallWindowBottomAction action=MFSmallWindowStickyBottomIntentForTranslation(
        MFSmallWindowBottomActionNone,self.whiteBarTranslation.x,self.whiteBarTranslation.y,
        MF_SMALL_WINDOW_WHITE_BAR_TAP_MAXIMUM_MOVEMENT);
    if (action==MFSmallWindowBottomActionMini) return MFSystemMiniGestureIntentMinimizeLightweight;
    if (action==MFSmallWindowBottomActionFullscreen) return MFSystemMiniGestureIntentFullscreen;
    return MFSystemMiniGestureIntentNone;
}
- (void)reset {
    // Keep only the previous completed tap across UIKit's per-touch reset.
    [super reset];self.latchedRegion=MFSmallWindowInputRegionExcluded;
}
@end
