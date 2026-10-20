#import "MFSceneSurfaceContainerView.h"
#import "Runtime/MFLiveObjects.h"
#import "../../Runtime/MFContentLayout.h"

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
@property (nonatomic, strong) UIView *sceneCanvasView;
@property (nonatomic, copy, readwrite) NSDictionary *contentLayout;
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
MF_LIVE_OBJECTS_TRACK(MFSceneSurfaceContainerView)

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
        UIView *sceneCanvas=[[UIView alloc]initWithFrame:self.bounds];
        sceneCanvas.bounds=self.bounds;
        sceneCanvas.userInteractionEnabled=YES;
        [sceneCanvas addSubview:normalizationView];
        [self addSubview:sceneCanvas];
        self.sceneCanvasView=sceneCanvas;
    }
    return self;
}

- (BOOL)canApplyContentLayout:(NSDictionary *)layout {
    MFContentLayoutGeometry g=MFContentLayoutParse(layout);
    CGRect native=self.presentationView.bounds;
    CGAffineTransform t=self.presentationView.transform;
    return g.valid && self.presentationView.superview==self.orientationNormalizationView &&
        fabs(native.origin.x-g.sceneBounds.origin.x)<=.5 && fabs(native.origin.y-g.sceneBounds.origin.y)<=.5 &&
        fabs(native.size.width-g.sceneBounds.size.width)<=.5 && fabs(native.size.height-g.sceneBounds.size.height)<=.5 &&
        (MFSceneSurfaceTransformIsIdentity(t)||MFSceneSurfaceTransformIsExactQuarterTurn(t));
}

- (BOOL)applyContentLayout:(NSDictionary *)layout {
    if(![self canApplyContentLayout:layout])return NO;
    MFContentLayoutGeometry g=MFContentLayoutParse(layout);
    CGAffineTransform native=self.presentationView.transform;
    BOOL quarter=MFSceneSurfaceTransformIsExactQuarterTurn(native);
    CGSize size=quarter?CGSizeMake(g.sceneBounds.size.height,g.sceneBounds.size.width):g.sceneBounds.size;
    self.presentationTransform=native;self.orientationNormalizationSupported=YES;
    self.orientationNormalizationApplied=quarter;
    self.orientationNormalizationTransform=CGAffineTransformInvert(native);
    self.orientationNormalizationView.bounds=CGRectMake(0,0,size.width,size.height);
    self.orientationNormalizationView.center=CGPointMake(CGRectGetMidX(g.sceneBounds),CGRectGetMidY(g.sceneBounds));
    self.orientationNormalizationView.transform=self.orientationNormalizationTransform;
    self.presentationView.center=CGPointMake(size.width*.5,size.height*.5);
    CGAffineTransform inverse=CGAffineTransformInvert(g.windowToScene);
    self.bounds=g.windowBounds;
    self.sceneCanvasView.bounds=g.sceneBounds;
    self.sceneCanvasView.center=CGPointApplyAffineTransform(CGPointMake(CGRectGetMidX(g.sceneBounds),CGRectGetMidY(g.sceneBounds)),inverse);
    self.sceneCanvasView.transform=CGAffineTransformMake(inverse.a,inverse.b,inverse.c,inverse.d,0,0);
    self.contentLayout=[layout copy];
    return YES;
}

@end
