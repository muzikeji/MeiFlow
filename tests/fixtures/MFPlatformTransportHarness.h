// Links the real QuickReply/Shared/MFPlatformQuickReplyTransport.m into a
// Foundation test binary. Only the two CFMessagePort primitives the client
// uses to reach SpringBoard are replaced: the test supplies the SpringBoard
// side as MFTransportServer, and every request still goes through the unit's
// own encoding, size limits, hello / authentication tuple and reply decoding.
// The binary is a QQ client process -- the runner names it `QQ` and embeds
// tests/fixtures/MFPlatformTransportHost.plist as its Info.plist -- so the
// unit's own configuration and `+startClientWithProcessGeneration:` apply.
// The harness writes one unit static, MFPlatformClientProfileApplied
// (libSandy does not exist on macOS). Compile with -I <repository root>.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <assert.h>

typedef NSDictionary *(^MFTransportServerBlock)(SInt32 messageID,
                                                NSDictionary *request);
// The SpringBoard side. nil means the port did not answer (timeout).
static MFTransportServerBlock MFTransportServer;
// The port name the last request went to (the client's own constant).
static NSString *MFTransportLastPort;

static CFMessagePortRef MFTransportCreateRemote(CFAllocatorRef allocator,
                                                CFStringRef name) {
    (void)allocator;
    return (CFMessagePortRef)CFRetain(name);
}

static SInt32 MFTransportSendRequest(CFMessagePortRef remote, SInt32 messageID,
                                     CFDataRef data, CFTimeInterval sendTimeout,
                                     CFTimeInterval receiveTimeout,
                                     CFStringRef replyMode, CFDataRef *reply) {
    (void)sendTimeout; (void)receiveTimeout; (void)replyMode;
    MFTransportLastPort = (__bridge NSString *)(CFStringRef)remote;
    assert(reply != NULL);
    *reply = NULL;
    id request = [NSPropertyListSerialization
        propertyListWithData:(__bridge NSData *)data
                     options:NSPropertyListImmutable format:NULL error:NULL];
    assert([request isKindOfClass:NSDictionary.class] &&
           "the client sends a property-list dictionary");
    NSDictionary *response = MFTransportServer != nil ?
        MFTransportServer(messageID, request) : nil;
    if (response == nil) {
        return kCFMessagePortSendTimeout;
    }
    NSData *encoded = [NSPropertyListSerialization
        dataWithPropertyList:response format:NSPropertyListBinaryFormat_v1_0
                     options:0 error:NULL];
    assert(encoded != nil && "the server replies with a property list");
    *reply = CFBridgingRetain(encoded);
    return kCFMessagePortSuccess;
}

#define CFMessagePortCreateRemote MFTransportCreateRemote
#define CFMessagePortSendRequest MFTransportSendRequest
// Included rather than linked so the test reaches the unit's statics; clang
// then audits the unit as a header, which its own build never does.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#import "QuickReply/Shared/MFPlatformQuickReplyTransport.m"
#import "QuickReply/Shared/MFPlatformQuickReplyTransportClient.m"
#pragma clang diagnostic pop
#undef CFMessagePortCreateRemote
#undef CFMessagePortSendRequest

// A hello reply as SpringBoard's server answers it: the request's own
// identity echoed back under the given server nonce.
static inline NSDictionary *MFTransportHelloReply(NSDictionary *request,
                                                  NSString *serverNonce) {
    return @{@"status": @"ok",
             @"platform": request[@"platform"] ?: @"",
             @"processGeneration": request[@"processGeneration"] ?: @"",
             @"clientNonce": request[@"clientNonce"] ?: @"",
             @"serverNonce": serverNonce};
}

// Starts the real client -- its first hello reaches MFTransportServer -- and
// returns once the serial client queue has run that handshake.
static inline void MFTransportStartClient(
    MFPlatformQuickReplyClientCommandHandler commandHandler,
    MFPlatformQuickReplyClientNotificationIdentityHandler identityHandler
) {
    MFPlatformClientProfileApplied = YES;
    BOOL started = [MFPlatformQuickReplyTransport
        startClientWithProcessGeneration:NSUUID.UUID.UUIDString
                          commandHandler:commandHandler];
    assert(started && "the binary must run as the QQ client process "
                      "(named QQ, Info.plist embedded by the runner)");
    if (identityHandler != nil) {
        assert([MFPlatformQuickReplyTransport
            setClientNotificationIdentityHandler:identityHandler]);
    }
    dispatch_sync(MFPlatformClientQueue, ^{});
}

static inline void MFTransportDrain(void) {
    dispatch_sync(MFPlatformClientQueue, ^{});
}

static inline void MFTransportPump(NSTimeInterval seconds) {
    [NSRunLoop.mainRunLoop runUntilDate:
        [NSDate dateWithTimeIntervalSinceNow:seconds]];
}
