#import "MFPlatformTransportHarness.h"
// Acknowledgement recovery on the real client: the native handler runs once;
// only its sealed result is retried, within the server-issued lifetime.
// These scenarios keep a valid session: a second hello fails the test.
static NSDictionary *serverCommand,*firstCommand,*activationPayload,*lookupPayload;
static NSString *mode,*requestID,*handle,*recordID;
static NSUInteger hellos,nativeCalls,lookupCalls,activationAttempts,lookupAttempts;
static BOOL completed,remoteSuccess;
static NSDictionary *serve(SInt32 message,NSDictionary *request){
 if(message==MFPlatformQuickReplyHelloMessageID){hellos++;assert(hellos==1 && "these scenarios keep a valid session");return MFTransportHelloReply(request,NSUUID.UUID.UUIDString);}
 if(message==MFPlatformQuickReplyFetchMessageID)return serverCommand ?: @{@"status":@"ok",@"hasCommand":@NO};
 assert([request[@"requestID"] isEqual:requestID]);
 if(message==MFPlatformQuickReplyNotificationLookupAckMessageID){
  lookupAttempts++;
  if(!lookupPayload)lookupPayload=[request copy];else assert([lookupPayload isEqual:request] && "lookup ACK retries must retain exact result and authentication");
  if([mode isEqual:@"lookup-permanent-failure"])return nil;
  if([mode isEqual:@"lookup-reply-loss"]){
   if(lookupAttempts==1){NSMutableDictionary *next=[firstCommand mutableCopy];next[@"commandKind"]=@"activation";serverCommand=next;return nil;}
   return @{@"status":@"rejected"}; // The first ACK already advanced the server phase.
  }
  if(lookupAttempts==1)return nil;
  NSMutableDictionary *next=[firstCommand mutableCopy];next[@"commandKind"]=@"activation";serverCommand=next;
  return @{@"status":@"ok",@"nextCommand":@"activation"};
 }
 assert(message==MFPlatformQuickReplyAckMessageID);
 activationAttempts++;
 if(!activationPayload)activationPayload=[request copy];else assert([activationPayload isEqual:request] && "activation retries must preserve the exact native result");
 if([mode isEqual:@"explicit-rejection"])return @{@"status":@"rejected"};
 if([mode isEqual:@"permanent-failure"] || [mode isEqual:@"expired"])return nil;
 if(([mode isEqual:@"activation-loss"] || [mode isEqual:@"negative-loss"]) && activationAttempts==1)return nil;
 if([mode isEqual:@"activation-replay"] && activationAttempts<=3)return nil;
 completed=YES;remoteSuccess=[request[@"success"] boolValue];serverCommand=nil;return @{@"status":@"ok"};
}
int main(int argc,const char **argv){@autoreleasepool{
 assert(argc==2);mode=@(argv[1]);
 assert(([@[@"activation-loss",@"lookup-loss",@"lookup-reply-loss",@"lookup-permanent-failure",@"negative-loss",@"activation-replay",@"permanent-failure",@"explicit-rejection",@"expired"] containsObject:mode]));
 requestID=NSUUID.UUID.UUIDString;handle=NSUUID.UUID.UUIDString;recordID=NSUUID.UUID.UUIDString;
 serverCommand=@{@"status":@"ok",@"hasCommand":@YES,@"requestID":requestID,@"opaqueHandle":handle,
  @"commandKind":[mode hasPrefix:@"lookup-"]?@"notification-lookup":@"activation",
  @"challengeKey":[NSMutableData dataWithLength:32],@"candidateTokens":@[[NSMutableData dataWithLength:32]],
  @"expiresAt":[NSDate dateWithTimeIntervalSinceNow:[mode isEqual:@"expired"]?0.15:4]};
 firstCommand=serverCommand;
 MFTransportServer=^NSDictionary *(SInt32 message,NSDictionary *request){return serve(message,request);};
 MFTransportStartClient(^(NSString *h,void(^ack)(BOOL,NSString*)){
  assert([h isEqual:handle]);nativeCalls++;assert(nativeCalls==1 && "native activation must never be repeated to recover an ACK");
  ack(![mode isEqual:@"negative-loss"],@"native-failed");ack(YES,@"duplicate");
 },^(NSData *key,NSArray *tokens,void(^ack)(NSString*,NSString*)){
  (void)key;(void)tokens;lookupCalls++;ack(recordID,@"matched");
 });
 dispatch_async(MFPlatformClientQueue,^{MFPlatformClientFetchCommand();});
 if([mode isEqual:@"activation-replay"]){
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.4*NSEC_PER_SEC)),MFPlatformClientQueue,^{
   assert(activationAttempts==3 && nativeCalls==1 && MFPlatformClientActiveRequestIdentifier==nil);
   MFPlatformClientFetchCommand(); // A fresh server redelivery must replay only the sealed result.
  });
 }
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.75*NSEC_PER_SEC)),MFPlatformClientQueue,^{
  assert(MFPlatformClientActiveRequestIdentifier==nil);
  if([mode isEqual:@"lookup-permanent-failure"])assert(lookupCalls==2 && lookupAttempts==6 && nativeCalls==0 && !completed);
  else if([mode isEqual:@"permanent-failure"])assert(activationAttempts==3 && nativeCalls==1 && !completed);
  else if([mode isEqual:@"explicit-rejection"])assert(activationAttempts==1 && !completed);
  else if([mode isEqual:@"expired"])assert(activationAttempts>=1 && activationAttempts<=2 && !completed);
  else {
   assert(completed && serverCommand==nil && nativeCalls==1 && "native result must reach the server after transient ACK loss");
   assert(remoteSuccess==![mode isEqual:@"negative-loss"]);
   if([mode hasPrefix:@"lookup-"])assert(lookupCalls==1 && lookupAttempts==2 && activationAttempts==1);
   else assert(activationAttempts==([mode isEqual:@"activation-replay"]?4u:2u));
  }
  printf("PASS acknowledgement recovery %s\n",mode.UTF8String);exit(0);
 });
 [NSRunLoop.mainRunLoop run];
}return 0;}
