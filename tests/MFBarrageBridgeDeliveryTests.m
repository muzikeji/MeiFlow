#import <Foundation/Foundation.h>
#include <assert.h>
static NSMutableArray *mainJobs,*delivered;
static void testDispatch(dispatch_queue_t queue,dispatch_block_t block);
static CFMessagePortRef testRemote(CFAllocatorRef allocator,CFStringRef name);
static SInt32 testSend(CFMessagePortRef port,SInt32 message,CFDataRef data,CFTimeInterval sendTimeout,CFTimeInterval recvTimeout,CFStringRef mode,CFDataRef *reply);
static void testPost(CFNotificationCenterRef center,CFStringRef name,const void *object,CFDictionaryRef info,Boolean immediately);
#define dispatch_async testDispatch
#define CFMessagePortCreateRemote testRemote
#define CFMessagePortSendRequest testSend
#define CFNotificationCenterPostNotification testPost
#import "Runtime/MFInterprocessBridgeCore.m"
#undef dispatch_async
#undef CFMessagePortCreateRemote
#undef CFMessagePortSendRequest
#undef CFNotificationCenterPostNotification
static void testDispatch(dispatch_queue_t queue,dispatch_block_t block){
 if(queue==dispatch_get_main_queue()){@synchronized(mainJobs){[mainJobs addObject:[block copy]];}}
 else dispatch_async(queue,block);
}
static CFMessagePortRef testRemote(CFAllocatorRef allocator,CFStringRef name){(void)allocator;(void)name;return (CFMessagePortRef)CFBridgingRetain([NSObject new]);}
static SInt32 testSend(CFMessagePortRef port,SInt32 message,CFDataRef data,CFTimeInterval a,CFTimeInterval b,CFStringRef mode,CFDataRef *reply){
 (void)port;(void)a;(void)b;(void)mode;assert(message==1 && reply);*reply=MFBridgeServerCallback(NULL,message,data,NULL);return kCFMessagePortSuccess;
}
static void testPost(CFNotificationCenterRef center,CFStringRef name,const void *object,CFDictionaryRef info,Boolean immediately){(void)center;(void)name;(void)object;(void)info;(void)immediately;}
static void resetServer(void){
 // Process-restart boundary: the actual Core's server fields get a new identity
 // and process-local sequence, while client fields deliberately survive.
 MFBridgePort().serverIdentifier=NSUUID.UUID.UUIDString;
 MFBridgeBarrage().nextSequence=0;MFBridgeBarrage().bufferedEvents=[NSMutableArray new];
}
static void publish(NSString *identifier){
 [MFInterprocessBridgeCore publishEventDictionary:@{@"eventIdentifier":identifier,@"sectionIdentifier":@"com.tencent.mqq",@"date":NSDate.date,@"title":@"test",@"message":@"test"}];
}
static void mainAt(NSUInteger index){dispatch_block_t b;@synchronized(mainJobs){assert(index<mainJobs.count);b=mainJobs[index];[mainJobs removeObjectAtIndex:index];}b();}
static void drainMain(void){while(mainJobs.count)mainAt(0);}
static void fetch(void){
 MFBridgeDarwinNotificationCallback(NULL,NULL,NULL,NULL,NULL);mainAt(mainJobs.count-1);
 dispatch_sync(MFBridgePort().clientFetchQueue,^{});
}
int main(int argc,const char **argv){@autoreleasepool{
 assert(argc==2);NSString *mode=@(argv[1]);mainJobs=[NSMutableArray new];delivered=[NSMutableArray new];
 MFBridgePort().clientFetchQueue=dispatch_queue_create("test.barrage-delivery",DISPATCH_QUEUE_SERIAL);MFBridgePort().clientProfileApplied=YES;
 MFBridgePort().clientEligibilityHandlerBlock=^BOOL{return YES;};
 MFBridgeBarrage().clientBarrageBundleIdentifier=@"app";
 __block BOOL fullscreen=YES;
 [MFInterprocessBridgeCore setBarrageEligibilityProvider:^BOOL(NSString *bundle){return fullscreen && [bundle isEqual:@"app"];}];
 MFBridgeBarrage().clientEventHandler=^(NSDictionary *event){[delivered addObject:event[@"eventIdentifier"]];};
 resetServer();MFBridgeBarrage().nextSequence=100;publish(@"old");
 if([mode isEqual:@"bare-request"]){
  // A request without a server identity or bundle still gets the envelope, and nothing to render.
  NSData *request=[NSPropertyListSerialization dataWithPropertyList:@{@"lastSequence":@0} format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
  CFDataRef reply=MFBridgeServerCallback(NULL,1,(__bridge CFDataRef)request,NULL);assert(reply);
  id value=[NSPropertyListSerialization propertyListWithData:CFBridgingRelease(reply) options:0 format:NULL error:nil];
  assert([value isKindOfClass:NSDictionary.class]&&[value[@"events"] isKindOfClass:NSArray.class]&&[value[@"events"] count]==0&&
         ![value[@"renderAllowed"] boolValue]);
 }else if([mode isEqual:@"denied"]){
  fullscreen=NO;fetch();drainMain();assert(delivered.count==0 && ![MFInterprocessBridgeCore clientMayRenderBarrage]);
  fullscreen=YES;fetch();drainMain();assert(delivered.count==0 && "floating-period events must not replay");
  publish(@"fresh");fetch();drainMain();assert(delivered.count==1 && [delivered[0]isEqual:@"fresh"]);
 }else if([mode isEqual:@"revoked-batch"]){
  fetch();[MFInterprocessBridgeCore invalidateClientBarrageRendering];drainMain();
  assert(delivered.count==0 && ![MFInterprocessBridgeCore clientMayRenderBarrage]);
 }else if([mode isEqual:@"revoke-active"]){
  fetch();drainMain();assert([MFInterprocessBridgeCore clientMayRenderBarrage]);
  fullscreen=NO;[MFInterprocessBridgeCore refreshBarrageEligibility];drainMain();
  assert(![MFBridgeBarrage().eligibility[@"app"] boolValue]);
  MFBridgeBarrageRevokeCallback(NULL,NULL,NULL,NULL,NULL);
  assert(![MFInterprocessBridgeCore clientMayRenderBarrage]);
 }else if([mode isEqual:@"expires-during-batch"]){
  publish(@"second");NSMutableDictionary *nearExpiry=[MFBridgeBarrage().bufferedEvents[1] mutableCopy];
  nearExpiry[@"bridgeExpiration"]=[NSDate dateWithTimeIntervalSinceNow:.10];MFBridgeBarrage().bufferedEvents[1]=nearExpiry;
  MFBridgeBarrage().clientEventHandler=^(NSDictionary *event){[delivered addObject:event[@"eventIdentifier"]];[NSThread sleepForTimeInterval:.15];};
  fetch();drainMain();assert(delivered.count==1 && "each event must retain its deadline even if an earlier handler stalls");
 }else if([mode isEqual:@"late-main"]){
  NSMutableDictionary *nearExpiry=[MFBridgeBarrage().bufferedEvents[0] mutableCopy];nearExpiry[@"bridgeExpiration"]=[NSDate dateWithTimeIntervalSinceNow:.10];MFBridgeBarrage().bufferedEvents[0]=nearExpiry;
  fetch();[NSThread sleepForTimeInterval:.15];drainMain();
  assert(delivered.count==0 && "a fetched event must not outlive its original bridge deadline while waiting for App main");
 }else if([mode isEqual:@"queued-old-server"]){
  fetch();assert(mainJobs.count==1);
  resetServer();publish(@"new");fetch();drainMain();
  assert(delivered.count==1 && [delivered[0]isEqual:@"new"] && "delivery queued under a retired server must not cross into the new stream");
 }else{
  fetch();drainMain();assert(delivered.count==1);
  if([mode isEqual:@"restart"]){
   resetServer();publish(@"new");fetch();drainMain();
   assert(delivered.count==2 && [delivered.lastObject isEqual:@"new"] && "a surviving App cursor must not hide the restarted server's first events");
  }else if([mode isEqual:@"duplicate"]){fetch();drainMain();assert(delivered.count==1);}
  else assert([mode isEqual:@"current"]);
 }
 printf("PASS barrage bridge delivery %s\n",mode.UTF8String);
}return 0;}
