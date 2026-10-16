#import <Foundation/Foundation.h>
#import "MFPlatformQuickReplyTransport.h"
#import "MFQuickReplyPlatform.h"
#include <assert.h>
@interface MFPlatformQuickReplyTransport (Boundary)
+ (CFDataRef)handleSpringBoardMessageID:(SInt32)messageID data:(CFDataRef)data expectedPlatform:(MFQuickReplyPlatform)platform CF_RETURNS_RETAINED;
@end
static MFQuickReplyPlatform platform;
static NSDictionary *send(SInt32 message,NSDictionary *request){
 NSData*wire=[NSPropertyListSerialization dataWithPropertyList:request format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
 CFDataRef data=[MFPlatformQuickReplyTransport handleSpringBoardMessageID:message data:(__bridge CFDataRef)wire expectedPlatform:platform];assert(data);
 return [NSPropertyListSerialization propertyListWithData:CFBridgingRelease(data) options:0 format:NULL error:nil];
}
// The App's unread delta (message 104) is the only writer besides the
// SpringBoard notification path; both apply to the live snapshot (429).
static BOOL markUnread(NSDictionary *auth,NSString *handle){
 NSMutableDictionary*request=[auth mutableCopy];request[@"op"]=@"unread-update";request[@"changes"]=@[@{@"opaqueHandle":handle,@"hasUnread":@YES}];
 return [send(104,request)[@"status"]isEqual:@"ok"];
}
int main(int argc,const char**argv){@autoreleasepool{
 assert(argc==2);NSString*mode=@(argv[1]);BOOL wechat=[mode hasPrefix:@"selection"] || [mode hasPrefix:@"wechat-"];if([mode hasPrefix:@"wechat-"])mode=[mode substringFromIndex:7];platform=wechat?MFQuickReplyPlatformWeChat:MFQuickReplyPlatformQQ;
 NSString*bundle=wechat?@"com.tencent.xin":@"com.tencent.mqq";NSString*record=NSUUID.UUID.UUIDString;
 NSMutableDictionary*auth=[@{@"protocolVersion":@1,@"op":@"hello",@"platform":wechat?@"wechat":@"qq",@"bundleIdentifier":bundle,@"processName":wechat?@"WeChat":@"QQ",@"processGeneration":NSUUID.UUID.UUIDString,@"clientNonce":NSUUID.UUID.UUIDString} mutableCopy];
 NSDictionary*hello=send(100,auth);assert([hello[@"status"]isEqual:@"ok"]);auth[@"serverNonce"]=hello[@"serverNonce"];[auth removeObjectForKey:@"processName"];
 BOOL activationCase=[mode isEqual:@"activation-ack"] || [mode hasPrefix:@"ack-"] || [mode isEqual:@"new-native-unread"] || [mode isEqual:@"read-override-replay"];
 BOOL initialSelected=![mode isEqual:@"selection-change"] && !activationCase;
 BOOL initialUnread=[mode isEqual:@"read-override-replay"];
 NSDictionary*item=@{@"clientRecordID":record,@"stableSessionPseudonym":[NSMutableData dataWithLength:32],@"ordinal":@0,@"avatarData":[@"avatar" dataUsingEncoding:NSUTF8StringEncoding],@"nickname":@"",@"selected":@(initialSelected),@"hasUnread":@(initialUnread),@"activationAvailable":@YES};
 NSMutableDictionary*publication=[auth mutableCopy];publication[@"op"]=@"publish-live-display-v2";publication[@"revision"]=@1;publication[@"pseudonymKeyID"]=NSUUID.UUID.UUIDString;publication[@"rebindComplete"]=@YES;publication[@"items"]=@[item];
 if([mode isEqual:@"ack-other-notification"]){
  NSMutableDictionary *other=[item mutableCopy];other[@"clientRecordID"]=NSUUID.UUID.UUIDString;NSMutableData *ps=[NSMutableData dataWithLength:32];((unsigned char *)ps.mutableBytes)[0]=1;
  other[@"stableSessionPseudonym"]=ps;other[@"ordinal"]=@1;other[@"selected"]=@NO;publication[@"items"]=@[item,other];
 }
 NSDictionary*published=send(105,publication);assert([published[@"status"]isEqual:@"ok"]);NSString*handle=published[@"mappings"][0][@"opaqueHandle"];
 __block NSDictionary*observed=[MFPlatformQuickReplyTransport latestSpringBoardSnapshotForBundleIdentifier:bundle];id token=[NSNotificationCenter.defaultCenter addObserverForName:MFPlatformQuickReplySnapshotDidChangeNotification object:MFPlatformQuickReplyTransport.class queue:nil usingBlock:^(NSNotification*n){observed=n.userInfo[MFPlatformQuickReplySnapshotUserInfoKey];}];
 assert(markUnread(auth,handle));assert([observed[@"items"][0][@"hasUnread"]boolValue]);
 BOOL expectUnread=YES;
 if([mode isEqual:@"replay"]){assert([send(105,publication)[@"status"]isEqual:@"ok"]);}
 else if([mode hasPrefix:@"selection"]){NSMutableDictionary*selection=[auth mutableCopy];selection[@"op"]=@"publish-live-selection-v1";selection[@"selectedClientRecordID"]=record;assert([send(107,selection)[@"status"]isEqual:@"ok"]);}
 else if([mode isEqual:@"fresh-full"]){publication[@"revision"]=@2;assert([send(105,publication)[@"status"]isEqual:@"ok"]);expectUnread=NO;}
 else if(activationCase){
  NSString*rid=[MFPlatformQuickReplyTransport enqueueActivationForBundleIdentifier:bundle opaqueHandle:handle timeToLive:2 completion:^(__unused NSString*i,__unused BOOL a,__unused BOOL s,__unused NSString*r){}];assert(rid);
  NSMutableDictionary*fetch=[auth mutableCopy];fetch[@"op"]=@"fetch";assert([send(102,fetch)[@"requestID"]isEqual:rid]);
  if([mode hasPrefix:@"ack-new-unread"] || [mode isEqual:@"ack-new-request"]){
   assert(markUnread(auth,handle));
   if([mode hasSuffix:@"refetch"])assert([send(102,fetch)[@"requestID"]isEqual:rid]);
  }
  if([mode isEqual:@"ack-new-full"]){
   NSMutableDictionary *newItem=[item mutableCopy];newItem[@"hasUnread"]=@YES;publication[@"revision"]=@2;publication[@"items"]=@[newItem];
   assert([send(105,publication)[@"status"]isEqual:@"ok"]);
  }
  if([mode isEqual:@"ack-other-notification"]){
   NSString *other=published[@"mappings"][1][@"opaqueHandle"];
   assert(markUnread(auth,other));
  }
  NSMutableDictionary*ack=[auth mutableCopy];ack[@"op"]=@"ack";ack[@"requestID"]=rid;ack[@"success"]=@YES;ack[@"reasonCode"]=@"completed";assert([send(103,ack)[@"status"]isEqual:@"ok"]);expectUnread=NO;
  if([mode hasPrefix:@"ack-new-unread"] || [mode isEqual:@"ack-new-full"])expectUnread=YES;
  if([mode isEqual:@"ack-new-request"]){
   assert([[MFPlatformQuickReplyTransport latestSpringBoardSnapshotForBundleIdentifier:bundle][@"items"][0][@"hasUnread"] boolValue]);
   NSString *next=[MFPlatformQuickReplyTransport enqueueActivationForBundleIdentifier:bundle opaqueHandle:handle timeToLive:2 completion:^(__unused NSString*i,__unused BOOL a,__unused BOOL s,__unused NSString*r){}];assert(next);
   assert([send(102,fetch)[@"requestID"]isEqual:next]);ack[@"requestID"]=next;assert([send(103,ack)[@"status"]isEqual:@"ok"]);
  }
  if([mode isEqual:@"read-override-replay"])assert([send(105,publication)[@"status"]isEqual:@"ok"]);
  if([mode isEqual:@"new-native-unread"]){
   NSMutableDictionary *newItem=[item mutableCopy];newItem[@"hasUnread"]=@YES;publication[@"revision"]=@2;publication[@"items"]=@[newItem];
   assert([send(105,publication)[@"status"]isEqual:@"ok"]);expectUnread=YES;
  }
 }else abort();
 NSDictionary*current=[MFPlatformQuickReplyTransport latestSpringBoardSnapshotForBundleIdentifier:bundle];
 assert([current[@"items"][0][@"hasUnread"]boolValue]==expectUnread && "old inventory replay or selection-only delta cannot erase newer unread evidence");
 assert([current isEqual:observed] && "server snapshot and delivered Dock snapshot must agree");
 if([mode isEqual:@"ack-other-notification"])assert([current[@"items"][1][@"hasUnread"]boolValue]);
 [NSNotificationCenter.defaultCenter removeObserver:token];printf("PASS live unread authority %s\n",argv[1]);
}}
