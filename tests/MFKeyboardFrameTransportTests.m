#import <Foundation/Foundation.h>
#include <assert.h>
// The real bridge core is included (its statics are the test's state); only
// the CFMessagePort to SpringBoard is faked, so the keyboard frame packet is
// captured exactly as the real `+publishKeyboardFrameDictionary:` puts it on
// the wire, and SpringBoard's acceptance runs on that same packet.
static CFMessagePortRef testRemote(CFAllocatorRef allocator,CFStringRef name);
static SInt32 testSend(CFMessagePortRef port,SInt32 message,CFDataRef data,CFTimeInterval sendTimeout,CFTimeInterval recvTimeout,CFStringRef mode,CFDataRef *reply);
#define CFMessagePortCreateRemote testRemote
#define CFMessagePortSendRequest testSend
#import "Runtime/MFInterprocessBridgeCore.m"
#undef CFMessagePortCreateRemote
#undef CFMessagePortSendRequest
static NSDictionary *wirePacket;
static CFMessagePortRef testRemote(CFAllocatorRef allocator,CFStringRef name){(void)allocator;return (CFMessagePortRef)CFRetain(name);}
static SInt32 testSend(CFMessagePortRef port,SInt32 message,CFDataRef data,CFTimeInterval a,CFTimeInterval b,CFStringRef mode,CFDataRef *reply){
 (void)port;(void)a;(void)b;(void)mode;
 assert(message==MFBridgePublishKeyboardFrameMessageID && reply==NULL && "the keyboard frame is a one-way publish");
 wirePacket=[NSPropertyListSerialization propertyListWithData:(__bridge NSData *)data options:0 format:NULL error:NULL];
 return kCFMessagePortSuccess;
}
static NSDictionary *wire(NSDictionary *frameDictionary){
 wirePacket=nil;
 [MFInterprocessBridgeCore publishKeyboardFrameDictionary:frameDictionary];
 dispatch_sync(MFBridgePort().clientStateQueue,^{});
 assert(wirePacket!=nil && "the real publish must reach the port");
 return wirePacket;
}
int main(void){@autoreleasepool{
 MFBridgePort().clientProfileApplied=YES; // libSandy does not exist on macOS.
 NSDate *now=[NSDate date];
 NSDictionary *state=@{@"active":@YES,@"bundleIdentifier":@"app",@"sceneIdentifier":@"scene",@"serverIdentifier":@"server",@"generation":@7};
 NSMutableDictionary *frame=[@{@"bundleIdentifier":@"app",@"sceneIdentifier":@"scene",@"serverIdentifier":@"server",@"generation":@7,@"visible":@YES,@"x":@0,@"y":@573.6666667,@"width":@393,@"height":@278.3333333,@"duration":@.25,@"curve":@7,@"capturedAt":now,@"frameCoordinateSpace":@"client-keyboard-reference-v1",@"referenceWidth":@393,@"referenceHeight":@852,@"unrelated":@"discard"} mutableCopy];
 NSDictionary *packet=wire(frame);
 assert([packet[@"frameCoordinateSpace"] isEqual:@"client-keyboard-reference-v1"]);
 assert([packet[@"referenceWidth"] isEqual:@393]&&[packet[@"referenceHeight"] isEqual:@852]);
 assert(!packet[@"unrelated"]);
 NSDictionary *accepted=MFInterprocessAcceptedKeyboardFrameCandidate(packet,state,now);
 assert([accepted[@"frameCoordinateSpace"] isEqual:@"client-keyboard-reference-v1"]&&[accepted[@"referenceHeight"] isEqual:@852]);
 frame[@"generation"]=@6;assert(!MFInterprocessAcceptedKeyboardFrameCandidate(wire(frame),state,now));
 puts("MFKeyboardFrameTransportTests passed: actual outbound whitelist, binary serialization, exact-owner acceptance, reference preservation, stale rejection");
}}
