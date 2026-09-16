#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "MFPlatformQuickReplyTransport.h"
#import "MFQuickReplyPlatform.h"
#import "MFQuickReplySpringBoardStore.h"
#include <assert.h>
@interface MFPlatformQuickReplyTransport(Boundary)
+ (CFDataRef)handleSpringBoardMessageID:(SInt32)messageID data:(CFDataRef)data expectedPlatform:(MFQuickReplyPlatform)platform CF_RETURNS_RETAINED;
@end
@interface CountingStore:MFQuickReplySpringBoardStore
@property NSUInteger upserts;
@end
@implementation CountingStore
- (NSArray *)upsertValues:(NSArray *)values error:(NSError **)error {
 self.upserts++;return [super upsertValues:values error:error];
}
@end
static CountingStore *testStore;
static id isolatedStore(__unused id receiver,__unused SEL selector,NSString *bundle) {
 assert([bundle isEqual:@"com.ss.iphone.ugc.Aweme"]);return testStore;
}
static NSDictionary *send(SInt32 message,NSDictionary *request) {
 NSData *wire=[NSPropertyListSerialization dataWithPropertyList:request format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
 CFDataRef response=[MFPlatformQuickReplyTransport handleSpringBoardMessageID:message data:(__bridge CFDataRef)wire expectedPlatform:MFQuickReplyPlatformDouyin];assert(response);
 return [NSPropertyListSerialization propertyListWithData:CFBridgingRelease(response) options:0 format:NULL error:nil];
}
static NSMutableDictionary *hello(void) {
 NSMutableDictionary *a=[@{@"protocolVersion":@1,@"op":@"hello",@"platform":@"douyin",@"bundleIdentifier":@"com.ss.iphone.ugc.Aweme",@"processName":@"Aweme",@"processGeneration":NSUUID.UUID.UUIDString,@"clientNonce":NSUUID.UUID.UUIDString} mutableCopy];
 NSDictionary *h=send(100,a);assert([h[@"status"]isEqual:@"ok"]);a[@"serverNonce"]=h[@"serverNonce"];[a removeObjectForKey:@"processName"];return a;
}
static NSDictionary *snapshot(void) {return [MFPlatformQuickReplyTransport latestSpringBoardSnapshotForBundleIdentifier:@"com.ss.iphone.ugc.Aweme"];}
int main(int argc,const char **argv){@autoreleasepool{
 assert(argc==2);NSString *mode=@(argv[1]);NSURL *directory=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
 testStore=[[CountingStore alloc]initWithDirectoryURL:directory fileName:@"sessions-douyin-v1.plist"];assert(testStore);
 Method m=class_getClassMethod(MFQuickReplySpringBoardStore.class,@selector(storeForPlatformBundleIdentifier:));
 IMP original=method_setImplementation(m,(IMP)isolatedStore);
 NSMutableDictionary *auth=hello();
 BOOL initialUnread=[mode isEqual:@"ack-replay"] || [mode isEqual:@"ack-new-notification"];
 NSMutableDictionary *record=[@{@"clientRecordID":NSUUID.UUID.UUIDString,@"identity":@"douyin|test|1",@"nickname":@"A",@"avatarData":[@"asset" dataUsingEncoding:4],@"activationCount":@0,@"selected":@NO,@"hasUnread":@(initialUnread),@"avatarIsPlaceholder":@NO} mutableCopy];
 NSMutableDictionary *publication=[auth mutableCopy];publication[@"op"]=@"publish";publication[@"records"]=@[[record copy]];publication[@"publicationRevision"]=@1;
 NSDictionary *first=send(101,publication);assert([first[@"status"] isEqual:@"ok"]);
 NSString *handle=first[@"mappings"][0][@"opaqueHandle"];assert(handle.length==36);

 if([mode isEqual:@"membership-authoritative-empty"]){
  NSMutableDictionary *clear=[auth mutableCopy];
  clear[@"op"]=@"publish";
  clear[@"records"]=@[];
  clear[@"publicationRevision"]=@2;
  clear[@"authoritativeEmpty"]=@YES;
  NSDictionary *reply=send(101,clear);
  assert([reply[@"status"] isEqual:@"ok"] && [reply[@"mappings"] count]==0);
  assert([snapshot()[@"items"] count]==0);
  assert(testStore.records.count==0 && "authoritative empty must clear the isolated legacy store");
  method_setImplementation(m,original);[NSFileManager.defaultManager removeItemAtURL:directory error:nil];
  puts("PASS legacy authoritative-empty");return 0;
 }

 if([mode hasPrefix:@"membership-"]){
  __block NSUInteger completions=0;__block BOOL completedSuccess=NO;__block NSString *completedReason=nil;
  NSString *rid=[MFPlatformQuickReplyTransport enqueueActivationForBundleIdentifier:@"com.ss.iphone.ugc.Aweme" opaqueHandle:handle timeToLive:2
   completion:^(__unused NSString*r,__unused BOOL a,BOOL success,NSString*reason){completions++;completedSuccess=success;completedReason=reason;}];assert(rid);
  NSMutableDictionary *fetch=[auth mutableCopy];fetch[@"op"]=@"fetch";
  BOOL issued=[mode isEqual:@"membership-issued"] || [mode isEqual:@"membership-returned"];
  BOOL rejectedEmpty=[mode isEqual:@"membership-empty"];
  BOOL retained=[mode isEqual:@"membership-retained"] || rejectedEmpty;
  if(issued)assert([send(102,fetch)[@"requestID"]isEqual:rid]);
  publication[@"publicationRevision"]=@2;
  NSMutableDictionary *other=[record mutableCopy];other[@"clientRecordID"]=NSUUID.UUID.UUIDString;other[@"identity"]=@"douyin|test|2";
  publication[@"records"]=rejectedEmpty?@[]:(retained?@[[record copy],other]:@[other]);
  assert([send(101,publication)[@"status"]isEqual:rejectedEmpty?@"rejected":@"ok"]);
  if([mode isEqual:@"membership-returned"]){
   publication[@"publicationRevision"]=@3;publication[@"records"]=@[[record copy],other];
   assert([send(101,publication)[@"status"]isEqual:@"ok"]);
  }
  NSDictionary *after=send(102,fetch);
  assert(([after[@"hasCommand"]boolValue]==retained) &&
    "a pending activation removed from the current Douyin publication must never be fetched or replayed");
  if(issued){
   NSString *otherHandle=[snapshot()[@"items"]lastObject][@"opaqueHandle"];
   assert(![MFPlatformQuickReplyTransport enqueueActivationForBundleIdentifier:@"com.ss.iphone.ugc.Aweme" opaqueHandle:otherHandle timeToLive:2
    completion:^(__unused NSString*r,__unused BOOL a,__unused BOOL success,__unused NSString*why){}] &&
    "issued invalidation must retain serialization until ACK or expiration");
  }
  NSMutableDictionary *ack=[auth mutableCopy];ack[@"op"]=@"ack";ack[@"requestID"]=rid;ack[@"success"]=@YES;ack[@"reasonCode"]=@"completed";
  NSDictionary *reply=send(103,ack);
  assert([reply[@"status"]isEqual:issued||retained?@"ok":@"rejected"]);
  [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
  assert(completions==1 && completedSuccess==retained &&
    (retained || [completedReason isEqual:@"inventory-unavailable"]) &&
    "inventory removal must complete once as failure, even if the member reappears before a late positive ACK");
  method_setImplementation(m,original);[NSFileManager.defaultManager removeItemAtURL:directory error:nil];
  printf("PASS legacy activation %s\n",mode.UTF8String);return 0;
 }
 __block NSUInteger posts=0;id observer=[NSNotificationCenter.defaultCenter addObserverForName:MFPlatformQuickReplySnapshotDidChangeNotification object:nil queue:nil usingBlock:^(__unused NSNotification*n){posts++;}];
 if([mode isEqual:@"notification-replay"] || [mode isEqual:@"fresh-publication"]){
  assert([MFPlatformQuickReplyTransport setSpringBoardUnreadState:YES forOpaqueHandle:handle bundleIdentifier:@"com.ss.iphone.ugc.Aweme"]);
 }else if([mode isEqual:@"ack-replay"] || [mode hasPrefix:@"ack-new-"]){
  NSString *rid=[MFPlatformQuickReplyTransport enqueueActivationForBundleIdentifier:@"com.ss.iphone.ugc.Aweme" opaqueHandle:handle timeToLive:2 completion:^(__unused NSString*r,__unused BOOL a,__unused BOOL s,__unused NSString*why){}];assert(rid);
  NSMutableDictionary *fetch=[auth mutableCopy];fetch[@"op"]=@"fetch";assert([send(102,fetch)[@"requestID"] isEqual:rid]);
  if([mode isEqual:@"ack-new-notification"])assert([MFPlatformQuickReplyTransport setSpringBoardUnreadState:YES forOpaqueHandle:handle bundleIdentifier:@"com.ss.iphone.ugc.Aweme"]);
  if([mode isEqual:@"ack-new-full"]){
   record[@"hasUnread"]=@YES;publication[@"records"]=@[[record copy]];publication[@"publicationRevision"]=@2;
   assert([send(101,publication)[@"status"]isEqual:@"ok"]);
  }
  NSMutableDictionary *ack=[auth mutableCopy];ack[@"op"]=@"ack";ack[@"requestID"]=rid;ack[@"success"]=@YES;ack[@"reasonCode"]=@"completed";assert([send(103,ack)[@"status"]isEqual:@"ok"]);
 }
 if([mode hasPrefix:@"ack-new-"]){
  assert([snapshot()[@"items"][0][@"hasUnread"] boolValue] && "a late activation ACK cannot clear a newer same-value unread notification");
  [NSNotificationCenter.defaultCenter removeObserver:observer];method_setImplementation(m,original);
  [NSFileManager.defaultManager removeItemAtURL:directory error:nil];puts("PASS legacy ACK preserves newer unread");return 0;
 }
 NSDictionary *before=[snapshot() copy];NSUInteger previousUpserts=testStore.upserts;posts=0;
 if([mode isEqual:@"notification-replay"] || ([mode isEqual:@"ack-replay"] || [mode isEqual:@"ack-new-notification"])){
  NSDictionary *replay=send(101,publication);assert([replay[@"status"] isEqual:@"ok"] && [replay[@"mappings"]isEqual:first[@"mappings"]]);
  assert([snapshot() isEqual:before] && posts==0 && testStore.upserts==previousUpserts &&
         "retrying an applied full publication must return its receipt without rewriting newer notification or ACK unread state");
 }else if([mode isEqual:@"divergent-replay"]){
  record[@"nickname"]=@"B";publication[@"records"]=@[[record copy]];
  assert([send(101,publication)[@"status"]isEqual:@"rejected"] && [snapshot()isEqual:before]);
 }else if([mode isEqual:@"stale-publication"]){
  NSMutableDictionary *newer=[publication mutableCopy];newer[@"publicationRevision"]=@2;record[@"hasUnread"]=@YES;newer[@"records"]=@[[record copy]];
  assert([send(101,newer)[@"status"]isEqual:@"ok"]);before=[snapshot() copy];
  assert([send(101,publication)[@"status"]isEqual:@"rejected"] && [snapshot()isEqual:before]);
 }else if([mode isEqual:@"fresh-publication"]){
  publication[@"publicationRevision"]=@2;assert([send(101,publication)[@"status"]isEqual:@"ok"]);
  assert(![snapshot()[@"items"][0][@"hasUnread"]boolValue] && testStore.upserts==previousUpserts+1 && posts==1);
 }else if([mode isEqual:@"new-generation"]){
  auth=hello();record[@"nickname"]=@"new-generation";publication=[auth mutableCopy];publication[@"op"]=@"publish";publication[@"publicationRevision"]=@1;publication[@"records"]=@[[record copy]];
  assert([send(101,publication)[@"status"]isEqual:@"ok"] && testStore.upserts==previousUpserts+1);
 }else if([mode isEqual:@"no-revision"]){
  [publication removeObjectForKey:@"publicationRevision"];
  assert([send(101,publication)[@"status"]isEqual:@"rejected"] && [snapshot()isEqual:before]);
 }else abort();
 [NSNotificationCenter.defaultCenter removeObserver:observer];method_setImplementation(m,original);
 [NSFileManager.defaultManager removeItemAtURL:directory error:nil];printf("PASS legacy publication replay %s\n",mode.UTF8String);
}return 0;}
