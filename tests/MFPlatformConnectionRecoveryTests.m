#import "MFPlatformTransportHarness.h"
// Connection recovery on the real client: hello retries are bounded, a
// re-handshake neither releases an issued native slot nor erases the
// authentication of a sealed result, and producers hear only real changes.
static NSString *mode,*remoteNonce;
static NSDictionary *pendingCommand;
static NSMutableArray *ackNonces;
static NSUInteger hellos,fetches,changes;
static BOOL offline;
static void(^heldActivation)(BOOL,NSString*);
@interface ConnectionObserver:NSObject
@property NSUInteger calls;
- (void)connectionChanged:(NSNotification*)notification;
@end
@implementation ConnectionObserver
- (void)connectionChanged:(NSNotification*)notification {assert(![notification.userInfo[@"initialConnection"] boolValue]);self.calls++;}
@end
static void pump(double seconds){MFTransportPump(seconds);}
// Fetches an activation the native handler holds: the real client keeps its slot.
static NSString *issueHeldActivation(void){
 NSString *requestID=NSUUID.UUID.UUIDString;
 pendingCommand=@{@"status":@"ok",@"hasCommand":@YES,@"requestID":requestID,@"commandKind":@"activation",
  @"opaqueHandle":NSUUID.UUID.UUIDString,@"expiresAt":[NSDate dateWithTimeIntervalSinceNow:4]};
 dispatch_sync(MFPlatformClientQueue,^{MFPlatformClientFetchCommand();});pump(.01);
 assert(heldActivation!=nil && [MFPlatformClientActiveRequestIdentifier isEqual:requestID]);
 return requestID;
}
int main(int argc,const char **argv){@autoreleasepool{
 assert(argc==2);mode=@(argv[1]);
 remoteNonce=NSUUID.UUID.UUIDString;ackNonces=[NSMutableArray new];
 id observer=[NSNotificationCenter.defaultCenter addObserverForName:MFPlatformQuickReplyClientConnectionDidChangeNotification object:nil queue:nil usingBlock:^(__unused NSNotification*n){assert(NSThread.isMainThread);changes++;}];
 MFTransportServer=^NSDictionary *(SInt32 message,NSDictionary *request){
  if(message==MFPlatformQuickReplyHelloMessageID){hellos++;if(offline)return nil;return MFTransportHelloReply(request,remoteNonce);}
  if(message==MFPlatformQuickReplyFetchMessageID){
   fetches++;
   if(![request[@"serverNonce"] isEqual:remoteNonce])return @{@"status":@"session-invalid"};
   NSDictionary *command=pendingCommand;pendingCommand=nil;
   return command ?: @{@"status":@"ok",@"hasCommand":@NO};
  }
  assert(message==MFPlatformQuickReplyAckMessageID);
  [ackNonces addObject:request[@"serverNonce"] ?: @""];
  return offline?nil:@{@"status":@"ok"};
 };
 MFTransportStartClient(^(__unused NSString *handle,void(^done)(BOOL,NSString*)){heldActivation=[done copy];},nil);
 pump(.01);assert(hellos==1 && changes==1);changes=0;
 if([mode isEqual:@"same-server"]){
  [MFPlatformQuickReplyTransport revalidateClientConnection:nil];pump(.03);
  assert(hellos==2 && changes==0);
 }else if([mode isEqual:@"fetch-invalid"]){
  remoteNonce=NSUUID.UUID.UUIDString;dispatch_async(MFPlatformClientQueue,^{MFPlatformClientFetchCommand();});pump(.10);
  assert(hellos==2 && changes==1 && [MFPlatformClientServerNonce isEqual:remoteNonce] && "an invalid fetch must recover the cached handshake and notify producers");
 }else if([mode isEqual:@"revalidation-preserves-auth"]){
  NSString *established=MFPlatformClientServerNonce;issueHeldActivation();offline=YES;
  [MFPlatformQuickReplyTransport revalidateClientConnection:nil];pump(.03);
  heldActivation(YES,@"completed");pump(.05);
  assert(ackNonces.count>=1 && [ackNonces[0] isEqual:established] && "an uncertain hello cannot erase authentication for an existing native result");
 }else if([mode isEqual:@"active-command"]){
  NSString *active=issueHeldActivation();remoteNonce=NSUUID.UUID.UUIDString;
  [MFPlatformQuickReplyTransport revalidateClientConnection:nil];pump(.04);
  assert([MFPlatformClientActiveRequestIdentifier isEqual:active] && changes==1 && "reconnect cannot release an already issued native activation slot");
 }else if([mode isEqual:@"bounded-offline"]){
  offline=YES;remoteNonce=NSUUID.UUID.UUIDString;
  for(NSUInteger i=0;i<8;i++)[MFPlatformQuickReplyTransport revalidateClientConnection:nil];pump(1.35);
  assert(hellos==5 && changes==0);pump(.15);assert(hellos==5);
  offline=NO;[MFPlatformQuickReplyTransport revalidateClientConnection:nil];pump(.03);assert(hellos==6 && changes==1);
 }else if([mode isEqual:@"observer-wiring"]){
  ConnectionObserver *consumer=[ConnectionObserver new];
  [MFPlatformQuickReplyTransport observeClientConnectionChangesForObserver:consumer selector:@selector(connectionChanged:) foregroundNotificationName:@"test-foreground"];
  [NSNotificationCenter.defaultCenter postNotificationName:@"test-foreground" object:nil];pump(.03);
  assert(hellos==2 && consumer.calls==0);
  remoteNonce=NSUUID.UUID.UUIDString;
  [NSNotificationCenter.defaultCenter postNotificationName:@"test-foreground" object:nil];pump(.03);
  assert(hellos==3 && consumer.calls==1);[NSNotificationCenter.defaultCenter removeObserver:consumer];
 }else if([mode isEqual:@"restart-event"]){
  remoteNonce=NSUUID.UUID.UUIDString;MFPlatformServerReadyDarwinCallback(NULL,NULL,NULL,NULL,NULL);pump(.03);
  assert(hellos==2 && changes==1 && [MFPlatformClientServerNonce isEqual:remoteNonce]);
  [MFPlatformQuickReplyTransport revalidateClientConnection:nil];pump(.03);assert(changes==1);
 }else abort();
 [NSNotificationCenter.defaultCenter removeObserver:observer];printf("PASS connection recovery %s\n",mode.UTF8String);
}return 0;}
