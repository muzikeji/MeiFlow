#import <Foundation/Foundation.h>
#include <assert.h>
// One lock per message family in the bridge core (2026-11-25 audit F12). The
// class methods used to lock the class (@synchronized (self)) while the static
// functions locked the family's state object: the App's foreground mailbox
// (main thread publish <-> client state queue delivery) and its keyboard state
// (main thread read <-> fetch queue write) were each guarded by two different
// monitors. The real unit runs here under ThreadSanitizer with only the
// CFMessagePort primitives and the Darwin post faked; a data race fails the run.
static uint64_t keyboardGeneration;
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
 (void)port;(void)data;(void)a;(void)b;(void)mode;
 if(reply==NULL)return kCFMessagePortSuccess;
 *reply=NULL;
 if(message==MFBridgeFetchKeyboardStateMessageID){
  NSDictionary *state=@{@"bundleIdentifier":@"app",@"sceneIdentifier":@"scene",@"serverIdentifier":@"server",@"active":@YES,
   @"generation":@(++keyboardGeneration),@"publishedAt":[NSDate date]};
  *reply=(CFDataRef)CFBridgingRetain([NSPropertyListSerialization dataWithPropertyList:state format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil]);
 }
 return kCFMessagePortSuccess;
}
static void testPost(CFNotificationCenterRef center,CFStringRef name,const void *object,CFDictionaryRef info,Boolean immediately){(void)center;(void)name;(void)object;(void)info;(void)immediately;}
int main(int argc,const char **argv){@autoreleasepool{
 assert(argc==2);NSString *mode=@(argv[1]);
 MFBridgePort().clientProfileApplied=YES;
 if([mode isEqual:@"foreground"]){
  for(uint64_t i=1;i<=20000;i++){@autoreleasepool{
   NSDictionary *state=@{@"bundleIdentifier":@"app",@"sceneIdentifier":@"scene",@"active":@YES,@"landscape":@NO,@"interfaceOrientation":@1,
    @"width":@393,@"height":@852,@"geometryGeneration":@(i),@"capturedAt":[NSDate date]};
   [MFInterprocessBridgeCore publishForegroundStateDictionary:state];
   (void)[MFInterprocessBridgeCore hasForegroundStateDeliveryForGeneration:i];
  }}
  dispatch_sync(MFBridgePort().clientStateQueue,^{});
 } else if([mode isEqual:@"keyboard"]){
  dispatch_queue_t fetch=dispatch_queue_create("test.keyboard-fetch",DISPATCH_QUEUE_SERIAL);
  dispatch_group_t group=dispatch_group_create();
  dispatch_group_async(group,fetch,^{for(int i=0;i<5000;i++){@autoreleasepool{assert(MFBridgeFetchKeyboardStateForClient());}}});
  uint64_t seen=0;
  while(dispatch_group_wait(group,DISPATCH_TIME_NOW)!=0){@autoreleasepool{
   NSDictionary *state=[MFInterprocessBridgeCore latestKeyboardExternalizationStateDictionary];
   uint64_t generation=[state[@"generation"] unsignedLongLongValue];
   assert(generation>=seen && "the App reads a consistent, monotonic keyboard state");seen=generation;
  }}
  assert([[MFInterprocessBridgeCore latestKeyboardExternalizationStateDictionary][@"generation"] unsignedLongLongValue]==5000);
 } else abort();
 printf("PASS bridge core lock family %s\n",mode.UTF8String);
}return 0;}
