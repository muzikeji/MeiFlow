#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "MFSmallWindowCoordinator.h"
#import "MFSceneSurfaceHandoffRegistry.h"
#import "MFSceneSurfaceHandoff.h"
#include <assert.h>
#include "SmallWindow/Core/MFSmallWindowState.c"

// UIKit and native leases are the controlled boundary; Coordinator and the
// complete rendezvous registry below are the actual production classes.
@implementation UIView
- (void)removeFromSuperview { self.window = nil; }
@end
@implementation MFSceneSurfaceHandoff
- (instancetype)initWithTransitionIdentifier:(NSString *)i presentationLease:(MFScenePresentationLease *)p executionLease:(MFSceneExecutionLease *)e {
    (void)i;(void)p;(void)e;return [super init];
}
@end
@interface TestHandoff : MFSceneSurfaceHandoff
@property id scene;
@property BOOL didClaim, didClose;
@end
@implementation TestHandoff
- (id)presentationLease { return self; }
- (BOOL)isClaimed { return self.didClaim; }
- (BOOL)isClosed { return self.didClose; }
- (BOOL)claimForScene:(id)scene { if (self.didClaim || self.didClose || scene != self.scene) return NO; self.didClaim=YES; return YES; }
- (void)closeWithReason:(NSString *)reason completion:(void (^)(NSError *))completion {
    (void)reason; self.didClose=YES; if (completion) completion(nil);
}
@end
@interface Session : NSObject <MFHostedSceneSession>
@property (nonatomic, strong) UIView *hostView;
@property (nonatomic, copy) NSString *bundleIdentifier,*sessionIdentifier;
@property (nonatomic, assign) MFHostedSceneSessionPhase phase;
@end
@implementation Session
- (void)closeWithCompletion:(MFHostedSceneSessionCloseCompletion)c { if(c)c(nil); }
@end
static id WindowOwner;
static NSMutableArray *Trace;
@interface Shell : NSObject <MFSmallWindowPresenting>
@property BOOL accepts;
@end
@implementation Shell
- (BOOL)stagePreparedHostView:(UIView *)view forRequest:(MFSmallWindowRequest *)request error:(NSError **)error {
    (void)request;(void)error;[Trace addObject:@"mount"];
    if (!self.accepts) return NO;
    view.window=(id)WindowOwner;return YES;
}
- (BOOL)attachHostView:(UIView *)view forRequest:(MFSmallWindowRequest *)r error:(NSError **)e {
    (void)r;(void)e;[Trace addObject:@"legacy-attach"];view.window=(id)WindowOwner;return YES;
}
- (void)detachHostViewForRequest:(MFSmallWindowRequest *)r { (void)r;[Trace addObject:@"detach"]; }
@end
@interface Provider : NSObject <MFSceneSessionProviding>
@property(copy) MFSceneStartupPresentationHandler preparedPresentationHandler;
@property MFSceneSurfaceHandoffRegistry *registry;
@property id scene,presenter;
@property Session *session;
@property BOOL legacy;
@property BOOL delayed;
@property NSUInteger activationCount;
@end
@implementation Provider
- (void)prepareSessionForRequest:(MFSmallWindowRequest *)request completion:(MFSceneSessionPreparationCompletion)c {
    (void)request;
    MFSceneSurfacePresentationPreparation prepare=nil;
    if (!self.legacy) prepare=^BOOL(id p,UIView *v) { assert(p==self.presenter);return self.preparedPresentationHandler(v); };
    [self.registry claimHandoffForScene:self.scene timeout:.1 preparePresentation:prepare
        completion:^(MFSceneSurfaceHandoff *h,NSError *e){ [Trace addObject:e?@"failure":@"delivered"];c(h?self.session:nil,e); }];
}
- (void)activate {
    if (![self.registry preparePresentationForScene:self.scene presenter:self.presenter view:self.session.hostView]) return;
    [Trace addObject:@"activate"];self.activationCount++;
    if (self.delayed) {
        [Trace addObject:@"activate-returned"];
        [self.registry finishPreparedActivationForScene:self.scene presenter:self.presenter succeeded:YES];
        TestHandoff *later=[[TestHandoff alloc]initWithTransitionIdentifier:@"late" presentationLease:(id)self.scene executionLease:(id)self.scene];later.scene=self.scene;
        assert([self.registry publishHandoff:later]);
        assert(![Trace containsObject:@"delivered"]);
        return;
    }
    TestHandoff *handoff=[[TestHandoff alloc]initWithTransitionIdentifier:@"test" presentationLease:(id)self.scene executionLease:(id)self.scene];handoff.scene=self.scene;
    assert([self.registry publishHandoff:handoff]);
    if (!self.legacy) {
        assert(![Trace containsObject:@"delivered"] && "never deliver from the native setter stack");
        TestHandoff *duplicate=[[TestHandoff alloc]initWithTransitionIdentifier:@"duplicate" presentationLease:(id)self.scene executionLease:(id)self.scene];duplicate.scene=self.scene;
        assert(![self.registry publishHandoff:duplicate] && "do not overwrite a staged claimed handoff");
    }
    [Trace addObject:@"activate-returned"];
    [self.registry finishPreparedActivationForScene:self.scene presenter:self.presenter succeeded:YES];
}
@end
static void Drain(void) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.15]]; }
int main(void) {@autoreleasepool {
    WindowOwner=[NSObject new];
    for(NSString *mode in @[@"prepared",@"legacy",@"rejected",@"stale",@"timeout",@"delayed",@"fast-fail",@"mounted-not-fast-failed"]) {
        Trace=[NSMutableArray new];
        Provider *p=[Provider new];p.registry=[MFSceneSurfaceHandoffRegistry new];p.scene=[NSObject new];p.presenter=[NSObject new];
        p.session=[Session new];p.session.hostView=[UIView new];p.session.bundleIdentifier=@"app";p.legacy=[mode isEqual:@"legacy"];
        p.delayed=[mode isEqual:@"delayed"];
        Shell *shell=[Shell new];shell.accepts=![mode isEqual:@"rejected"];
        MFSmallWindowCoordinator *coordinator=[[MFSmallWindowCoordinator alloc]initWithSessionProvider:p presenter:shell];
        MFSmallWindowRequest *r=[[MFSmallWindowRequest alloc]initWithRequestIdentifier:NSUUID.UUID.UUIDString bundleIdentifier:@"app" conversationIdentifier:nil source:MFSmallWindowRequestSourceEdgeGesture createdAt:NSDate.date];
        __block NSUInteger completions=0;__block BOOL failed=NO;
        [coordinator openRequest:r completion:^(UIView *v,NSError *e){completions++;failed=e!=nil;if(!e)assert(v==p.session.hostView);[Trace addObject:@"open-completed"];}];
        assert(coordinator.state==MFSmallWindowStateOpening);
        if ([mode isEqual:@"stale"]) [coordinator setValue:@99 forKey:@"operationGeneration"];
        if ([mode isEqual:@"fast-fail"]) {
            // 355: an unverifiable exact source ends the claim at once.
            assert([p.registry failPendingClaimForScene:p.scene reason:@"test"]);
            // Well inside the 0.1 s waiter timeout: the failure is not the timeout.
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
            assert(completions==1 && failed && p.activationCount==0);
            assert(![p.registry failPendingClaimForScene:p.scene reason:@"test"]);
        } else if ([mode isEqual:@"mounted-not-fast-failed"]) {
            // A claim whose receiver is already mounted belongs to activation.
            assert([p.registry preparePresentationForScene:p.scene presenter:p.presenter view:p.session.hostView]);
            assert(![p.registry failPendingClaimForScene:p.scene reason:@"test"]);
            assert(completions==0);
        } else if (![mode isEqual:@"timeout"]) [p activate];
        if ([mode isEqual:@"prepared"]) {
            assert(completions==1 && coordinator.activeSession==p.session);
            assert(([Trace isEqual:@[@"mount",@"activate",@"activate-returned",@"delivered",@"open-completed"]]));
        }
        if ([mode isEqual:@"legacy"]) assert(completions==0);
        Drain();
        if ([mode isEqual:@"stale"]) assert(completions==0 && p.activationCount==0);
        else assert(completions==1);
        if ([mode isEqual:@"rejected"]||[mode isEqual:@"timeout"]||[mode isEqual:@"fast-fail"]||
            [mode isEqual:@"mounted-not-fast-failed"]) assert(failed&&p.activationCount==0);
        printf("PASS prepared receiver: %s\n",mode.UTF8String);
    }
}return 0;}
