#import "MFPlatformTransportHarness.h"
// Command drain on the real client: a busy client defers the next fetch
// instead of abandoning it, a duplicate native callback releases nothing, and
// a lost first acknowledgement cannot execute the same command twice.
// These scenarios keep a valid session: a second hello fails the test.
static NSDictionary *serverCommand,*secondCommand;
static NSUInteger hellos,fetches,handled,lookupHandled;
static NSString *mode,*firstID,*secondID,*firstHandle,*secondHandle;
static BOOL firstAckLost;
static NSDictionary *serve(SInt32 message,NSDictionary *request){
 if(message==MFPlatformQuickReplyHelloMessageID){hellos++;assert(hellos==1 && "these scenarios keep a valid session");return MFTransportHelloReply(request,NSUUID.UUID.UUIDString);}
 if(message==MFPlatformQuickReplyFetchMessageID){
  fetches++;
  return serverCommand ?: @{@"status":@"ok",@"hasCommand":@NO};
 }
 if(message==MFPlatformQuickReplyNotificationLookupAckMessageID && [mode isEqual:@"lookup-conversion"]){
  serverCommand=secondCommand;
  return @{@"status":@"ok",@"nextCommand":@"activation"};
 }
 if([mode isEqual:@"ack-lost"] && !firstAckLost && [request[@"requestID"] isEqual:firstID]){
  firstAckLost=YES;
  return nil; // Server still exposes A; a local drain cannot execute A twice.
 }
 if([serverCommand[@"requestID"] isEqual:request[@"requestID"]]){
  serverCommand=([mode isEqual:@"ack-lost"] && [request[@"requestID"] isEqual:firstID]) ? secondCommand : nil;
  return @{@"status":@"ok"};
 }
 return @{@"status":@"rejected"}; // A expired on the server while its native callback was pending.
}

static void finishAfterSecondAck(void) {
 dispatch_async(MFPlatformClientQueue, ^{
  assert(MFPlatformClientActiveRequestIdentifier==nil);
  assert(serverCommand==nil);
  assert(handled+lookupHandled==2);
  assert(fetches==2);
  printf("PASS platform command drain %s\n",mode.UTF8String);
  exit(0);
 });
}

static void issueWhileBusy(void (^completeFirst)(void)) {
 dispatch_async(MFPlatformClientQueue, ^{
  if (![mode isEqual:@"ack-lost"]) serverCommand=secondCommand;
  MFPlatformClientFetchCommand();
  assert(fetches==1 && "busy client must not fetch and abandon the next command");
  completeFirst();
 });
}

int main(int argc,const char **argv) { @autoreleasepool {
 assert(argc==2);mode=[NSString stringWithUTF8String:argv[1]];
 BOOL lookup=[mode hasPrefix:@"lookup"];
 firstID=NSUUID.UUID.UUIDString;secondID=[mode isEqual:@"lookup-conversion"]?firstID:NSUUID.UUID.UUIDString;
 firstHandle=NSUUID.UUID.UUIDString;secondHandle=NSUUID.UUID.UUIDString;
 serverCommand=@{@"status":@"ok",@"hasCommand":@YES,@"requestID":firstID,
  @"commandKind":lookup?@"notification-lookup":@"activation",@"opaqueHandle":firstHandle,
  @"challengeKey":[NSMutableData dataWithLength:32],@"candidateTokens":@[[NSMutableData dataWithLength:32]],
  @"expiresAt":[NSDate dateWithTimeIntervalSinceNow:4]};
 secondCommand=@{@"status":@"ok",@"hasCommand":@YES,@"requestID":secondID,
  @"commandKind":@"activation",@"opaqueHandle":secondHandle,@"expiresAt":[NSDate dateWithTimeIntervalSinceNow:4]};
 MFTransportServer=^NSDictionary *(SInt32 message,NSDictionary *request){return serve(message,request);};
 MFTransportStartClient(^(NSString *handle,void(^completion)(BOOL,NSString *)) {
  handled++;
  if ([handle isEqual:secondHandle]) {
   completion(YES,@"completed");
   completion(YES,@"duplicate"); // A duplicate callback cannot release or fetch another command.
   finishAfterSecondAck();
   return;
  }
  assert(!lookup && [handle isEqual:firstHandle] && handled==1);
  issueWhileBusy(^{completion(YES,@"completed");});
 },^(NSData *key,NSArray *tokens,void(^completion)(NSString*,NSString*)) {
  assert(key.length==32 && tokens.count==1);lookupHandled++;
  if ([mode isEqual:@"lookup-conversion"]) completion(NSUUID.UUID.UUIDString,@"matched");
  else issueWhileBusy(^{completion(nil,@"not-found");});
 });
 dispatch_async(MFPlatformClientQueue, ^{ MFPlatformClientFetchCommand(); });
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
  fprintf(stderr,"FAIL command drain did not reach the second handler\n");exit(1);
 });
 [NSRunLoop.mainRunLoop run];
} }
