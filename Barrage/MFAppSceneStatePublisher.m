#import "MFAppSceneStatePublisher.h"

#import <UIKit/UIKit.h>
#include <math.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "../Runtime/MFSceneStateBridge.h"
#import "../Runtime/MFCandidateIdentity.h"
#import "../Runtime/MFContentLayout.h"

static id MFGeometryNumber(CGFloat value) { return isfinite(value) ? @(value) : NSNull.null; }
static NSArray *MFGeometryRect(CGRect r) {
    return @[MFGeometryNumber(r.origin.x),MFGeometryNumber(r.origin.y),MFGeometryNumber(r.size.width),MFGeometryNumber(r.size.height)];
}
static NSArray *MFGeometryTransform(CGAffineTransform t) {
    return @[MFGeometryNumber(t.a),MFGeometryNumber(t.b),MFGeometryNumber(t.c),MFGeometryNumber(t.d),MFGeometryNumber(t.tx),MFGeometryNumber(t.ty)];
}
static CGAffineTransform MFWindowTransformToSpace(UIWindow *window, id<UICoordinateSpace> space) {
    CGPoint o=[window convertPoint:CGPointZero toCoordinateSpace:space];
    CGPoint x=[window convertPoint:CGPointMake(1,0) toCoordinateSpace:space];
    CGPoint y=[window convertPoint:CGPointMake(0,1) toCoordinateSpace:space];
    return CGAffineTransformMake(x.x-o.x,x.y-o.y,y.x-o.x,y.y-o.y,o.x,o.y);
}

// Read-only public coordinate conversion. This is evidence, not a layout policy
// and not a request to rotate the Scene or the hosted App.
static NSDictionary *MFAppWindowSceneGeometrySnapshot(UIWindow *window, NSString *sceneIdentifier) {
    UIWindowScene *scene=window.windowScene;
    id<UICoordinateSpace> space=scene.coordinateSpace;
    id<UICoordinateSpace> fixed=window.screen.fixedCoordinateSpace;
    if (window==nil || scene==nil || space==nil || fixed==nil) return @{@"available":@NO,@"reason":@"window-or-coordinate-space-unavailable"};
    @try {
        CGRect bounds=window.bounds,sceneBounds=space.bounds;
        CGAffineTransform toScene=MFWindowTransformToSpace(window,space);
        CGAffineTransform toFixed=MFWindowTransformToSpace(window,fixed);
        CGRect mapped=[window convertRect:bounds toCoordinateSpace:space];
        CGFloat determinant=toScene.a*toScene.d-toScene.b*toScene.c;
        BOOL invertible=isfinite(determinant)&&fabs(determinant)>0.000001;
        CGPoint points[]={bounds.origin,CGPointMake(CGRectGetMaxX(bounds),CGRectGetMinY(bounds)),
            CGPointMake(CGRectGetMinX(bounds),CGRectGetMaxY(bounds)),CGPointMake(CGRectGetMaxX(bounds),CGRectGetMaxY(bounds)),
            CGPointMake(CGRectGetMidX(bounds),CGRectGetMidY(bounds))};
        CGFloat fitError=0,roundTripError=invertible?0:INFINITY;
        for(NSUInteger i=0;i<5;i++) {
            CGPoint actual=[window convertPoint:points[i] toCoordinateSpace:space];
            CGPoint predicted=CGPointApplyAffineTransform(points[i],toScene);
            CGFloat e=hypot(actual.x-predicted.x,actual.y-predicted.y);
            fitError=isfinite(e)?MAX(fitError,e):INFINITY;
            if(invertible) {
                CGPoint back=[window convertPoint:actual fromCoordinateSpace:space];
                e=hypot(back.x-points[i].x,back.y-points[i].y);
                roundTripError=isfinite(e)?MAX(roundTripError,e):INFINITY;
            }
        }
        CGFloat coverageError=MAX(MAX(fabs(mapped.origin.x-sceneBounds.origin.x),fabs(mapped.origin.y-sceneBounds.origin.y)),
            MAX(fabs(mapped.size.width-sceneBounds.size.width),fabs(mapped.size.height-sceneBounds.size.height)));
        BOOL stable=window.windowScene==scene&&CGRectEqualToRect(window.bounds,bounds)&&CGRectEqualToRect(space.bounds,sceneBounds);
        BOOL mappingValid=stable&&invertible&&!CGRectIsEmpty(bounds)&&!CGRectIsNull(bounds)&&!CGRectIsInfinite(bounds)&&
            !CGRectIsEmpty(sceneBounds)&&!CGRectIsNull(mapped)&&!CGRectIsInfinite(mapped)&&fitError<=0.25&&roundTripError<=0.25;
        CGFloat angle=atan2(toScene.b,toScene.a)*180.0/M_PI;
        return @{
            @"available":@YES,@"sceneIdentifier":sceneIdentifier ?: @"",@"windowToken":[NSString stringWithFormat:@"%p",window],
            @"windowClass":NSStringFromClass(window.class),@"windowLevel":MFGeometryNumber(window.windowLevel),
            @"sceneOrientation":@(scene.interfaceOrientation),@"windowBounds":MFGeometryRect(bounds),@"sceneBounds":MFGeometryRect(sceneBounds),
            @"windowToScene":MFGeometryTransform(toScene),@"windowToFixed":MFGeometryTransform(toFixed),
            @"windowViewTransform":MFGeometryTransform(window.transform),@"mappedWindowBounds":MFGeometryRect(mapped),
            @"determinant":MFGeometryNumber(determinant),@"xAxisDegreesInScene":MFGeometryNumber(angle),
            @"affineFitError":MFGeometryNumber(fitError),@"roundTripError":MFGeometryNumber(roundTripError),
            @"sceneCoverageError":MFGeometryNumber(coverageError),@"fillsScene":@(isfinite(coverageError)&&coverageError<=0.5),
            @"captureStable":@(stable),@"mappingValid":@(mappingValid)
        };
    } @catch (NSException *exception) {
        return @{@"available":@NO,@"reason":@"coordinate-conversion-exception",@"exception":exception.name ?: @""};
    }
}

static NSDictionary *MFRecordAppWindowSceneGeometry(UIWindow *window, NSString *bundle, NSString *sceneID, BOOL force) {
    static NSDictionary *last;
    static uint64_t sequence;
    static BOOL identityLogged;
    NSDictionary *snapshot=MFAppWindowSceneGeometrySnapshot(window,sceneID);
    if (!force&&[snapshot isEqual:last]) return snapshot;
    last=snapshot;
    if(!identityLogged) {
        NSMutableDictionary *identity=[MFMeiFlowCandidateIdentity() mutableCopy];
        identity[@"bundleIdentifier"]=bundle;identity[@"pid"]=@(NSProcessInfo.processInfo.processIdentifier);
        NSData *data=[NSJSONSerialization dataWithJSONObject:identity options:NSJSONWritingSortedKeys error:nil];
        NSLog(@"[MeiFlow] window-scene-geometry-identity %@",[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]);
        identityLogged=YES;
    }
    sequence++;
    // Keep each record below the syslog string truncation boundary; the two
    // parts share a process-local sequence and contain no App content.
    NSArray *groups=@[
        @[@"available",@"reason",@"exception",@"sceneIdentifier",@"windowToken",@"windowClass",@"windowLevel",@"sceneOrientation",@"windowBounds",@"sceneBounds",@"windowToScene",@"windowToFixed"],
        @[@"windowViewTransform",@"mappedWindowBounds",@"determinant",@"xAxisDegreesInScene",@"affineFitError",@"roundTripError",@"sceneCoverageError",@"fillsScene",@"captureStable",@"mappingValid"]
    ];
    for(NSUInteger part=0;part<groups.count;part++) {
        NSMutableDictionary *record=[NSMutableDictionary dictionary];
        for(NSString *key in groups[part]) if(snapshot[key]) record[key]=snapshot[key];
        NSData *data=[NSJSONSerialization dataWithJSONObject:record options:NSJSONWritingSortedKeys error:nil];
        NSLog(@"[MeiFlow] window-scene-geometry sample=%llu part=%lu data=%@",(unsigned long long)sequence,(unsigned long)part,
            [[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]);
    }
    return snapshot;
}

static BOOL MFAppSceneStatePublisherStarted;
static NSMutableArray<id> *MFAppSceneStateObserverTokens;
static NSString *MFAppSceneStateLastSceneIdentifier;
static UIInterfaceOrientation MFAppSceneStateLastInterfaceOrientation;
static CGSize MFAppSceneStateLastWindowSize;
static NSDictionary *MFAppSceneStateLastContentLayout;
static BOOL MFAppSceneStateLastActive;
static uint64_t MFAppSceneStateGeometryGeneration;
static BOOL MFAppSceneStateFollowupScheduled;

static BOOL MFAppSceneStateExactObjectGetter(id target,
                                             NSString *selectorName,
                                             id *value) {
    if (value != NULL) {
        *value = nil;
    }
    Method method = target == nil ? NULL : class_getInstanceMethod(
        [target class], NSSelectorFromString(selectorName));
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    if (types == NULL || types[0] != '@' ||
        method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id result = sendObject(target, NSSelectorFromString(selectorName));
        if (value != NULL) {
            *value = result;
        }
        return result != nil;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static NSString *MFAppSceneStateExactIdentifier(UIWindowScene *windowScene) {
    id scene = nil;
    id identifier = nil;
    if (!MFAppSceneStateExactObjectGetter(windowScene, @"_scene", &scene) ||
        !MFAppSceneStateExactObjectGetter(scene, @"identifier", &identifier) ||
        ![identifier isKindOfClass:NSString.class]) {
        return @"";
    }
    return identifier;
}

static UIWindow *MFAppSceneStateHostWindow(void) {
    UIWindow *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) {
            continue;
        }
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.hidden || window.alpha <= 0.0 ||
                window.rootViewController == nil) {
                continue;
            }
            if (window.keyWindow) {
                return window;
            }
            if (fallback == nil &&
                fabs(window.windowLevel - UIWindowLevelNormal) < 0.5) {
                fallback = window;
            }
        }
    }
    return fallback;
}

static void MFAppSceneStatePublishWithRefresh(BOOL forceInactive, BOOL forceRefresh) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MFAppSceneStatePublishWithRefresh(forceInactive, forceRefresh);
        });
        return;
    }
    UIApplication *application = UIApplication.sharedApplication;
    UIWindow *hostWindow = forceInactive ? nil : MFAppSceneStateHostWindow();
    BOOL active = !forceInactive &&
        application.applicationState == UIApplicationStateActive &&
        hostWindow != nil;
    UIWindowScene *windowScene = active ? hostWindow.windowScene : nil;
    CGSize size = hostWindow == nil ? CGSizeZero : hostWindow.bounds.size;
    UIInterfaceOrientation orientation = active
        ? windowScene.interfaceOrientation : UIInterfaceOrientationUnknown;
    NSString *sceneIdentifier = active
        ? MFAppSceneStateExactIdentifier(windowScene) : @"";
    NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier ?: @"";
    if (bundleIdentifier.length == 0) {
        return;
    }
    NSDictionary *geometry=MFRecordAppWindowSceneGeometry(active ? hostWindow : nil,bundleIdentifier,sceneIdentifier,forceRefresh);
    NSDictionary *contentLayout=nil;
    if(active&&[geometry[@"mappingValid"]boolValue]&&[geometry[@"fillsScene"]boolValue]) {
        NSMutableDictionary *candidate=[geometry mutableCopy];candidate[@"version"]=@1;
        candidate[@"sourcePID"]=@(NSProcessInfo.processInfo.processIdentifier);
        candidate[@"sourceWindow"]=geometry[@"windowToken"];
        contentLayout=MFContentLayoutNormalize(candidate);
    }
    BOOL sameLayout=contentLayout==MFAppSceneStateLastContentLayout||[contentLayout isEqual:MFAppSceneStateLastContentLayout];

    BOOL changed = MFAppSceneStateGeometryGeneration == 0 ||
        active != MFAppSceneStateLastActive ||
        ![sceneIdentifier isEqualToString:
            MFAppSceneStateLastSceneIdentifier ?: @""] ||
        orientation != MFAppSceneStateLastInterfaceOrientation ||
        !CGSizeEqualToSize(size, MFAppSceneStateLastWindowSize) || !sameLayout;
    if (!changed && !forceRefresh && [MFSceneStateBridge hasForegroundStateDeliveryForGeneration:
            MFAppSceneStateGeometryGeneration]) {
        return;
    }
    // A real lifecycle/geometry event can rearm an exhausted send with a fresh
    // sample. It does not schedule an idle heartbeat or revive an old capture.
    MFAppSceneStateGeometryGeneration += 1;
    MFAppSceneStateLastActive = active;
    MFAppSceneStateLastSceneIdentifier = [sceneIdentifier copy];
    MFAppSceneStateLastInterfaceOrientation = orientation;
    MFAppSceneStateLastWindowSize = size;
    MFAppSceneStateLastContentLayout=contentLayout;
    NSMutableDictionary *state=[@{
        @"bundleIdentifier": bundleIdentifier,
        @"sceneIdentifier": sceneIdentifier,
        @"active": @(active),
        @"landscape": @(active && size.width > size.height),
        @"interfaceOrientation": @((NSInteger)orientation),
        @"width": @(size.width),
        @"height": @(size.height),
        @"geometryGeneration": @(MFAppSceneStateGeometryGeneration),
        @"capturedAt": [NSDate date]
    } mutableCopy];
    if(contentLayout)state[@"contentLayout"]=contentLayout;
    [MFSceneStateBridge publishForegroundState:state];
}

static void MFAppSceneStatePublish(BOOL forceInactive) {
    MFAppSceneStatePublishWithRefresh(forceInactive, NO);
}

@implementation MFAppSceneStatePublisher

+ (void)start {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self start]; });
        return;
    }
    @synchronized (self) {
        if (MFAppSceneStatePublisherStarted) {
            return;
        }
        MFAppSceneStatePublisherStarted = YES;
        MFAppSceneStateObserverTokens = [NSMutableArray array];
    }

    [MFSceneStateBridge startClientWithRefreshHandler:^{
        MFAppSceneStatePublishWithRefresh(NO, YES);
    }];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    NSArray<NSNotificationName> *activeNames = @[
        UIApplicationDidBecomeActiveNotification,
        UISceneDidActivateNotification,
        UIWindowDidBecomeKeyNotification,
        UIDeviceOrientationDidChangeNotification,
        @"UIApplicationDidChangeStatusBarOrientationNotification"
    ];
    for (NSNotificationName name in activeNames) {
        id token = [center addObserverForName:name
                                      object:nil
                                       queue:NSOperationQueue.mainQueue
                                  usingBlock:^(NSNotification *note) {
            BOOL forceRefresh = [note.name isEqualToString:UIApplicationDidBecomeActiveNotification];
            // This observer already runs on main. A cold App may keep main
            // busy for seconds after makeKeyWindow; send the currently valid
            // sample to our background transport before that work resumes.
            MFAppSceneStatePublishWithRefresh(NO, forceRefresh);
            if(MFAppSceneStateFollowupScheduled)return;
            MFAppSceneStateFollowupScheduled=YES;
            dispatch_async(dispatch_get_main_queue(), ^{
                MFAppSceneStateFollowupScheduled=NO;
                MFAppSceneStatePublishWithRefresh(NO, NO);
            });
        }];
        [MFAppSceneStateObserverTokens addObject:token];
    }
    NSArray<NSNotificationName> *inactiveNames = @[
        UISceneWillDeactivateNotification,
        UISceneDidEnterBackgroundNotification,
        UIWindowDidResignKeyNotification
    ];
    for (NSNotificationName name in inactiveNames) {
        id token = [center addObserverForName:name
                                      object:nil
                                       queue:NSOperationQueue.mainQueue
                                  usingBlock:^(__unused NSNotification *note) {
            dispatch_async(dispatch_get_main_queue(), ^{
                MFAppSceneStatePublish(NO);
            });
        }];
        [MFAppSceneStateObserverTokens addObject:token];
    }
    NSArray<NSNotificationName> *applicationInactiveNames = @[
        UIApplicationWillResignActiveNotification,
        UIApplicationDidEnterBackgroundNotification
    ];
    for (NSNotificationName name in applicationInactiveNames) {
        id token = [center addObserverForName:name
                                      object:nil
                                       queue:NSOperationQueue.mainQueue
                                  usingBlock:^(__unused NSNotification *note) {
            MFAppSceneStatePublish(YES);
        }];
        [MFAppSceneStateObserverTokens addObject:token];
    }
    MFAppSceneStatePublish(NO);
}

@end
