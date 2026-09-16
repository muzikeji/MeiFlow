#import <Foundation/Foundation.h>
#import "MFPlatformQuickReplyTransport.h"
#import "MFQuickReplyPlatform.h"
#include <assert.h>
@interface MFPlatformQuickReplyTransport(Boundary)
+ (CFDataRef)handleSpringBoardMessageID:(SInt32)messageID data:(CFDataRef)data expectedPlatform:(MFQuickReplyPlatform)platform CF_RETURNS_RETAINED;
@end
static NSDictionary *send(SInt32 message,NSDictionary *request){
 NSData *wire=[NSPropertyListSerialization dataWithPropertyList:request format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
 CFDataRef result=[MFPlatformQuickReplyTransport handleSpringBoardMessageID:message data:(__bridge CFDataRef)wire expectedPlatform:MFQuickReplyPlatformQQ];assert(result);
 return [NSPropertyListSerialization propertyListWithData:CFBridgingRelease(result) options:0 format:NULL error:nil];
}
static NSString *challenge(NSTimeInterval ttl){
 return [MFPlatformQuickReplyTransport registerNotificationIdentityChallengeForBundleIdentifier:@"com.tencent.mqq"
  challengeKey:[NSMutableData dataWithLength:32] candidateTokens:@[[NSMutableData dataWithLength:32]] timeToLive:ttl];
}
static void pump(double seconds){[NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];}
int main(int argc,const char**argv){@autoreleasepool{
 assert(argc==2);NSString *mode=@(argv[1]);NSString *record=NSUUID.UUID.UUIDString;
 NSMutableDictionary *auth=[@{@"protocolVersion":@1,@"op":@"hello",@"platform":@"qq",@"bundleIdentifier":@"com.tencent.mqq",@"processName":@"QQ",@"processGeneration":NSUUID.UUID.UUIDString,@"clientNonce":NSUUID.UUID.UUIDString}mutableCopy];
 NSDictionary *h=send(100,auth);assert([h[@"status"]isEqual:@"ok"]);auth[@"serverNonce"]=h[@"serverNonce"];[auth removeObjectForKey:@"processName"];
 BOOL canActivate=![mode isEqual:@"disabled-handle"];
 NSMutableDictionary *publication=[auth mutableCopy];publication[@"op"]=@"publish-live-display-v2";publication[@"revision"]=@1;publication[@"pseudonymKeyID"]=NSUUID.UUID.UUIDString;publication[@"rebindComplete"]=@YES;
 publication[@"items"]=@[@{@"clientRecordID":record,@"stableSessionPseudonym":[NSMutableData dataWithLength:32],@"ordinal":@0,@"avatarData":[NSData data],@"nickname":@"",@"selected":@NO,@"hasUnread":@NO,@"activationAvailable":@(canActivate)}];
 NSDictionary *published=send(105,publication);assert([published[@"status"]isEqual:@"ok"]);NSString *handle=published[@"mappings"][0][@"opaqueHandle"];
 __block NSUInteger oldCompletions=0;
 NSString *old=[MFPlatformQuickReplyTransport enqueueNotificationUnreadForBundleIdentifier:@"com.tencent.mqq" challengeIdentifier:challenge(5) hasUnread:YES timeToLive:3
  completion:^(__unused NSString *rid,__unused BOOL ack,__unused BOOL ok,__unused NSString *reason){oldCompletions++;}];assert(old);
 NSMutableDictionary *fetch=[auth mutableCopy];fetch[@"op"]=@"fetch";assert([send(102,fetch)[@"requestID"]isEqual:old]);
 MFPlatformQuickReplyActivationCompletion ignored=^(__unused NSString *rid,__unused BOOL ack,__unused BOOL ok,__unused NSString *why){};
 NSString *next=nil;
 if([mode isEqual:@"stale-handle"] || [mode isEqual:@"disabled-handle"] || [mode isEqual:@"valid-dock"]){
  next=[MFPlatformQuickReplyTransport enqueueActivationForBundleIdentifier:@"com.tencent.mqq" opaqueHandle:[mode isEqual:@"stale-handle"]?NSUUID.UUID.UUIDString:handle timeToLive:2 completion:ignored];
 }else{
  NSString *candidate=[mode isEqual:@"missing-challenge"]?NSUUID.UUID.UUIDString:challenge([mode isEqual:@"expiring-challenge"]?.6:5);
  if([mode isEqual:@"expiring-challenge"])pump(.18);
  if([mode isEqual:@"unavailable"]){publication[@"revision"]=@2;publication[@"rebindComplete"]=@NO;publication[@"items"]=@[];assert([send(105,publication)[@"status"]isEqual:@"ok"]);}
  next=[MFPlatformQuickReplyTransport enqueueNotificationActivationForBundleIdentifier:@"com.tencent.mqq" challengeIdentifier:candidate timeToLive:2 completion:ignored];
 }
 pump(.02);NSDictionary *after=send(102,fetch);
 if([mode hasPrefix:@"valid-"]){
  assert(next.length==36 && ![next isEqual:old] && oldCompletions==1 && [after[@"requestID"]isEqual:next]);
 }else{
  assert(next==nil && oldCompletions==0 && [after[@"requestID"]isEqual:old] &&
         "a rejected new user request must not destroy an admitted background unread lookup");
 }
 printf("PASS intent admission %s\n",mode.UTF8String);
}return 0;}
