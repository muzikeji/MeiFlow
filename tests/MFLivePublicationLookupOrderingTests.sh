#!/bin/sh
# Real publication attempt + WeChat completion; only IPC/fetch boundary is spied.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_ORDER_TMP=$(mktemp -d /private/tmp/mf-live-publication-order.XXXXXX)
trap 'rm -rf "$MF_ORDER_TMP"' EXIT HUP INT TERM
python3 - "$MF_PROJECT_DIR" "$MF_ORDER_TMP/order.m" <<'PY'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:])
# 2026-11-25 audit D24: wire header, server, client.
transport=''.join((root/'QuickReply/Shared'/name).read_text() for name in ('MFPlatformQuickReplyTransportWire.h','MFPlatformQuickReplyTransport.m','MFPlatformQuickReplyTransportClient.m'))
a=transport.index('static void MFPlatformClientPublishLiveDisplayAttempt(',transport.index('static void MFPlatformClientPublishLiveDisplayAttempt(')+1)
b=transport.index('static NSDictionary *MFPlatformClientAuthenticatedRequest(NSString *op,',a)
attempt=transport[a:b]
producer=(root/'QuickReply/WeChat/MFWeChatLiveDisplayProducer.m').read_text()
a=producer.index('        completion:^(BOOL accepted,',producer.index('publishLiveDisplayItems:items'))
b=producer.index('    }];',a)
completion=producer[a:b].replace('        completion:','',1)+'    }'
helper=''
needle='static NSDictionary<NSString *, id> *MFWeChatLiveContactsByHandle('
if needle in producer:
 a=producer.index(needle);b=producer.index('\n}\n',a)+3;helper=producer[a:b]
header=r'''#import <Foundation/Foundation.h>
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#import <dispatch/dispatch.h>
#include <assert.h>
typedef void (^MFPlatformQuickReplyLiveDisplayCompletion)(BOOL,NSArray<NSDictionary<NSString *,NSString *> *> *,NSString *);
static NSUInteger const MFPlatformQuickReplyMaximumClientAttempts=4;
static SInt32 const MFPlatformQuickReplyLiveDisplayMessageID=105;
static CFIndex const MFPlatformQuickReplyMaximumWireBytes=1048576;
static dispatch_queue_t MFPlatformClientQueue;
static NSString *MFPlatformClientServerNonce;
static NSDictionary *reply;
static BOOL queueDarwinFetch,expectInstalled;
static NSUInteger fetchCalls,completionCalls;
@interface MFPlatformQuickReplyTransport : NSObject @end
@implementation MFPlatformQuickReplyTransport @end
@interface Producer : NSObject
@property uint64_t revision;
@property uint64_t inventoryEpoch;
@property BOOL publishInFlight;
@property BOOL lastPublishedInventoryAvailable;
@property BOOL lastPublicationConfirmed;
@property(copy) NSArray *lastPublishedItems,*lastPublishedMappings;
@property(copy) NSDictionary *contactsByHandle;
@property(strong) id routeManagerProxy;
@property(copy) NSString *appliedSelectionToken;
@property(copy) NSArray *notificationIdentityRecords;
- (void)drainPendingInventory;
- (void)drainSelectionDelta;
- (MFPlatformQuickReplyLiveDisplayCompletion)publicationCompletionForItems:(NSArray *)items;
@end
static Producer *currentProducer;
@implementation Producer
- (void)drainPendingInventory {}
- (void)drainSelectionDelta {}
- (MFPlatformQuickReplyLiveDisplayCompletion)publicationCompletionForItems:(NSArray *)items {
 NSString *recordID=items[0][@"clientRecordID"];
 NSDictionary *capturedContactsByRecordID=@{recordID:[NSObject new]};
 NSArray *capturedIdentityRecords=@[@{@"clientRecordID":recordID}];
 id capturedRouteManagerProxy=[NSObject new];
 NSString *capturedSelectionToken=recordID;
 uint64_t revision=1,inventoryEpoch=1;
 BOOL inventoryAvailable=YES,routeReady=YES;
 __weak typeof(self) weakSelf=self;
 return '''
footer=r''';
}
@end
static BOOL MFPlatformIsUUID(id value) {
 return [value isKindOfClass:NSString.class] && [[NSUUID alloc]initWithUUIDString:value]!=nil;
}
static BOOL MFPlatformIsBoolean(id value) {
 return value!=nil && CFGetTypeID((__bridge CFTypeRef)value)==CFBooleanGetTypeID();
}
static BOOL MFPlatformDictionaryHasExactlyKeys(NSDictionary *value,NSArray *keys) {
 return [value isKindOfClass:NSDictionary.class] && [[NSSet setWithArray:value.allKeys]isEqual:[NSSet setWithArray:keys]];
}
static BOOL MFPlatformClientHandshake(void) { return YES; }
static NSDictionary *MFPlatformClientAuthenticatedRequest(NSString *op,NSDictionary *payload) {
 assert([op isEqual:@"publish-live-display-v2"]); return payload;
}
static NSTimeInterval MFPlatformClientRetryDelay(NSUInteger attempt) { (void)attempt; return 0.01; }
static void MFPlatformClientFetchCommand(void) {
 // Real Fetch queues the App identity handler on main. Its identity table
 // and publication callback below are the production producer's actual ones.
 dispatch_async(dispatch_get_main_queue(), ^{
   fetchCalls++;
   assert(completionCalls==1 && "lookup must run after exactly one producer completion");
   BOOL installed=currentProducer.notificationIdentityRecords.count==1 && currentProducer.contactsByHandle.count==1;
   assert(installed==expectInstalled && "current records must precede lookup; stale epoch must remain unavailable");
 });
}
static NSDictionary *MFPlatformClientSend(SInt32 messageID,NSDictionary *request,CFIndex requestLimit,CFIndex responseLimit) {
 (void)request;(void)requestLimit;(void)responseLimit;
 assert(messageID==MFPlatformQuickReplyLiveDisplayMessageID);
 if(queueDarwinFetch) {
   // Darwin arrives during the synchronous publication IPC and is already
   // queued behind this attempt before completion is delivered on main.
   queueDarwinFetch=NO;
   dispatch_async(MFPlatformClientQueue, ^{MFPlatformClientFetchCommand();});
 }
 return reply;
}
'''
main=r'''
int main(int argc,const char **argv) { @autoreleasepool {
 assert(argc==2);
 NSString *name=[NSString stringWithUTF8String:argv[1]];
 BOOL darwin=[name isEqual:@"darwin"]||[name isEqual:@"both"];
 BOOL direct=[name isEqual:@"direct"]||[name isEqual:@"both"]||[name isEqual:@"stale"];
 BOOL malformedReady=[name isEqual:@"malformed-ready"];
 expectInstalled=![name isEqual:@"stale"];
 queueDarwinFetch=darwin;
 currentProducer=[Producer new];currentProducer.revision=1;
 currentProducer.inventoryEpoch=expectInstalled?1:2;
 currentProducer.publishInFlight=YES;
 currentProducer.contactsByHandle=@{};currentProducer.notificationIdentityRecords=@[];
 NSString *recordID=NSUUID.UUID.UUIDString,*handle=NSUUID.UUID.UUIDString;
 NSArray *items=@[@{@"clientRecordID":recordID}];
 reply=@{@"status":@"ok",@"notificationLookupReady":malformedReady?(id)@"YES":@(direct),
    @"mappings":@[@{@"clientRecordID":recordID,@"opaqueHandle":handle}]};
 MFPlatformQuickReplyLiveDisplayCompletion producerCompletion=[currentProducer publicationCompletionForItems:items];
 MFPlatformQuickReplyLiveDisplayCompletion observer=^(BOOL accepted,NSArray *mappings,NSString *reason){
   assert(NSThread.isMainThread);completionCalls++;
   producerCompletion(accepted,mappings,reason);
 };
 MFPlatformClientQueue=dispatch_queue_create("test.live-client",DISPATCH_QUEUE_SERIAL);
 dispatch_async(MFPlatformClientQueue, ^{
   MFPlatformClientPublishLiveDisplayAttempt(items,NSUUID.UUID.UUIDString,1,YES,observer,0);
   // Main/client/main barriers drain the existing queued Darwin fetch and
   // either legal direct-fetch placement without timers or timing guesses.
   dispatch_async(dispatch_get_main_queue(), ^{
     dispatch_async(MFPlatformClientQueue, ^{
       dispatch_async(dispatch_get_main_queue(), ^{
         assert(completionCalls==1);
         assert(fetchCalls==(NSUInteger)(direct+darwin));
         assert((currentProducer.notificationIdentityRecords.count==1)==expectInstalled);
         printf("PASS publication lookup ordering %s\n",name.UTF8String);exit(0);
       });
     });
   });
 });
 [NSRunLoop.mainRunLoop run];
} }
'''
header=header.replace('#import <dispatch/dispatch.h>','#import <dispatch/dispatch.h>\n'+helper)
out.write_text(header+completion+footer+attempt+main)
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    "$MF_ORDER_TMP/order.m" -o "$MF_ORDER_TMP/order"
for MF_ORDER_CASE in direct darwin both false-ready malformed-ready stale; do
    "$MF_ORDER_TMP/order" "$MF_ORDER_CASE"
done
