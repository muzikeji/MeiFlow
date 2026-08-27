#import "MFSceneSurfaceContainerView.h"

#include <math.h>

static BOOL MFSceneSurfaceTransformIsIdentity(CGAffineTransform transform) {
    return CGAffineTransformEqualToTransform(
        transform, CGAffineTransformIdentity);
}

static BOOL MFSceneSurfaceTransformIsExactQuarterTurn(
    CGAffineTransform transform
) {
    static CGFloat const tolerance = 0.0001;
    return isfinite(transform.a) && isfinite(transform.b) &&
        isfinite(transform.c) && isfinite(transform.d) &&
        fabs(transform.a) <= tolerance &&
        fabs(transform.d) <= tolerance &&
        fabs(transform.tx) <= tolerance &&
        fabs(transform.ty) <= tolerance &&
        fabs(fabs(transform.b) - 1.0) <= tolerance &&
        fabs(fabs(transform.c) - 1.0) <= tolerance &&
        fabs(transform.b + transform.c) <= tolerance;
}

@interface MFSceneSurfaceContainerView ()
@property (nonatomic, strong, readwrite) UIView *presentationView;
@property (nonatomic, strong) UIView *orientationNormalizationView;
@property (nonatomic, assign, readwrite)
    BOOL orientationNormalizationSupported;
@property (nonatomic, assign, readwrite)
    BOOL orientationNormalizationApplied;
@property (nonatomic, assign, readwrite) CGAffineTransform
    presentationTransform;
@property (nonatomic, assign, readwrite) CGAffineTransform
    orientationNormalizationTransform;
@end

@implementation MFSceneSurfaceContainerView

- (instancetype)initWithPresentationView:(UIView *)presentationView {
    NSParameterAssert(presentationView != nil);
    self = [super initWithFrame:presentationView.bounds];
    if (self != nil) {
        _presentationView = presentationView;
        self.backgroundColor = UIColor.clearColor;
        self.clipsToBounds = YES;
        self.presentationTransform = presentationView.transform;
        BOOL identity = MFSceneSurfaceTransformIsIdentity(
            self.presentationTransform);
        BOOL quarterTurn = MFSceneSurfaceTransformIsExactQuarterTurn(
            self.presentationTransform);
        self.orientationNormalizationSupported = identity || quarterTurn;
        self.orientationNormalizationApplied = quarterTurn;
        self.orientationNormalizationTransform = quarterTurn ?
            CGAffineTransformInvert(self.presentationTransform) :
            CGAffineTransformIdentity;

        CGSize normalizationSize = quarterTurn ?
            CGSizeMake(CGRectGetHeight(self.bounds),
                       CGRectGetWidth(self.bounds)) :
            self.bounds.size;
        UIView *normalizationView = [[UIView alloc]
            initWithFrame:CGRectMake(
                0.0, 0.0,
                normalizationSize.width,
                normalizationSize.height)];
        normalizationView.bounds = CGRectMake(
            0.0, 0.0,
            normalizationSize.width,
            normalizationSize.height);
        normalizationView.center = CGPointMake(
            CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
        normalizationView.backgroundColor = UIColor.clearColor;
        normalizationView.userInteractionEnabled = YES;
        normalizationView.transform =
            self.orientationNormalizationTransform;
        self.orientationNormalizationView = normalizationView;

        presentationView.autoresizingMask = UIViewAutoresizingNone;
        presentationView.bounds = self.bounds;
        presentationView.center = CGPointMake(
            CGRectGetMidX(normalizationView.bounds),
            CGRectGetMidY(normalizationView.bounds));
        [normalizationView addSubview:presentationView];
        [self addSubview:normalizationView];
    }
    return self;
}

@end
