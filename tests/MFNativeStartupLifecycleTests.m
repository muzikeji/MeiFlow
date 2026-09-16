#import <UIKit/UIKit.h>
#import "MFSmallWindowCoordinator.h"
#include "SmallWindow/Core/MFSmallWindowState.c"
#include <assert.h>

@implementation UIView
- (void)removeFromSuperview {}
@end
@interface StartupProvider : NSObject <MFSceneSessionProviding>
@property(copy) MFSceneStartupPresentationHandler startupPresentationHandler;
@property(copy) MFSceneSessionPreparationCompletion completion;
@end
@implementation StartupProvider
- (void)prepareSessionForRequest:(MFSmallWindowRequest *)request completion:(MFSceneSessionPreparationCompletion)completion {
    (void)request; self.completion=completion;
}
- (void)cancelPreparationWithCompletion:(MFHostedSceneSessionCloseCompletion)completion {completion(nil);}
@end
@interface StartupShell : NSObject <MFSmallWindowPresenting>
@property NSUInteger staged,attached,detached;
@end
@implementation StartupShell
- (BOOL)stageNativeStartupView:(UIView *)view forRequest:(MFSmallWindowRequest *)request error:(NSError **)error {
    (void)view;(void)request;(void)error;self.staged++;return YES;
}
- (BOOL)attachHostView:(UIView *)view forRequest:(MFSmallWindowRequest *)request error:(NSError **)error {
    (void)view;(void)request;(void)error;self.attached++;return YES;
}
- (void)detachHostViewForRequest:(MFSmallWindowRequest *)request {(void)request;self.detached++;}
@end
@interface StartupSession : NSObject <MFHostedSceneSession>
@property(nonatomic,copy) NSString *sessionIdentifier,*bundleIdentifier;
@property(nonatomic) MFHostedSceneSessionPhase phase;
@property(nonatomic,strong) UIView *hostView;
@end
@implementation StartupSession
- (void)closeWithCompletion:(MFHostedSceneSessionCloseCompletion)completion {completion(nil);}
@end
static void drain(void) {
    NSDate *end=[NSDate dateWithTimeIntervalSinceNow:0.03];
    while ([end timeIntervalSinceNow]>0) [[NSRunLoop currentRunLoop] runUntilDate:end];
}
static MFSmallWindowRequest *request(void) {
    return [[MFSmallWindowRequest alloc] initWithRequestIdentifier:NSUUID.UUID.UUIDString bundleIdentifier:@"test.cold" conversationIdentifier:nil source:MFSmallWindowRequestSourceFloatingOrb createdAt:NSDate.date];
}
int main(void) {@autoreleasepool {
    for (int scenario=0;scenario<3;scenario++) {
        StartupProvider *provider=[StartupProvider new];StartupShell *shell=[StartupShell new];
        MFSmallWindowCoordinator *coordinator=[[MFSmallWindowCoordinator alloc] initWithSessionProvider:provider presenter:shell];
        __block NSUInteger callbacks=0;
        [coordinator openRequest:request() completion:^(UIView *view,NSError *error){
            callbacks++;if(scenario==0)assert(view!=nil&&error==nil);else assert(error!=nil);
        }];
        MFSceneStartupPresentationHandler stale=provider.startupPresentationHandler;
        assert(stale!=nil&&stale([UIView new]));
        assert(shell.staged==1&&shell.attached==0&&coordinator.activeSession==nil);
        assert(coordinator.state==MFSmallWindowStateOpening);
        if(scenario==0) {
            StartupSession *session=[StartupSession new];session.hostView=[UIView new];
            provider.completion(session,nil);drain();
            assert(shell.attached==1&&shell.detached==0&&callbacks==1);
            assert(!stale([UIView new]));
            [coordinator closeWithCompletion:nil];drain();assert(shell.detached==1);
        } else if(scenario==1) {
            provider.completion(nil,[NSError errorWithDomain:@"launch" code:1 userInfo:nil]);drain();
            assert(shell.detached==1&&callbacks==1&&!stale([UIView new]));
        } else {
            [coordinator closeWithCompletion:nil];drain();
            assert(shell.detached==1&&callbacks==1&&!stale([UIView new]));
            [coordinator openRequest:request() completion:^(UIView *v,NSError *e){(void)v;(void)e;}];
            assert(!stale([UIView new])); // previous generation cannot stage over a new request
            [coordinator closeWithCompletion:nil];drain();
        }
    }
    puts("PASS native startup visual staging: success, pre-session failure, cancellation, stale generation");
}return 0;}
