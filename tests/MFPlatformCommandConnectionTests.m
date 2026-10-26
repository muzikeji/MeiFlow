#import "MFPlatformTransportHarness.h"
// A command fetched under one server session cannot be acknowledged under its
// replacement: SpringBoard's ready event makes the real client re-handshake,
// work issued before it keeps its slot until it completes and then drops its
// acknowledgement, and an unissued command never reaches the native handler.
static NSDictionary *command;
static NSMutableArray *nativeCalls,*acknowledgements;
static NSUInteger lookups,hellos;
static void(^heldActivation)(BOOL,NSString*);
static void(^heldLookup)(NSString*,NSString*);
static NSString *oldID,*oldHandle,*newID,*newHandle,*mode,*remoteNonce;
static NSDictionary *makeCommand(BOOL old,BOOL lookup,double ttl){
 return @{@"status":@"ok",@"hasCommand":@YES,@"requestID":old?oldID:newID,@"opaqueHandle":old?oldHandle:newHandle,
  @"commandKind":lookup?@"notification-lookup":@"activation",@"challengeKey":[NSMutableData dataWithLength:32],
  @"candidateTokens":@[[NSMutableData dataWithLength:32]],@"expiresAt":[NSDate dateWithTimeIntervalSinceNow:ttl]};
}
static void pump(void){MFTransportPump(.03);}
int main(int argc,const char**argv){@autoreleasepool{
 assert(argc==2);mode=@(argv[1]);BOOL during=[mode hasPrefix:@"during"],expired=[mode hasPrefix:@"expired"],current=[mode isEqual:@"current"],lookup=[mode hasSuffix:@"lookup"];
 oldID=NSUUID.UUID.UUIDString;newID=NSUUID.UUID.UUIDString;oldHandle=NSUUID.UUID.UUIDString;newHandle=NSUUID.UUID.UUIDString;
 remoteNonce=NSUUID.UUID.UUIDString;
 nativeCalls=[NSMutableArray new];acknowledgements=[NSMutableArray new];
 command=makeCommand(YES,lookup,expired?.01:3);
 MFTransportServer=^NSDictionary *(SInt32 message,NSDictionary *request){
  if(message==MFPlatformQuickReplyHelloMessageID){hellos++;return MFTransportHelloReply(request,remoteNonce);}
  if(message==MFPlatformQuickReplyFetchMessageID)return command?:@{@"status":@"ok",@"hasCommand":@NO};
  [acknowledgements addObject:[request copy]];
  if([request[@"requestID"]isEqual:command[@"requestID"]]){command=nil;return @{@"status":@"ok"};}
  return @{@"status":@"rejected"};
 };
 MFTransportStartClient(^(NSString *handle,void(^done)(BOOL,NSString*)){
  [nativeCalls addObject:handle];
  if(during&&[handle isEqual:oldHandle])heldActivation=[done copy];else done(YES,@"completed");
 },^(__unused NSData*k,__unused NSArray*t,void(^done)(NSString*,NSString*)){
  lookups++;if(during)heldLookup=[done copy];else done(nil,@"not-found");
 });
 assert(hellos==1);
 // Hold the App main queue while the real client fetch schedules native work.
 dispatch_sync(MFPlatformClientQueue,^{MFPlatformClientFetchCommand();});
 if(current){pump();MFTransportDrain();assert(nativeCalls.count==1&&acknowledgements.count==1);puts("PASS current command");return 0;}
 if(during)pump();
 if(expired)[NSThread sleepForTimeInterval:.03];
 if(!expired){
  // SpringBoard restarted: its ready event re-handshakes the client under a new server nonce.
  remoteNonce=NSUUID.UUID.UUIDString;MFPlatformServerReadyDarwinCallback(NULL,NULL,NULL,NULL,NULL);
  MFTransportDrain();assert(hellos==2 && [MFPlatformClientServerNonce isEqual:remoteNonce]);
 }
 dispatch_sync(MFPlatformClientQueue,^{command=makeCommand(NO,NO,3);MFPlatformClientFetchCommand();});
 if(during){
  pump();assert(nativeCalls.count==(lookup?0u:1u) && "issued native work must keep its slot until it completes");
  if(lookup)heldLookup(nil,@"not-found");else heldActivation(YES,@"completed");
 }
 for(NSUInteger i=0;i<8;i++){pump();MFTransportDrain();}
 assert(nativeCalls.count==((during&&!lookup)?2u:1u) && [nativeCalls.lastObject isEqual:newHandle] &&
        "an unissued command from a retired connection must not invoke the native handler");
 assert(lookups==((during&&lookup)?1u:0u));
 assert(acknowledgements.count==1 && [acknowledgements[0][@"requestID"]isEqual:newID] &&
        "old work cannot acknowledge under the replacement connection's authentication");
 assert(MFPlatformClientActiveRequestIdentifier==nil);
 printf("PASS command connection %s\n",mode.UTF8String);
}return 0;}
