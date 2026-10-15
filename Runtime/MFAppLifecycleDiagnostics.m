#import "MFAppLifecycleDiagnostics.h"
#import "MFVerboseLogging.h"
#import "MFSceneStateBridge.h"
#import "MFContentLayout.h"
#import "MFCandidateIdentity.h"
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>

static NSUInteger MFDiagnosticSequence;
static NSMutableArray *MFDiagnosticObservers;
static CFAbsoluteTime MFDiagnosticStart;
static NSString *MFDiagnosticToken(id obj) { return obj ? [NSString stringWithFormat:@"%p",(__bridge void *)obj] : @""; }

static void MFDiagnosticJSON(NSString *part, NSUInteger sequence, NSDictionary *data) {
    NSData *json=[NSJSONSerialization dataWithJSONObject:data options:NSJSONWritingSortedKeys error:nil];
    if(json) MFVerboseLog(@"[MeiFlow] app-lifecycle-diagnostic sequence=%lu part=%@ data=%@",(unsigned long)sequence,part,[[NSString alloc]initWithData:json encoding:NSUTF8StringEncoding]);
}

static NSDictionary *MFDiagnosticCapture(AVCaptureSession *session) {
    if(!session)return @{};
    @try {
        NSUInteger videoInputs=0;
        for(AVCaptureInput *input in session.inputs) for(AVCaptureInputPort *port in input.ports)
            if([port.mediaType isEqualToString:AVMediaTypeVideo])videoInputs++;
        NSMutableDictionary *d=[@{@"session":MFDiagnosticToken(session),@"class":NSStringFromClass(session.class),
            @"running":@(session.running),@"interrupted":@(session.interrupted),@"videoInputs":@(videoInputs),
            @"outputCount":@(session.outputs.count),@"authorization":@([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo])}mutableCopy];
        if(@available(iOS 16.0,*)) {
            d[@"multitaskingSupported"]=@(session.multitaskingCameraAccessSupported);
            d[@"multitaskingEnabled"]=@(session.multitaskingCameraAccessEnabled);
        }
        NSMutableArray *connections=[NSMutableArray new];
        for(AVCaptureConnection *connection in session.connections) {
            if(connections.count==6)break;
            [connections addObject:@{@"active":@(connection.active),@"enabled":@(connection.enabled),@"portCount":@(connection.inputPorts.count)}];
        }
        d[@"connections"]=connections;
        return d;
    } @catch(__unused NSException *e) {return @{@"readFailed":@YES};}
}

static NSArray *MFDiagnosticPreviewLayers(UIWindow *window) {
    NSMutableArray<CALayer *> *queue=[NSMutableArray arrayWithObject:window.layer];
    NSMutableArray *result=[NSMutableArray new];NSUInteger visited=0;
    while(queue.count && visited++<320 && result.count<4) {
        CALayer *layer=queue.lastObject;[queue removeLastObject];
        if([layer isKindOfClass:AVCaptureVideoPreviewLayer.class]) {
            AVCaptureVideoPreviewLayer *preview=(id)layer;BOOL ancestorHidden=NO;float opacity=1;
            for(CALayer *parent=preview;parent;parent=parent.superlayer) {ancestorHidden|=parent.hidden;opacity*=parent.opacity;}
            [result addObject:@{@"layer":MFDiagnosticToken(preview),@"session":MFDiagnosticToken(preview.session),
                @"frame":NSStringFromCGRect(preview.frame),@"bounds":NSStringFromCGRect(preview.bounds),
                @"ancestorHidden":@(ancestorHidden),@"opacity":@(opacity),@"connectionPresent":@(preview.connection!=nil),
                @"connectionActive":@(preview.connection.active),@"connectionEnabled":@(preview.connection.enabled),
                @"running":@(preview.session.running),@"interrupted":@(preview.session.interrupted)}];
        }
        for(CALayer *child in layer.sublayers)if(queue.count<320)[queue addObject:child];
    }
    return result;
}

static void MFDiagnosticRecord(NSString *reason, NSDictionary *details, AVCaptureSession *capture) {
    CFAbsoluteTime capturedAt=CFAbsoluteTimeGetCurrent();
    // Read AV state at the caller boundary; UIKit is read only on main.
    NSDictionary *camera=MFDiagnosticCapture(capture);
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            NSUInteger sequence=++MFDiagnosticSequence;
            NSString *bundle=NSBundle.mainBundle.bundleIdentifier ?: @"";
            MFDiagnosticJSON(@"event",sequence,@{@"reason":reason,@"bundle":bundle,
                @"pid":@(NSProcessInfo.processInfo.processIdentifier),@"capturedAt":@(capturedAt),
                @"sinceLoad":@(capturedAt-MFDiagnosticStart),@"appState":@(UIApplication.sharedApplication.applicationState),
                @"details":details ?: @{}});
            if(camera.count)MFDiagnosticJSON(@"capture",sequence,camera);
            NSString *sceneID=@"";NSUInteger windowCount=0;
            for(UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if(![scene isKindOfClass:UIWindowScene.class])continue;
                UIWindowScene *ws=(id)scene;
                id native=MFContentLayoutObject(ws,@"_scene");
                id identifier=MFContentLayoutObject(native,@"identifier");
                NSString *sid=[identifier isKindOfClass:NSString.class]?identifier:@"";
                if(sceneID.length==0||scene.activationState==UISceneActivationStateForegroundActive)sceneID=sid;
                for(UIWindow *window in ws.windows) {
                    if(window.hidden||window.alpha<=0||!window.rootViewController||windowCount>=3)continue;
                    UIViewController *vc=window.rootViewController;
                    for(NSUInteger depth=0;vc.presentedViewController&&depth<8;depth++)vc=vc.presentedViewController;
                    MFDiagnosticJSON(@"window",sequence,@{@"scene":sid,@"activation":@(scene.activationState),
                        @"orientation":@(ws.interfaceOrientation),@"window":MFDiagnosticToken(window),
                        @"bounds":NSStringFromCGRect(window.bounds),@"key":@(window.keyWindow),
                        @"rootClass":NSStringFromClass(window.rootViewController.class),@"presentedClass":NSStringFromClass(vc.class)});
                    if([reason hasPrefix:@"capture-"])for(NSDictionary *preview in MFDiagnosticPreviewLayers(window))MFDiagnosticJSON(@"preview",sequence,preview);
                    windowCount++;
                }
            }
            [MFSceneStateBridge publishDiagnosticPulse:@{@"bundleIdentifier":bundle,@"sourcePID":@(NSProcessInfo.processInfo.processIdentifier),
                @"sceneIdentifier":sceneID,@"sequence":@(sequence),@"reason":reason,@"capturedAt":[NSDate date]}];
        } @catch(__unused NSException *e) {NSLog(@"[MeiFlow] app-lifecycle-diagnostic reason=read-failed");}
    });
}

static void (*MFOriginalCaptureStart)(id,SEL);
static void (*MFOriginalCaptureStop)(id,SEL);
static void MFCaptureStart(AVCaptureSession *session,SEL selector) {
    MFDiagnosticRecord(@"capture-start-request",nil,session);
    CFAbsoluteTime start=CFAbsoluteTimeGetCurrent();
    MFOriginalCaptureStart(session,selector);
    MFDiagnosticRecord(@"capture-start-return",@{@"duration":@(CFAbsoluteTimeGetCurrent()-start)},session);
    __weak AVCaptureSession *weakSession=session;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.35*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        AVCaptureSession *current=weakSession;
        if(current)MFDiagnosticRecord(@"capture-settled",nil,current);
    });
}
static void MFCaptureStop(AVCaptureSession *session,SEL selector) {
    MFOriginalCaptureStop(session,selector);
    MFDiagnosticRecord(@"capture-stop-return",nil,session);
}
static void (*MFOriginalOpenURL)(id,SEL,NSURL *,NSDictionary *,void (^)(BOOL));
static BOOL (*MFOriginalLegacyOpenURL)(id,SEL,NSURL *);
static NSDictionary *MFDiagnosticURL(NSURL *URL,NSDictionary *options,NSString *request) {
    // Scheme only: never log the URL, host, path, query, OAuth code or options values.
    NSString *scheme=[URL isKindOfClass:NSURL.class]?URL.scheme.lowercaseString:@"";
    if(scheme.length>96)scheme=@"oversize";
    return @{@"request":request,@"scheme":scheme ?: @"",@"optionCount":@(options.count),
        @"universalLinksOnly":[options[UIApplicationOpenURLOptionUniversalLinksOnly] isKindOfClass:NSNumber.class]?@([options[UIApplicationOpenURLOptionUniversalLinksOnly] boolValue]):@NO};
}
static void MFOpenURL(UIApplication *app,SEL selector,NSURL *URL,NSDictionary *options,void (^completion)(BOOL)) {
    NSString *request=NSUUID.UUID.UUIDString;
    MFDiagnosticRecord(@"url-request",MFDiagnosticURL(URL,options,request),nil);
    MFOriginalOpenURL(app,selector,URL,options,^(BOOL success){
        MFDiagnosticRecord(@"url-completion",@{@"request":request,@"success":@(success)},nil);
        if(completion)completion(success);
    });
}
static BOOL MFLegacyOpenURL(UIApplication *app,SEL selector,NSURL *URL) {
    NSString *request=NSUUID.UUID.UUIDString;
    MFDiagnosticRecord(@"url-request",MFDiagnosticURL(URL,nil,request),nil);
    BOOL result=MFOriginalLegacyOpenURL(app,selector,URL);
    MFDiagnosticRecord(@"url-completion",@{@"request":request,@"success":@(result)},nil);
    return result;
}

static BOOL MFDiagnosticInstall(Class cls,SEL selector,IMP replacement,IMP *original,const char *returnType,NSUInteger arguments) {
    Method method=class_getInstanceMethod(cls,selector);if(!method)return NO;
    NSMethodSignature *signature=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    BOOL valid=signature.numberOfArguments==arguments && strcmp(signature.methodReturnType,returnType)==0;
    for(NSUInteger i=2;valid&&i<arguments;i++)valid=[signature getArgumentTypeAtIndex:i][0]=='@';
    if(!valid)return NO;
    *original=method_setImplementation(method,replacement);
    return *original!=NULL;
}
@implementation MFAppLifecycleDiagnostics
+ (void)start {
    static dispatch_once_t once;
    dispatch_once(&once,^{
        MFDiagnosticStart=CFAbsoluteTimeGetCurrent();MFDiagnosticObservers=[NSMutableArray new];
        MFVerboseLog(@"[MeiFlow] app-lifecycle-diagnostic-identity %@",MFMeiFlowCandidateIdentity());
        BOOL cameraStart=MFDiagnosticInstall(AVCaptureSession.class,@selector(startRunning),(IMP)MFCaptureStart,(IMP *)&MFOriginalCaptureStart,"v",2);
        BOOL cameraStop=MFDiagnosticInstall(AVCaptureSession.class,@selector(stopRunning),(IMP)MFCaptureStop,(IMP *)&MFOriginalCaptureStop,"v",2);
        BOOL url=MFDiagnosticInstall(UIApplication.class,@selector(openURL:options:completionHandler:),(IMP)MFOpenURL,(IMP *)&MFOriginalOpenURL,"v",5);
        BOOL legacy=MFDiagnosticInstall(UIApplication.class,NSSelectorFromString(@"openURL:"),(IMP)MFLegacyOpenURL,(IMP *)&MFOriginalLegacyOpenURL,@encode(BOOL),3);
        MFDiagnosticRecord(@"client-start",@{@"cameraStartHook":@(cameraStart),@"cameraStopHook":@(cameraStop),@"urlHook":@(url),@"legacyURLHook":@(legacy)},nil);
        NSDictionary *events=@{UIApplicationDidFinishLaunchingNotification:@"app-launched",UIApplicationDidBecomeActiveNotification:@"app-active",
            UIApplicationWillResignActiveNotification:@"app-inactive",UIApplicationDidEnterBackgroundNotification:@"app-background",
            UISceneDidActivateNotification:@"scene-active",UISceneWillDeactivateNotification:@"scene-inactive",UIWindowDidBecomeKeyNotification:@"window-key",
            AVCaptureSessionDidStartRunningNotification:@"capture-running",AVCaptureSessionDidStopRunningNotification:@"capture-stopped",
            AVCaptureSessionWasInterruptedNotification:@"capture-interrupted",AVCaptureSessionInterruptionEndedNotification:@"capture-resumed",
            AVCaptureSessionRuntimeErrorNotification:@"capture-error"};
        for(NSString *name in events) {
            id token=[NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *note){
                AVCaptureSession *capture=[note.object isKindOfClass:AVCaptureSession.class]?note.object:nil;
                NSError *error=note.userInfo[AVCaptureSessionErrorKey];
                NSNumber *interruption=note.userInfo[AVCaptureSessionInterruptionReasonKey];
                NSDictionary *detail=@{@"interruptionReason":[interruption isKindOfClass:NSNumber.class]?interruption:@0,
                    @"errorDomain":[error isKindOfClass:NSError.class]?error.domain:@"",@"errorCode":[error isKindOfClass:NSError.class]?@(error.code):@0};
                MFDiagnosticRecord(events[name],detail,capture);
            }];
            [MFDiagnosticObservers addObject:token];
        }
    });
}
@end
