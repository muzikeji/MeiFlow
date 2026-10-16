#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#include <assert.h>
#import "SmallWindow/Scene/MFSceneOrientationSystemObserver.m"

void MSHookMessageEx(Class cls, SEL selector, IMP replacement, IMP *original) {
    *original = method_setImplementation(class_getInstanceMethod(cls, selector), replacement);
}
UIWindowScene *MFMainSpringBoardWindowScene(void) { return nil; }

@interface TestOrientationSettings : NSObject
@property unsigned long long supportedInterfaceOrientations;
@property long long preferredInterfaceOrientation;
@property long long interfaceOrientation;
@property double angleFromHostReferenceUprightDirection;
@property unsigned long long hostReferenceAngleMode;
@end
@implementation TestOrientationSettings @end
@interface TestOrientationScene : NSObject
@property(strong) TestOrientationSettings *clientSettings;
@property(strong) TestOrientationSettings *settings;
@property(copy) NSString *identifier;
@end
@implementation TestOrientationScene @end
@interface TestOrientationPolicy : NSObject
@property long long resolutionPolicy;
@property(copy) NSString *associatedParticipantUniqueIdentifier;
@property(copy) NSString *associatedParticipantRole;
@property BOOL forceResolution;
@end
@implementation TestOrientationPolicy @end
@interface TestOrientationParticipant : NSObject
@property(copy) NSString *uniqueIdentifier;
@property(copy) NSString *role;
@property(strong) TestOrientationPolicy *orientationResolutionPolicyInfo;
@end
@implementation TestOrientationParticipant @end
@interface SBTraitsSceneParticipantDelegate : NSObject
@property(strong) TestOrientationScene *scene;
@property(strong) TestOrientationParticipant *participant;
@property NSUInteger originalCalls;
@property(strong) id lastScene;
@property(strong) id lastDiff;
@property(strong) id lastOld;
@property(strong) id lastContext;
- (void)scene:(id)scene didUpdateClientSettingsWithDiff:(id)diff oldClientSettings:(id)old transitionContext:(id)context;
- (void)actuateOrientationSettingsWithContext:(id)context;
@end
@implementation SBTraitsSceneParticipantDelegate
- (void)scene:(id)scene didUpdateClientSettingsWithDiff:(id)diff oldClientSettings:(id)old transitionContext:(id)context {
    self.originalCalls++; self.lastScene=scene; self.lastDiff=diff; self.lastOld=old; self.lastContext=context;
}
- (void)actuateOrientationSettingsWithContext:(id)context {
    self.originalCalls++; self.lastContext=context;
}
@end
@interface SBTraitsSceneOrientationRequestAssistant : NSObject
@property(strong) id traitsDelegate;
@property unsigned long long receivedMask;
@property NSUInteger originalCalls;
@property(strong) id replacementScene;
- (void)_startSceneOrientationRequestWithDesiredOrientations:(unsigned long long)mask error:(out id *)error;
@end
@implementation SBTraitsSceneOrientationRequestAssistant
- (void)_startSceneOrientationRequestWithDesiredOrientations:(unsigned long long)mask error:(out id *)error {
    self.receivedMask=mask; self.originalCalls++;
    if(self.replacementScene)[self.traitsDelegate setScene:self.replacementScene];
    if(error)*error=[NSError errorWithDomain:@"test-native-rejection" code:7 userInfo:nil];
}
@end
@interface BadOrientationGetter : NSObject
- (double)supportedInterfaceOrientations;
- (id)scene;
@end
@implementation BadOrientationGetter
- (double)supportedInterfaceOrientations { return 24.5; }
- (id)scene { [NSException raise:@"TestGetterFailure" format:@"read failed"];return nil; }
@end

int main(void) {
    @autoreleasepool {
        TestOrientationScene *scene=[TestOrientationScene new];
        scene.identifier=@"sceneID:test-one";
        scene.clientSettings=[TestOrientationSettings new];
        scene.settings=[TestOrientationSettings new];
        scene.clientSettings.supportedInterfaceOrientations=24;
        scene.clientSettings.preferredInterfaceOrientation=4;
        scene.settings.interfaceOrientation=4;
        scene.settings.angleFromHostReferenceUprightDirection=-90;
        scene.settings.hostReferenceAngleMode=1;
        SBTraitsSceneParticipantDelegate *delegate=[SBTraitsSceneParticipantDelegate new];delegate.scene=scene;
        delegate.participant=[TestOrientationParticipant new];
        delegate.participant.uniqueIdentifier=@"participant-A";
        delegate.participant.role=@"shared-role";
        TestOrientationPolicy *policy=[TestOrientationPolicy new];
        policy.resolutionPolicy=7;policy.associatedParticipantUniqueIdentifier=@"participant-B";policy.forceResolution=YES;
        delegate.participant.orientationResolutionPolicyInfo=policy;
        NSDictionary *facts=MFSystemOrientationFacts(delegate,scene,nil);
        assert([facts[@"clientMask"] unsignedLongLongValue]==24);
        assert([facts[@"clientPreferred"] longLongValue]==4);
        assert([facts[@"sceneOrientation"] longLongValue]==4);
        assert([facts[@"hostAngle"] doubleValue]==-90);
        assert([facts[@"hostAngleMode"] isEqual:@1]);
        assert([facts[@"participantID"] isEqual:@"participant-A"]);
        assert([facts[@"resolutionPolicy"] isEqual:@7]);
        assert([facts[@"associatedParticipantID"] isEqual:@"participant-B"]);
        assert([facts[@"forceResolution"] isEqual:@YES]);
        assert(facts[@"associatedParticipantRole"]==NSNull.null);
        assert(facts[@"participantOrientation"]==NSNull.null);
        assert(facts[@"mainOrientation"]==NSNull.null);
        assert(MFSystemOrientationFacts(delegate,[TestOrientationScene new],nil)==nil);
        assert(MFSystemOrientationRead([BadOrientationGetter new],@"scene",'@')==nil);
        assert(MFSystemOrientationRead([BadOrientationGetter new],@"supportedInterfaceOrientations",'Q')==nil);
        assert(!MFSystemOrientationHookABI(class_getInstanceMethod(BadOrientationGetter.class,@selector(scene)), ""));
        scene.settings.angleFromHostReferenceUprightDirection=NAN;
        scene.clientSettings.supportedInterfaceOrientations=0;
        facts=MFSystemOrientationFacts(delegate,scene,nil);
        assert(facts[@"hostAngle"]==NSNull.null);
        assert([facts[@"clientMask"] isEqual:@0]); // A real zero is not a failed getter.
        scene.settings.angleFromHostReferenceUprightDirection=-90;
        scene.clientSettings.supportedInterfaceOrientations=24;

        MFSceneOrientationSystemObserverStart();
        MFSceneOrientationSystemObserverStart(); // Idempotent, no nested hook.
        NSObject *diff=[NSObject new],*old=[NSObject new],*context=[NSObject new];
        // Without verbose diagnostics the native call passes and nothing is read (428).
        assert(!MFVerboseLoggingEnabled());
        [delegate scene:scene didUpdateClientSettingsWithDiff:diff oldClientSettings:old transitionContext:context];
        assert(delegate.originalCalls==1 && delegate.lastScene==scene);
        assert([MFSceneOrientationSystemObserverDiagnosticSnapshot()[@"emitted"] unsignedIntegerValue]==0);
        delegate.originalCalls=0;
        MFVerboseLoggingCachedValue=YES; // This translation unit's cached switch, not the real preference.
        [delegate scene:scene didUpdateClientSettingsWithDiff:diff oldClientSettings:old transitionContext:context];
        assert(delegate.originalCalls==1 && delegate.lastScene==scene && delegate.lastDiff==diff && delegate.lastOld==old && delegate.lastContext==context);
        NSUInteger first=[MFSceneOrientationSystemObserverDiagnosticSnapshot()[@"emitted"] unsignedIntegerValue];
        assert(first==1);
        [delegate scene:scene didUpdateClientSettingsWithDiff:diff oldClientSettings:old transitionContext:context];
        assert(delegate.originalCalls==2);
        assert([MFSceneOrientationSystemObserverDiagnosticSnapshot()[@"emitted"] unsignedIntegerValue]==first);
        [delegate scene:[TestOrientationScene new] didUpdateClientSettingsWithDiff:diff oldClientSettings:old transitionContext:context];
        assert(delegate.originalCalls==3);
        assert([MFSceneOrientationSystemObserverDiagnosticSnapshot()[@"emitted"] unsignedIntegerValue]==first);

        scene.clientSettings.supportedInterfaceOrientations=2;
        [delegate actuateOrientationSettingsWithContext:context];
        assert(delegate.originalCalls==4 && delegate.lastContext==context);
        assert([MFSceneOrientationSystemObserverDiagnosticSnapshot()[@"emitted"] unsignedIntegerValue]==first+1);
        // Requests remain requests: observe exact mask without rewriting the
        // error pointer, swallowing the native rejection, or rotating settings.
        SBTraitsSceneOrientationRequestAssistant *assistant=[SBTraitsSceneOrientationRequestAssistant new];assistant.traitsDelegate=delegate;
        NSError *error=nil;
        [assistant _startSceneOrientationRequestWithDesiredOrientations:16 error:&error];
        assert(assistant.originalCalls==1 && assistant.receivedMask==16);
        assert(error.code==7 && [error.domain isEqualToString:@"test-native-rejection"]);
        assert(scene.settings.interfaceOrientation==4 && scene.clientSettings.supportedInterfaceOrientations==2);
        TestOrientationScene *other=[TestOrientationScene new];
        other.identifier=@"sceneID:test-two";other.clientSettings=[TestOrientationSettings new];other.settings=[TestOrientationSettings new];
        other.clientSettings.supportedInterfaceOrientations=24;other.settings.interfaceOrientation=3;
        SBTraitsSceneParticipantDelegate *otherDelegate=[SBTraitsSceneParticipantDelegate new];otherDelegate.scene=other;
        [otherDelegate actuateOrientationSettingsWithContext:context];
        NSUInteger both=[MFSceneOrientationSystemObserverDiagnosticSnapshot()[@"emitted"] unsignedIntegerValue];
        [delegate actuateOrientationSettingsWithContext:context];
        assert([MFSceneOrientationSystemObserverDiagnosticSnapshot()[@"emitted"] unsignedIntegerValue]==both);
        assert([MFSceneOrientationSystemObserverDiagnosticSnapshot()[@"trackedDelegates"] unsignedIntegerValue]==2);
        assistant.replacementScene=other;
        [assistant _startSceneOrientationRequestWithDesiredOrientations:2 error:NULL];
        assert(assistant.originalCalls==2 && assistant.receivedMask==2);
        assert([MFSceneOrientationSystemObserverDiagnosticSnapshot()[@"emitted"] unsignedIntegerValue]==both);
        delegate.scene=scene;
        policy.associatedParticipantUniqueIdentifier=@"participant-C";
        [delegate actuateOrientationSettingsWithContext:context];
        assert([MFSceneOrientationSystemObserverDiagnosticSnapshot()[@"emitted"] unsignedIntegerValue]==both+1);
        facts=MFSystemOrientationFacts(delegate,scene,nil);
        assert([facts[@"associatedParticipantID"] isEqual:@"participant-C"]);
        assert([facts[@"role"] isEqual:@"shared-role"]); // Role alone cannot identify its relationship.
        // Log throttling must never suppress an original system call.
        for(NSUInteger i=0;i<200;i++)[delegate actuateOrientationSettingsWithContext:context];
        assert(delegate.originalCalls==206);
        assert([MFSceneOrientationSystemObserverDiagnosticSnapshot()[@"emitted"] unsignedIntegerValue]<=120);
        puts("MFSceneOrientationSystemObserverTests passed (exact identity, masks, read failures, original forwarding, error preservation, bounded observations)");
    }
    return 0;
}
