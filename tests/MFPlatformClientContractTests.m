#import "MFPlatformTransportHarness.h"
// The client's wire contract on the real unit: what the hello and the
// authenticated requests carry, which port they go to, the process identity
// gate, the live-display publish (message, op, bounded retry, re-handshake,
// lookup drain) and the lookup answer normalization. These scenarios replace
// text pins on the unit's source.
static NSString *mode,*remoteNonce,*recordID,*lookupRequestID;
static NSMutableArray<NSDictionary *> *seen;
static NSUInteger hellos,fetches,publishes,publishFailuresLeft;
static BOOL publishRejects,publishSessionInvalidOnce,lookupReadyOnPublish;
static NSDictionary *pendingCommand,*lookupAck;
static NSString *answerRecord,*answerReason;
static NSSet *keysOf(NSDictionary *d){return [NSSet setWithArray:d.allKeys];}
static NSDictionary *firstRequest(SInt32 message){for(NSDictionary *e in seen)if([e[@"message"] intValue]==message)return e[@"request"];return nil;}
static NSDictionary *lastRequest(SInt32 message){NSDictionary *found=nil;for(NSDictionary *e in seen)if([e[@"message"] intValue]==message)found=e[@"request"];return found;}
static void pump(double s){MFTransportPump(s);}
int main(int argc,const char **argv){@autoreleasepool{
 assert(argc==2);mode=@(argv[1]);remoteNonce=NSUUID.UUID.UUIDString;seen=[NSMutableArray new];
 if([mode isEqual:@"process-gate"]){
  // The runner runs this mode from a copy of the binary not named after the platform's process.
  assert(![NSProcessInfo.processInfo.processName isEqual:@"QQ"]);
  assert(![MFPlatformQuickReplyTransport startClientWithProcessGeneration:NSUUID.UUID.UUIDString commandHandler:^(__unused NSString *h,__unused MFPlatformQuickReplyClientAcknowledgement ack){}] && "a process not named for its platform cannot start the client");
  assert(![MFPlatformQuickReplyTransport setClientNotificationIdentityHandler:^(__unused NSData *k,__unused NSArray *t,__unused MFPlatformQuickReplyClientNotificationIdentityCompletion c){}] && "nor install the identity resolver");
  puts("PASS client contract process-gate");return 0;
 }
 if([mode isEqual:@"identity-gate"]){
  assert(![MFPlatformQuickReplyTransport startClientWithProcessGeneration:@"not-a-uuid" commandHandler:^(__unused NSString *h,__unused MFPlatformQuickReplyClientAcknowledgement ack){}] && "the process generation must be a UUID");
  MFPlatformQuickReplyClientCommandHandler none=nil;
  assert(![MFPlatformQuickReplyTransport startClientWithProcessGeneration:NSUUID.UUID.UUIDString commandHandler:none] && "a client without a command handler cannot start");
  puts("PASS client contract identity-gate");return 0;
 }
 MFTransportServer=^NSDictionary *(SInt32 message,NSDictionary *req){
  [seen addObject:@{@"message":@(message),@"request":req}];
  if(message==MFPlatformQuickReplyHelloMessageID){hellos++;return MFTransportHelloReply(req,remoteNonce);}
  if(message==MFPlatformQuickReplyFetchMessageID){
   fetches++;
   if(![req[@"serverNonce"] isEqual:remoteNonce])return @{@"status":@"session-invalid"};
   NSDictionary *command=pendingCommand;pendingCommand=nil;
   return command?:@{@"status":@"ok",@"hasCommand":@NO};
  }
  if(message==MFPlatformQuickReplyLiveDisplayMessageID){
   publishes++;
   if(publishSessionInvalidOnce){publishSessionInvalidOnce=NO;remoteNonce=NSUUID.UUID.UUIDString;return @{@"status":@"session-invalid"};}
   if(publishFailuresLeft>0){publishFailuresLeft--;return nil;}
   if(publishRejects)return @{@"status":@"rejected"};
   NSMutableArray *mappings=[NSMutableArray new];
   for(NSDictionary *item in req[@"items"])[mappings addObject:@{@"clientRecordID":item[@"clientRecordID"],@"opaqueHandle":NSUUID.UUID.UUIDString}];
   return @{@"status":@"ok",@"mappings":mappings,@"notificationLookupReady":@(lookupReadyOnPublish)};
  }
  if(message==MFPlatformQuickReplyNotificationLookupAckMessageID){lookupAck=[req copy];return @{@"status":@"ok"};}
  abort();
 };
 MFTransportStartClient(^(__unused NSString *handle,MFPlatformQuickReplyClientAcknowledgement ack){ack(YES,@"completed");},
                        ^(__unused NSData *key,__unused NSArray *tokens,MFPlatformQuickReplyClientNotificationIdentityCompletion done){done(answerRecord,answerReason);});
 NSDictionary *hello=firstRequest(MFPlatformQuickReplyHelloMessageID);
 NSSet *tuple=[NSSet setWithArray:@[@"protocolVersion",@"op",@"platform",@"bundleIdentifier",@"processGeneration",@"clientNonce",@"serverNonce"]];
 if([mode isEqual:@"hello-schema"]){
  NSSet *expected=[NSSet setWithArray:@[@"protocolVersion",@"op",@"platform",@"bundleIdentifier",@"processName",@"processGeneration",@"clientNonce"]];
  assert([keysOf(hello) isEqualToSet:expected] && "the hello carries exactly the seven-key schema");
  assert([hello[@"op"] isEqual:@"hello"] && [hello[@"platform"] isEqual:@"qq"] && [hello[@"bundleIdentifier"] isEqual:@"com.tencent.mqq"] && [hello[@"processName"] isEqual:@"QQ"] && "the hello names the process exactly, never a version");
  assert([hello[@"protocolVersion"] isEqual:@1] && CFGetTypeID((__bridge CFTypeRef)hello[@"protocolVersion"])!=CFBooleanGetTypeID());
  assert([[NSUUID alloc] initWithUUIDString:hello[@"processGeneration"]]!=nil && [[NSUUID alloc] initWithUUIDString:hello[@"clientNonce"]]!=nil);
 } else if([mode isEqual:@"port"]){
  assert([MFTransportLastPort isEqual:(__bridge NSString *)MFPlatformQuickReplyQQPortName] && "the QQ client speaks to QQ's dedicated port");
  assert(![MFTransportLastPort isEqual:(__bridge NSString *)MFPlatformQuickReplyDouyinPortName] && ![MFTransportLastPort isEqual:(__bridge NSString *)MFPlatformQuickReplyWeChatPortName] && "the platforms do not share an endpoint");
 } else if([mode isEqual:@"authenticated-tuple"]){
  dispatch_sync(MFPlatformClientQueue,^{MFPlatformClientFetchCommand();});
  NSDictionary *fetch=firstRequest(MFPlatformQuickReplyFetchMessageID);
  assert([keysOf(fetch) isEqualToSet:tuple] && "an authenticated request carries exactly the tuple plus its op");
  assert([fetch[@"op"] isEqual:@"fetch"] && [fetch[@"serverNonce"] isEqual:remoteNonce] && [fetch[@"processGeneration"] isEqual:hello[@"processGeneration"]] && [fetch[@"clientNonce"] isEqual:hello[@"clientNonce"]] && [fetch[@"platform"] isEqual:@"qq"] && [fetch[@"bundleIdentifier"] isEqual:@"com.tencent.mqq"]);
 } else if([mode hasPrefix:@"publish"]){
  recordID=NSUUID.UUID.UUIDString;
  NSDictionary *item=@{@"clientRecordID":recordID,@"stableSessionPseudonym":[NSMutableData dataWithLength:32],@"ordinal":@0,@"avatarData":[NSData data],@"nickname":@"contract",@"selected":@NO,@"hasUnread":@NO,@"activationAvailable":@YES};
  if([mode isEqual:@"publish"]){publishFailuresLeft=1;lookupReadyOnPublish=YES;}
  if([mode isEqual:@"publish-session-invalid"])publishSessionInvalidOnce=YES;
  if([mode isEqual:@"publish-exhausted"])publishFailuresLeft=99;
  if([mode isEqual:@"publish-rejected"])publishRejects=YES;
  __block BOOL completed=NO,accepted=NO;__block NSArray *mappings=nil;__block NSString *reason=nil;
  BOOL queued=[MFPlatformQuickReplyTransport publishLiveDisplayItems:@[item] pseudonymKeyID:NSUUID.UUID.UUIDString revision:1 completion:^(BOOL a,NSArray *m,NSString *r){completed=YES;accepted=a;mappings=m;reason=r;}];
  assert(queued);pump(1.6);MFTransportDrain();pump(.05);
  NSDictionary *publish=firstRequest(MFPlatformQuickReplyLiveDisplayMessageID);
  assert(MFPlatformQuickReplyLiveDisplayMessageID==105 && [publish[@"op"] isEqual:@"publish-live-display-v2"] && "the live display goes out as message 105, op publish-live-display-v2");
  assert(([keysOf(publish) isEqualToSet:[tuple setByAddingObjectsFromArray:@[@"pseudonymKeyID",@"revision",@"rebindComplete",@"items"]]] && [publish[@"revision"] isEqual:@1] && [publish[@"rebindComplete"] isEqual:@YES] && [publish[@"items"] count]==1));
  if([mode isEqual:@"publish"]){
   assert(completed && accepted && mappings.count==1 && [mappings[0][@"clientRecordID"] isEqual:recordID] && [reason isEqual:@"accepted"] && publishes==2 && "a lost publish reply is retried, not dropped");
   assert(fetches==1 && "an accepted publication that resumes a lookup drains it at once");
  } else if([mode isEqual:@"publish-session-invalid"]){
   assert(completed && accepted && publishes==2 && hellos==2 && [lastRequest(MFPlatformQuickReplyLiveDisplayMessageID)[@"serverNonce"] isEqual:remoteNonce] && "session-invalid re-handshakes before the retry");
  } else if([mode isEqual:@"publish-exhausted"]){
   assert(completed && !accepted && mappings.count==0 && [reason isEqual:@"transport-exhausted"] && publishes==4 && "the retry budget is four attempts");
  } else {
   assert(completed && !accepted && [reason isEqual:@"rejected"] && publishes==4 && "a rejection is reported after the retry budget");
  }
  if(![mode isEqual:@"publish"])assert(fetches==0);
 } else if([mode hasPrefix:@"lookup-"]){
  lookupRequestID=NSUUID.UUID.UUIDString;
  pendingCommand=@{@"status":@"ok",@"hasCommand":@YES,@"requestID":lookupRequestID,@"commandKind":@"notification-lookup",@"challengeKey":[NSMutableData dataWithLength:32],@"candidateTokens":@[[NSMutableData dataWithLength:32]],@"expiresAt":[NSDate dateWithTimeIntervalSinceNow:4]};
  NSString *matchedRecord=NSUUID.UUID.UUIDString;
  NSDictionary *cases=@{
   @"lookup-not-found":@[@"",@"not-found",@"",@"not-found"],
   @"lookup-not-ready":@[@"",@"not-ready",@"",@"not-ready"],
   @"lookup-unknown-reason":@[@"",@"whatever",@"",@"not-ready"],
   @"lookup-matched":@[matchedRecord,@"matched",matchedRecord,@"matched"],
   @"lookup-matched-bad-record":@[@"abc",@"matched",@"",@"not-ready"],
   @"lookup-ambiguous":@[@"",@"ambiguous",@"",@"ambiguous"]};
  NSArray *c=cases[mode];assert(c!=nil);
  answerRecord=[c[0] length]?c[0]:nil;answerReason=c[1];
  dispatch_async(MFPlatformClientQueue,^{MFPlatformClientFetchCommand();});pump(.15);MFTransportDrain();pump(.05);
  assert(lookupAck!=nil && [lookupAck[@"op"] isEqual:@"notification-lookup-ack"] && [lookupAck[@"requestID"] isEqual:lookupRequestID]);
  assert(([keysOf(lookupAck) isEqualToSet:[tuple setByAddingObjectsFromArray:@[@"requestID",@"clientRecordID",@"reasonCode"]]]));
  assert([lookupAck[@"clientRecordID"] isEqual:c[2]] && [lookupAck[@"reasonCode"] isEqual:c[3]] && "the lookup answer is normalized before it crosses IPC");
  assert(MFPlatformClientActiveRequestIdentifier==nil && fetches==1);
 } else abort();
 printf("PASS client contract %s\n",mode.UTF8String);
}return 0;}
