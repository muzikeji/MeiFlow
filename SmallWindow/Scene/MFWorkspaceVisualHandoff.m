#import "MFWorkspaceVisualHandoff.h"
#import "MFSceneOwnerHandoffController.h"
#import "MFSmallWindowDisplayCoordinateMapper.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <math.h>

static id MFVisualObject(id object,NSString *name) {
    Method m=class_getInstanceMethod([object class],NSSelectorFromString(name));
    if (m==NULL || strcmp(method_getTypeEncoding(m),"@16@0:8")!=0) return nil;
    return ((id(*)(id,SEL))objc_msgSend)(object,NSSelectorFromString(name));
}
static uint32_t MFVisualContext(id object,NSString *name) {
    Method m=class_getInstanceMethod([object class],NSSelectorFromString(name));
    if (m==NULL || strcmp(method_getTypeEncoding(m),"I16@0:8")!=0) return 0;
    return ((uint32_t(*)(id,SEL))objc_msgSend)(object,NSSelectorFromString(name));
}
static NSString *MFVisualToken(id object) {
    return object?[NSString stringWithFormat:@"%p",(__bridge void*)object]:@"";
}
static NSDictionary *MFVisualView(UIView *view,NSSet<NSNumber *> *contexts) {
    if (![view isKindOfClass:UIView.class]) return @{@"available":@NO,@"visible":@NO,@"drawable":@NO};
    UIWindow *window=view.window;
    BOOL visible=window!=nil && !window.hidden && window.alpha>0.01;
    for (UIView *v=view;v!=nil;v=v.superview) visible=visible && !v.hidden && v.alpha>0.01;
    CGRect rect=window?MFSmallWindowPhysicalRectForView(view,view.bounds):CGRectNull;
    CGRect display=window.screen.coordinateSpace.bounds;
    visible=visible && !CGRectIsNull(rect) && !CGRectIsInfinite(rect) &&
        !CGRectIsEmpty(rect) && isfinite(rect.origin.x) && isfinite(rect.origin.y) &&
        !CGRectIsEmpty(CGRectIntersection(rect,display));
    NSMutableArray<CALayer *> *pending=[NSMutableArray new];
    if (view.layer) [pending addObject:view.layer];
    NSMutableSet<NSNumber *> *matched=[NSMutableSet new];
    NSUInteger visited=0;BOOL truncated=NO;
    Class hostClass=NSClassFromString(@"CALayerHost");
    while (pending.count>0) {
        if (++visited>256) {truncated=YES;break;}
        CALayer *layer=pending.lastObject;[pending removeLastObject];
        if (layer.hidden || layer.opacity<=0.01 || CGRectIsEmpty(layer.bounds)) continue;
        if (hostClass!=Nil && [layer isKindOfClass:hostClass]) {
            uint32_t context=MFVisualContext(layer,@"contextId");
            if (!context) context=MFVisualContext(layer,@"contextID");
            if (context && [contexts containsObject:@(context)]) [matched addObject:@(context)];
        }
        [pending addObjectsFromArray:layer.sublayers ?: @[]];
    }
    CGRect overlap=CGRectIntersection(rect,display);
    double displayArea=display.size.width*display.size.height;
    double coverage=(!CGRectIsNull(overlap) && !CGRectIsInfinite(overlap) && displayArea>0)
        ? overlap.size.width*overlap.size.height/displayArea : 0;
    return @{@"available":@YES,@"view":MFVisualToken(view),@"window":MFVisualToken(window),
        @"windowAlpha":@(window.alpha),@"windowHidden":@(window.hidden),
        @"displayCoverage":@(isfinite(coverage)?fmax(0,fmin(1,coverage)):0),
        @"physicalFrame":NSStringFromCGRect(rect),@"visible":@(visible),
        @"drawable":@(matched.count>0&&!truncated),@"matchedContextIDs":matched.allObjects,
        @"traversalTruncated":@(truncated),@"targetFirstFrameProven":@NO};
}

NSDictionary<NSString *,id> *MFWorkspaceVisualHandoffSnapshot(id session) {
    NSDictionary *unavailable=@{@"available":@NO,@"sourceDrawable":@NO,@"targetPrepared":@NO,
        @"targetDrawable":@NO,@"targetFirstFrameProven":@NO};
    if (!NSThread.isMainThread || session==nil) return unavailable;
    @try {
        id scene=MFVisualObject(session,@"sceneObject");
        id source=MFVisualObject(session,@"scenePresenterObject");
        if (scene==nil || (source!=nil && MFVisualObject(source,@"scene")!=scene)) return unavailable;
        id target=[[MFSceneOwnerHandoffController sharedController]
            currentNativePresenterForExactScene:scene excludingPresenter:source];
        id layers=MFVisualObject(MFVisualObject(scene,@"layerManager"),@"layers");
        NSMutableSet<NSNumber *> *contexts=[NSMutableSet new];
        if ([layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
            for (id layer in layers) {uint32_t value=MFVisualContext(layer,@"contextID");if(value)[contexts addObject:@(value)];}
        }
        NSDictionary *src=MFVisualView(MFVisualObject(source,@"presentationView"),contexts);
        NSDictionary *dst=MFVisualView(MFVisualObject(target,@"presentationView"),contexts);
        BOOL exactTarget=target!=nil && target!=source && MFVisualObject(target,@"scene")==scene;
        BOOL prepared=exactTarget && [dst[@"visible"] boolValue];
        return @{@"available":@YES,@"scene":MFVisualToken(scene),@"sourcePresenter":MFVisualToken(source),
            @"targetPresenter":MFVisualToken(target),@"source":src,@"target":dst,
            @"sourceDrawable":src[@"drawable"] ?: @NO,@"sourceVisible":src[@"visible"] ?: @NO,
            @"targetPrepared":@(prepared),@"targetDrawable":@(prepared&&[dst[@"drawable"] boolValue]),
            @"targetFirstFrameProven":@NO,@"route":@"exact-native-setter-shadow-paired-view-contexts-v351"};
    } @catch (NSException *exception) {
        NSMutableDictionary *failure=[unavailable mutableCopy];failure[@"exception"]=exception.name ?: @"";return failure;
    }
}
