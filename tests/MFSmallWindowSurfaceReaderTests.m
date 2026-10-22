#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

#import "../SmallWindow/Presentation/MFSmallWindowSurfaceReader.h"

@implementation UIView
- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _alpha = 1.0;
        _subviews = @[];
        _layer = [CALayer new];
    }
    return self;
}

- (CGRect)convertRect:(CGRect)rect toView:(UIView *)view {
    (void)view;
    return rect;
}
@end

@implementation UIWindow
@end

@interface MFTestLayerHostView : UIView
@end
@implementation MFTestLayerHostView
@end

@interface MFTestLayerHostLayer : CALayer
@end
@implementation MFTestLayerHostLayer
@end

static UIView *MFVisibleView(Class viewClass) {
    UIView *view = [[viewClass alloc] init];
    view.bounds = CGRectMake(0.0, 0.0, 100.0, 100.0);
    return view;
}

static CALayer *MFVisibleLayer(Class layerClass) {
    CALayer *layer = [[layerClass alloc] init];
    layer.bounds = CGRectMake(0.0, 0.0, 100.0, 100.0);
    return layer;
}

static BOOL MFLive(UIView *host) {
    return [MFSmallWindowSurfaceClientSurfaceEvidence(host)[@"live"]
        boolValue];
}

int main(void) {
    @autoreleasepool {
        UIView *host = MFVisibleView(UIView.class);
        host.subviews = @[MFVisibleView(MFTestLayerHostView.class)];
        assert(MFLive(host));

        // The supplied host is the staging root. Its reveal state is owned by
        // the outer presenter contract and must not hide an internally live
        // surface from this descendant-only probe.
        host.hidden = YES;
        host.alpha = 0.0;
        assert(MFLive(host));

        host = MFVisibleView(UIView.class);
        UIView *hiddenAncestor = MFVisibleView(UIView.class);
        hiddenAncestor.hidden = YES;
        hiddenAncestor.subviews = @[
            MFVisibleView(MFTestLayerHostView.class)
        ];
        host.subviews = @[hiddenAncestor];
        assert(!MFLive(host));

        host = MFVisibleView(UIView.class);
        UIView *transparentAncestor = MFVisibleView(UIView.class);
        transparentAncestor.alpha = 0.0;
        transparentAncestor.subviews = @[
            MFVisibleView(MFTestLayerHostView.class)
        ];
        host.subviews = @[transparentAncestor];
        assert(!MFLive(host));

        host = MFVisibleView(UIView.class);
        CALayer *hiddenLayerAncestor = MFVisibleLayer(CALayer.class);
        hiddenLayerAncestor.hidden = YES;
        hiddenLayerAncestor.sublayers = @[
            MFVisibleLayer(MFTestLayerHostLayer.class)
        ];
        host.layer.sublayers = @[hiddenLayerAncestor];
        assert(!MFLive(host));

        host = MFVisibleView(UIView.class);
        CALayer *transparentLayerAncestor = MFVisibleLayer(CALayer.class);
        transparentLayerAncestor.opacity = 0.0f;
        transparentLayerAncestor.sublayers = @[
            MFVisibleLayer(MFTestLayerHostLayer.class)
        ];
        host.layer.sublayers = @[transparentLayerAncestor];
        assert(!MFLive(host));
    }
    puts("MFSmallWindowSurfaceReaderTests passed");
    return 0;
}
