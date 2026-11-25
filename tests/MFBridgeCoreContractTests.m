#import <Foundation/Foundation.h>
#include <assert.h>
// The bridge core's contract on the real unit: the barrage tap-to-open request
// (bounded, eligibility-checked, stale-dropped, sent off the main thread), the
// keyboard dismissal command (shrink scope, exact bundle, every scene), and the
// foreground state publish that republishes only on a semantic change. These
// scenarios replace text pins on the core's source. The core is included; only
// the CFMessagePort primitives and the Darwin post are faked.
static NSMutableArray *sent;
static BOOL sentOffMain;
static NSUInteger posted;
static CFMessagePortRef testRemote(CFAllocatorRef allocator,CFStringRef name);
static SInt32 testSend(CFMessagePortRef port,SInt32 message,CFDataRef data,CFTimeInterval sendTimeout,CFTimeInterval recvTimeout,CFStringRef mode,CFDataRef *reply);
static void testPost(CFNotificationCenterRef center,CFStringRef name,const void *object,CFDictionaryRef info,Boolean immediately);
#define CFMessagePortCreateRemote testRemote
#define CFMessagePortSendRequest testSend
#define CFNotificationCenterPostNotification testPost
#import "Runtime/MFInterprocessBridgeCore.m"
#undef CFMessagePortCreateRemote
#undef CFMessagePortSendRequest
#undef CFNotificationCenterPostNotification
static CFMessagePortRef testRemote(CFAllocatorRef allocator,CFStringRef name){(void)allocator;(void)name;return (CFMessagePortRef)CFBridgingRetain([NSObject new]);}
static SInt32 testSend(CFMessagePortRef port,SInt32 message,CFDataRef data,CFTimeInterval a,CFTimeInterval b,CFStringRef mode,CFDataRef *reply){
 (void)port;(void)a;(void)b;(void)mode;sentOffMain=!NSThread.isMainThread;
 @synchronized(sent){[sent addObject:@{@"message":@(message),@"data":data?(__bridge NSData *)data:[NSData data]}];}
 if(reply)*reply=NULL;return kCFMessagePortSuccess;
}
static void testPost(CFNotificationCenterRef center,CFStringRef name,const void *object,CFDictionaryRef info,Boolean immediately){(void)center;(void)name;(void)object;(void)info;(void)immediately;posted++;}
static CFDataRef serve(SInt32 message,id plist){
 NSData *data=plist?[NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil]:nil;
 return MFBridgeServerCallback(NULL,message,data?(__bridge CFDataRef)data:NULL,NULL);
}
static id decode(CFDataRef reply){return reply?[NSPropertyListSerialization propertyListWithData:CFBridgingRelease(reply) options:0 format:NULL error:nil]:nil;}
int main(int argc,const char **argv){@autoreleasepool{
 assert(argc==2);NSString *mode=@(argv[1]);sent=[NSMutableArray new];
 if([mode isEqual:@"barrage-open"]){
  __block NSDictionary *opened=nil;
  [MFInterprocessBridgeCore setBarrageOpenRequestHandler:^(NSDictionary *request){opened=request;}];
  [MFInterprocessBridgeCore setBarrageEligibilityProvider:^BOOL(NSString *bundle){return [bundle isEqual:@"app"];}];
  NSDictionary *good=@{@"eventIdentifier":@"e1",@"sectionIdentifier":@"com.tencent.mqq",@"bundleIdentifier":@"app",@"sentAt":[NSDate date]};
  assert(serve(MFBridgeBarrageOpenMessageID,good)==NULL && [opened[@"eventIdentifier"] isEqual:@"e1"] && [opened[@"sectionIdentifier"] isEqual:@"com.tencent.mqq"] && "an eligible, fresh request reaches the handler with identifiers only");
  opened=nil;NSMutableDictionary *other=[good mutableCopy];other[@"bundleIdentifier"]=@"other";
  serve(MFBridgeBarrageOpenMessageID,other);assert(opened==nil && "only the eligible fullscreen App may open a conversation");
  NSMutableDictionary *stale=[good mutableCopy];stale[@"sentAt"]=[NSDate dateWithTimeIntervalSinceNow:-(MFBridgeBarrageOpenMaximumAgeSeconds+1)];
  serve(MFBridgeBarrageOpenMessageID,stale);assert(opened==nil && "a stale request is dropped");
  NSMutableDictionary *big=[good mutableCopy];big[@"eventIdentifier"]=[@"" stringByPaddingToLength:(NSUInteger)MFBridgeMaximumBarrageOpenPayloadBytes withString:@"x" startingAtIndex:0];
  serve(MFBridgeBarrageOpenMessageID,big);assert(opened==nil && "the payload is bounded");
  NSMutableDictionary *extra=[good mutableCopy];extra[@"title"]=@"content";
  serve(MFBridgeBarrageOpenMessageID,extra);assert([opened[@"eventIdentifier"] isEqual:@"e1"] && opened[@"title"]==nil && "anything beyond the identifiers is dropped from the request");
  MFBridgePort().clientProfileApplied=YES;
  [MFInterprocessBridgeCore requestBarrageOpenWithEventIdentifier:@"e2" sectionIdentifier:@"s"];
  dispatch_sync(MFBridgeBarrage().openQueue,^{});
  assert(MFBridgeBarrageOpenMessageID==8 && "the tap-to-open request has its own wire message id");
  assert(sent.count==1 && [sent[0][@"message"] intValue]==MFBridgeBarrageOpenMessageID && sentOffMain && "the App sends the tap off the main thread as message 8");
  NSDictionary *wire=[NSPropertyListSerialization propertyListWithData:sent[0][@"data"] options:0 format:NULL error:nil];
  assert(([[NSSet setWithArray:wire.allKeys] isEqualToSet:[NSSet setWithArray:@[@"eventIdentifier",@"sectionIdentifier",@"bundleIdentifier",@"sentAt"]]]) && [wire[@"eventIdentifier"] isEqual:@"e2"]);
 } else if([mode isEqual:@"keyboard-dismissal"]){
  MFBridgePort().serverIdentifier=@"server";
  [MFInterprocessBridgeCore requestKeyboardDismissalForBundleIdentifier:@"app" sceneIdentifier:@"" reason:@"test"];
  NSDictionary *command=decode(serve(MFBridgeFetchKeyboardDismissalMessageID,nil));
  assert([command[@"scope"] isEqual:@"fullscreen-shrink"] && [command[@"bundleIdentifier"] isEqual:@"app"] && [command[@"sceneIdentifier"] isEqual:@""] && "a shrink-scoped dismissal names its bundle and every scene, with no externalization session");
  NSDate *now=[NSDate date];
  NSDictionary *state=@{@"active":@YES,@"bundleIdentifier":@"app",@"sceneIdentifier":@"scene",@"serverIdentifier":@"server",@"generation":@3};
  NSDictionary *plain=@{@"requestIdentifier":NSUUID.UUID.UUIDString,@"bundleIdentifier":@"app",@"sceneIdentifier":@"scene",@"serverIdentifier":@"server",@"generation":@3,@"requestedAt":now,@"expiresAt":[now dateByAddingTimeInterval:1.5]};
  assert(MFInterprocessAcceptedKeyboardDismissalCandidate(plain,state,@"app",now)!=nil && "an active-target dismissal bound to the externalization owner is accepted");
  NSMutableDictionary *emptyScene=[plain mutableCopy];emptyScene[@"sceneIdentifier"]=@"";
  assert(MFInterprocessAcceptedKeyboardDismissalCandidate(emptyScene,state,@"app",now)==nil && "without the shrink scope an empty scene is refused");
  NSMutableDictionary *badScope=[plain mutableCopy];badScope[@"scope"]=@"other";
  assert(MFInterprocessAcceptedKeyboardDismissalCandidate(badScope,state,@"app",now)==nil && "the scope key is allowed only for shrink commands");
  NSMutableDictionary *shrink=[plain mutableCopy];shrink[@"scope"]=@"fullscreen-shrink";shrink[@"sceneIdentifier"]=@"";shrink[@"generation"]=@0;
  assert(MFInterprocessAcceptedKeyboardDismissalCandidate(shrink,nil,@"app",now)!=nil && "a shrink command needs no externalization state and may name every scene");
  assert(MFInterprocessAcceptedKeyboardDismissalCandidate(shrink,nil,@"other",now)==nil && "the exact bundle check stays for every command");
  assert(MFInterprocessAcceptedKeyboardDismissalCandidate(command,nil,@"other",now)==nil && MFInterprocessAcceptedKeyboardDismissalCandidate(command,nil,@"app",now)!=nil);
 } else if([mode isEqual:@"foreground-dedupe"]){
  __block NSUInteger posts=0;
  id observer=[NSNotificationCenter.defaultCenter addObserverForName:MFInterprocessForegroundStateDidChangeNotification object:MFInterprocessBridgeCore.class queue:nil usingBlock:^(__unused NSNotification *n){posts++;}];
  NSMutableDictionary *state=[@{@"bundleIdentifier":@"app",@"sceneIdentifier":@"scene",@"active":@YES,@"landscape":@NO,@"interfaceOrientation":@1,@"width":@393,@"height":@852,@"geometryGeneration":@1,@"capturedAt":[NSDate date]} mutableCopy];
  serve(MFBridgePublishForegroundStateMessageID,state);
  assert(posts==1 && [MFBridgeForeground().latestForegroundState[@"bundleIdentifier"] isEqual:@"app"] && "a valid foreground state is published once");
  state[@"capturedAt"]=[NSDate date];serve(MFBridgePublishForegroundStateMessageID,state);
  assert(posts==1 && "a semantically equal state is kept but not republished");
  state[@"geometryGeneration"]=@2;state[@"capturedAt"]=[NSDate date];serve(MFBridgePublishForegroundStateMessageID,state);
  assert(posts==2 && [MFBridgeForeground().latestForegroundState[@"geometryGeneration"] isEqual:@2] && "a new geometry generation is a semantic change");
  state[@"landscape"]=@YES;state[@"interfaceOrientation"]=@3;state[@"width"]=@852;state[@"height"]=@393;state[@"capturedAt"]=[NSDate date];serve(MFBridgePublishForegroundStateMessageID,state);
  assert(posts==3 && [MFBridgeForeground().latestForegroundState[@"landscape"] boolValue] && "an orientation change is a semantic change");
  state[@"geometryGeneration"]=@(-1);state[@"capturedAt"]=[NSDate date];serve(MFBridgePublishForegroundStateMessageID,state);
  assert(posts==3 && [MFBridgeForeground().latestForegroundState[@"geometryGeneration"] isEqual:@2] && "an unbounded geometry generation is rejected");
  [NSNotificationCenter.defaultCenter removeObserver:observer];
 } else if([mode isEqual:@"barrage-audience"]){
  // 2026-11-25 audit B41: an event published while the frontmost App may not
  // render barrage is neither buffered nor announced; with an audience, or
  // without a provider at all, it is buffered and announced as before.
  MFBridgeBarrage().bufferedEvents=[NSMutableArray array];
  __block BOOL audience=NO;
  [MFInterprocessBridgeCore setBarrageAudienceProvider:^BOOL{return audience;}];
  NSDictionary *event=@{@"eventIdentifier":@"e1",@"sectionIdentifier":@"com.tencent.xin",@"displayLine":@"line",@"date":[NSDate date]};
  [MFInterprocessBridgeCore publishEventDictionary:event];
  assert(MFBridgeBarrage().bufferedEvents.count==0 && posted==0 && MFBridgeBarrage().nextSequence==0 && "no eligible frontmost App: nothing is buffered, no App is woken");
  audience=YES;
  [MFInterprocessBridgeCore publishEventDictionary:event];
  assert(MFBridgeBarrage().bufferedEvents.count==1 && posted==1 && MFBridgeBarrage().nextSequence==1 && "an eligible frontmost App: the event is buffered and announced");
  [MFInterprocessBridgeCore setBarrageAudienceProvider:nil];
  [MFInterprocessBridgeCore publishEventDictionary:event];
  assert(MFBridgeBarrage().bufferedEvents.count==2 && posted==2 && "without a provider every event is buffered as before");
 } else abort();
 printf("PASS bridge core contract %s\n",mode.UTF8String);
}return 0;}
