#import <Foundation/Foundation.h>
#import "MFPrivateABI.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <substrate.h>
#import "MFCameraAccessState.h"
#import "MFRuntimeSupport.h"
#import "MFCandidateIdentity.h"
#import <stdatomic.h>
#import "Diagnostics/MFDiagnosticIdentityReporter.h"
static atomic_int MFCameraWarmOutcome;

static id MFCameraIdentityGetter(id object,NSString *name) {
    Method m=class_getInstanceMethod([object class],NSSelectorFromString(name));
    if(!m||method_getNumberOfArguments(m)!=2)return nil;
    NSMethodSignature *s=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)];
    if(s.methodReturnType[0]!='@')return nil;
    @try {id(*get)(id,SEL)=(void*)objc_msgSend;return get(object,NSSelectorFromString(name));} @catch(__unused NSException *e){return nil;}
}
static BOOL MFCameraClientAllowed(id client) {
    // Every App that uses the camera passes through here. While SpringBoard's
    // scope grants nobody (no small window), answer without the request.
    if(![MFCameraAccessState scopeMayGrant])return NO;
    NSMutableArray *ids=[NSMutableArray new];
    for(NSString *name in @[@"applicationID",@"extensionRootHostApplicationID",@"applicationIDToInheritAppStateFrom"]) {
        id v=MFCameraIdentityGetter(client,name);if([v isKindOfClass:NSString.class]&&[v length]>0)[ids addObject:v];
    }
    id conference=MFCameraIdentityGetter(client,@"avconferenceClientApplicationIDs");
    if([conference isKindOfClass:NSArray.class]&&[conference count]<=16)
        for(id v in conference)if([v isKindOfClass:NSString.class]&&[v length]>0)[ids addObject:v];
    // The live reply comes from SpringBoard's main run loop with a 0.1 s + 0.1 s
    // budget. A missing reply is usually a main-thread stall there, not a
    // revocation: a revocation changes the hint generation (or zeroes it, which
    // the shortcut above already took). So the last live reply keeps answering
    // while the hint still names its generation and the publisher still exists;
    // SpringBoard's own publication (new generation, or 0) ends that at once.
    static NSDictionary *lastLiveReply;
    NSDictionary *state=[MFCameraAccessState readState];
    BOOL alive=[MFCameraAccessState ownerIsAlive:state];
    NSString *route=@"live";
    @synchronized(MFCameraAccessState.class) {
        if(state){lastLiveReply=state;}
        else {
            NSDictionary *cached=lastLiveReply;uint64_t hint=0;
            if(cached&&[MFCameraAccessState scopeHintState:&hint]&&hint!=0&&
               [cached[@"generation"] isKindOfClass:NSNumber.class]&&
               [cached[@"generation"] unsignedLongLongValue]==hint&&
               [MFCameraAccessState ownerProcessExists:cached]){state=cached;alive=YES;route=@"cached";}
            else route=@"no-reply";
        }
    }
    BOOL allowed=MFCameraAccessStateAllows(state,ids,NSDate.date,alive);
    static NSMutableSet *logged;
    @synchronized(MFCameraAccessState.class) {
        if(!logged)logged=[NSMutableSet new];
        // The scope generation restarts with every SpringBoard; its pid keeps a
        // repeated generation from silencing this process-lifetime log (447).
        NSString *key=[NSString stringWithFormat:@"%@:%@:%@:%d:%d:%@:%@",NSStringFromClass([client class]),state[@"ownerPID"],state[@"generation"],alive,allowed,route,ids];
        if(![logged containsObject:key]) {
            if(logged.count>=64)[logged removeAllObjects];[logged addObject:key];
            NSLog(@"[MeiFlow] camera-access-check client=%@ identities=%@ generation=%@ ownerAlive=%d allowed=%d statePresent=%d route=%@",NSStringFromClass([client class]),ids,state[@"generation"],alive,allowed,state!=nil,route);
        }
    }
    return allowed;
}
static BOOL (*MFSessionOriginal)(id,SEL);
static BOOL (*MFApplicationOriginal)(id,SEL);
static BOOL MFSessionAccess(id self,SEL cmd){return MFCameraClientAllowed(self)?YES:MFSessionOriginal(self,cmd);}
static BOOL MFApplicationAccess(id self,SEL cmd){return MFCameraClientAllowed(self)?YES:MFApplicationOriginal(self,cmd);}
static void MFCameraInstall(void) {
    NSArray *names=@[@"FigCaptureClientSessionMonitorClient",@"FigCaptureClientApplicationStateMonitorClient"];
    for(NSUInteger i=0;i<names.count;i++) {
        Class cls=NSClassFromString(names[i]);SEL sel=NSSelectorFromString(@"hasBackgroundCameraAccess");Method m=class_getInstanceMethod(cls,sel);
        NSMethodSignature *sig=m?[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)]:nil;
        BOOL valid=sig&&sig.numberOfArguments==2&&(strcmp(sig.methodReturnType,"B")==0||strcmp(sig.methodReturnType,"c")==0);
        if(valid)MFPrivateABIInstallHook(@"camera-daemon", cls,sel,i?(IMP)MFApplicationAccess:(IMP)MFSessionAccess,i?(IMP*)&MFApplicationOriginal:(IMP*)&MFSessionOriginal);
        NSLog(@"[MeiFlow] camera-access-hook class=%@ valid=%d types=%s",names[i],valid,m?method_getTypeEncoding(m):"");
    }
}
__attribute__((constructor)) static void MFCameraModuleStart(void) {
    @autoreleasepool {
        if([NSProcessInfo.processInfo.processName isEqual:@"mediaserverd"]&&MFMeiFlowCurrentOperatingSystemIsSupported()) {
            [NSNotificationCenter.defaultCenter addObserverForName:MFDiagnosticCaptureDidStartNotification object:nil queue:nil usingBlock:^(__unused NSNotification *note) {
                for (NSString *name in @[@"FigCaptureClientSessionMonitorClient", @"FigCaptureClientApplicationStateMonitorClient"]) {
                    Class cls = NSClassFromString(name);
                    Method method = class_getInstanceMethod(cls, NSSelectorFromString(@"hasBackgroundCameraAccess"));
                    IMP current = method ? method_getImplementation(method) : NULL;
                    IMP expected = [name isEqual:@"FigCaptureClientSessionMonitorClient"] ? (IMP)MFSessionAccess : (IMP)MFApplicationAccess;
                    NSLog(@"[MeiFlow] camera-hook-capture-snapshot class=%@ exists=%d method=%d currentIsMeiFlow=%d types=%s",name,cls!=Nil,method!=NULL,current==expected,method ? method_getTypeEncoding(method) : "");
                }
            }];
            NSLog(@"[MeiFlow] camera-module-identity %@",MFMeiFlowCandidateIdentity());
            MFCameraInstall();
            NSLog(@"[MeiFlow] camera-transport-stage queued");
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
                NSLog(@"[MeiFlow] camera-transport-stage warm-start");
                NSDictionary *state=[MFCameraAccessState readState];
                BOOL alive=[MFCameraAccessState ownerIsAlive:state];
                atomic_store(&MFCameraWarmOutcome,state?(alive?2:1):-1);
                NSLog(@"[MeiFlow] camera-transport-ready state=%d ownerAlive=%d",state!=nil,alive);
            });
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(2*NSEC_PER_SEC)),dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
                NSLog(@"[MeiFlow] camera-transport-stage delayed-outcome=%d",atomic_load(&MFCameraWarmOutcome));
            });
        }
    }
}
