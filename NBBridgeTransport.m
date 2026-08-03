#import "NBBridgeTransport.h"

#import <dlfcn.h>

static CFStringRef const NBBridgePortName = CFSTR("com.xcode.notificationbridge.ipc");
static CFStringRef const NBBridgeEventNotificationName =
    CFSTR("com.xcode.notificationbridge.barrage-event");
static const CFIndex NBBridgeFetchEventsMessageID = 1;
static const CFIndex NBBridgeClientDiagnosticMessageID = 2;
static const NSTimeInterval NBBridgePayloadLifetime = 3.0;
static const NSUInteger NBBridgeMaximumBufferedEvents = 40;

static CFMessagePortRef NBBridgeServerPort;
static CFRunLoopSourceRef NBBridgeServerSource;
static NSMutableArray<NSDictionary<NSString *, id> *> *NBBridgeBufferedEvents;
static uint64_t NBBridgeNextSequence;
static NBBridgeEventHandler NBBridgeClientEventHandler;
static NBBridgeClientEligibilityHandler NBBridgeClientEligibilityHandlerBlock;
static void *NBBridgeLibSandyHandle;
static BOOL NBBridgeClientProfileApplied;
static dispatch_queue_t NBBridgeClientFetchQueue;
static uint64_t NBBridgeClientLastSequence;

typedef int (*NBLibSandyApplyProfileFunction)(const char *profileName);

static void NBBridgeRemoveExpiredEventsLocked(void) {
    NSDate *now = [NSDate date];
    NSIndexSet *expiredIndexes = [NBBridgeBufferedEvents
        indexesOfObjectsPassingTest:^BOOL(NSDictionary<NSString *,id> *event,
                                          __unused NSUInteger index,
                                          __unused BOOL *stop) {
            NSDate *expiration = event[@"bridgeExpiration"];
            return ![expiration isKindOfClass:NSDate.class] ||
                [expiration compare:now] != NSOrderedDescending;
        }];
    if (expiredIndexes.count > 0) {
        [NBBridgeBufferedEvents removeObjectsAtIndexes:expiredIndexes];
    }
}

static BOOL NBBridgeEnsureClientProfileApplied(void) {
    @synchronized (NBBridgeTransport.class) {
        if (NBBridgeClientProfileApplied) {
            return YES;
        }

        NSMutableArray<NSString *> *candidatePaths = [NSMutableArray array];
        Dl_info imageInfo = {0};
        if (dladdr((const void *)&NBBridgeEnsureClientProfileApplied, &imageInfo) != 0 &&
            imageInfo.dli_fname != NULL) {
            NSString *imagePath = [NSString stringWithUTF8String:imageInfo.dli_fname];
            NSString *usrLibDirectory = [[imagePath stringByDeletingLastPathComponent]
                stringByDeletingLastPathComponent];
            [candidatePaths addObject:[usrLibDirectory
                stringByAppendingPathComponent:@"libsandy.dylib"]];
        }
        [candidatePaths addObject:@"/usr/lib/libsandy.dylib"];

        for (NSString *candidatePath in candidatePaths) {
            NBBridgeLibSandyHandle = dlopen(candidatePath.fileSystemRepresentation,
                                            RTLD_NOW | RTLD_LOCAL);
            if (NBBridgeLibSandyHandle != NULL) {
                break;
            }
        }
        if (NBBridgeLibSandyHandle == NULL) {
            NSLog(@"[NotificationBridge] bridge event=libsandy-load-failed error=%s",
                  dlerror());
            return NO;
        }

        NBLibSandyApplyProfileFunction applyProfile =
            (NBLibSandyApplyProfileFunction)dlsym(NBBridgeLibSandyHandle,
                                                   "libSandy_applyProfile");
        if (applyProfile == NULL) {
            NSLog(@"[NotificationBridge] bridge event=libsandy-symbol-missing error=%s",
                  dlerror());
            return NO;
        }

        int result = applyProfile("NotificationBridge");
        NBBridgeClientProfileApplied = result == 0;
        NSLog(@"[NotificationBridge] bridge event=libsandy-profile result=%d process=%@",
              result,
              NSProcessInfo.processInfo.processName);
        return NBBridgeClientProfileApplied;
    }
}

static CFDataRef NBBridgeServerCallback(__unused CFMessagePortRef local,
                                        SInt32 messageID,
                                        CFDataRef data,
                                        __unused void *info) {
    if (messageID == NBBridgeClientDiagnosticMessageID && data != NULL) {
        NSData *payload = (__bridge NSData *)data;
        id propertyList = [NSPropertyListSerialization propertyListWithData:payload
                                                                    options:NSPropertyListImmutable
                                                                     format:NULL
                                                                      error:NULL];
        if ([propertyList isKindOfClass:NSDictionary.class]) {
            NSMutableDictionary *snapshot = [propertyList mutableCopy];
            snapshot[@"receivedAt"] = [NSDate date];
            NSUserDefaults *defaults = [[NSUserDefaults alloc]
                initWithSuiteName:@"com.xcode.notificationbridge"];
            [defaults setObject:snapshot forKey:@"lastClientSnapshot"];
            [defaults synchronize];
        }
        return NULL;
    }
    if (messageID != NBBridgeFetchEventsMessageID) {
        return NULL;
    }

    uint64_t lastSequence = 0;
    if (data != NULL) {
        id request = [NSPropertyListSerialization
            propertyListWithData:(__bridge NSData *)data
                         options:NSPropertyListImmutable
                          format:NULL
                           error:NULL];
        if ([request isKindOfClass:NSDictionary.class] &&
            [request[@"lastSequence"] isKindOfClass:NSNumber.class]) {
            lastSequence = [request[@"lastSequence"] unsignedLongLongValue];
        }
    }

    NSMutableArray<NSDictionary<NSString *, id> *> *events = [NSMutableArray array];
    @synchronized (NBBridgeTransport.class) {
        NBBridgeRemoveExpiredEventsLocked();
        for (NSDictionary<NSString *, id> *event in NBBridgeBufferedEvents) {
            if ([event[@"bridgeSequence"] unsignedLongLongValue] <= lastSequence) {
                continue;
            }
            NSMutableDictionary<NSString *, id> *publicEvent = [event mutableCopy];
            [publicEvent removeObjectForKey:@"bridgeExpiration"];
            [events addObject:publicEvent];
        }
    }

    NSData *reply = [NSPropertyListSerialization dataWithPropertyList:events
                                                                format:NSPropertyListBinaryFormat_v1_0
                                                               options:0
                                                                 error:NULL];
    return reply.length == 0 ? NULL : CFBridgingRetain(reply);
}

static NSArray<NSDictionary<NSString *, id> *> *NBBridgeCopyEventsFromServer(
    uint64_t lastSequence
) {
    CFMessagePortRef remotePort = CFMessagePortCreateRemote(kCFAllocatorDefault,
                                                            NBBridgePortName);
    if (remotePort == NULL) {
        return nil;
    }

    NSData *requestData = [NSPropertyListSerialization dataWithPropertyList:@{
        @"lastSequence": @(lastSequence)
    } format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];

    CFDataRef replyData = NULL;
    SInt32 status = CFMessagePortSendRequest(remotePort,
                                             NBBridgeFetchEventsMessageID,
                                             (__bridge CFDataRef)requestData,
                                             0.35,
                                             0.35,
                                             kCFRunLoopDefaultMode,
                                             &replyData);
    CFRelease(remotePort);
    if (status != kCFMessagePortSuccess || replyData == NULL) {
        if (replyData != NULL) {
            CFRelease(replyData);
        }
        return nil;
    }

    NSData *payload = CFBridgingRelease(replyData);
    NSError *error = nil;
    id propertyList = [NSPropertyListSerialization propertyListWithData:payload
                                                                options:NSPropertyListImmutable
                                                                 format:NULL
                                                                  error:&error];
    if (![propertyList isKindOfClass:NSArray.class]) {
        NSLog(@"[NotificationBridge] bridge event=decode-failed error=%@", error);
        return nil;
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *events = [NSMutableArray array];
    for (id event in (NSArray *)propertyList) {
        if ([event isKindOfClass:NSDictionary.class]) {
            [events addObject:event];
        }
    }
    return events;
}

static void NBBridgeDarwinNotificationCallback(__unused CFNotificationCenterRef center,
                                                __unused void *observer,
                                                __unused CFStringRef name,
                                                __unused const void *object,
                                                __unused CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NBBridgeClientEligibilityHandler eligibilityHandler =
            NBBridgeClientEligibilityHandlerBlock;
        if (eligibilityHandler == nil || !eligibilityHandler()) {
            return;
        }

        dispatch_async(NBBridgeClientFetchQueue, ^{
            if (!NBBridgeEnsureClientProfileApplied()) {
                return;
            }

            NSArray<NSDictionary<NSString *, id> *> *events =
                NBBridgeCopyEventsFromServer(NBBridgeClientLastSequence);
            if (events.count == 0) {
                return;
            }
            for (NSDictionary<NSString *, id> *event in events) {
                NBBridgeClientLastSequence = MAX(
                    NBBridgeClientLastSequence,
                    [event[@"bridgeSequence"] unsignedLongLongValue]
                );
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                NBBridgeEventHandler handler = NBBridgeClientEventHandler;
                if (handler != nil) {
                    for (NSDictionary<NSString *, id> *event in events) {
                        handler(event);
                    }
                }
            });
        });
    });
}

@implementation NBBridgeTransport

+ (BOOL)startServer {
    if (NBBridgeServerPort != NULL) {
        return YES;
    }
    NBBridgeBufferedEvents = [NSMutableArray array];

    Boolean shouldFreeInfo = false;
    CFMessagePortContext context = {0, NULL, NULL, NULL, NULL};
    NBBridgeServerPort = CFMessagePortCreateLocal(kCFAllocatorDefault,
                                                  NBBridgePortName,
                                                  NBBridgeServerCallback,
                                                  &context,
                                                  &shouldFreeInfo);
    if (NBBridgeServerPort == NULL) {
        NSLog(@"[NotificationBridge] bridge event=server-start-failed");
        return NO;
    }

    NBBridgeServerSource = CFMessagePortCreateRunLoopSource(kCFAllocatorDefault,
                                                            NBBridgeServerPort,
                                                            0);
    CFRunLoopAddSource(CFRunLoopGetMain(),
                       NBBridgeServerSource,
                       kCFRunLoopCommonModes);
    NSLog(@"[NotificationBridge] bridge event=server-started name=%@",
          (__bridge NSString *)NBBridgePortName);
    return YES;
}

+ (void)publishEventDictionary:(NSDictionary<NSString *, id> *)eventDictionary {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self publishEventDictionary:eventDictionary];
        });
        return;
    }

    uint64_t sequence = 0;
    NSUInteger bufferedCount = 0;
    NSData *encodedEvent = nil;
    @synchronized (self) {
        NBBridgeRemoveExpiredEventsLocked();
        sequence = ++NBBridgeNextSequence;
        NSMutableDictionary<NSString *, id> *bufferedEvent = [eventDictionary mutableCopy];
        bufferedEvent[@"bridgeSequence"] = @(sequence);
        bufferedEvent[@"bridgeExpiration"] =
            [NSDate dateWithTimeIntervalSinceNow:NBBridgePayloadLifetime];
        encodedEvent = [NSPropertyListSerialization dataWithPropertyList:bufferedEvent
                                                                   format:NSPropertyListBinaryFormat_v1_0
                                                                  options:0
                                                                    error:NULL];
        if (encodedEvent.length == 0) {
            return;
        }
        [NBBridgeBufferedEvents addObject:bufferedEvent];
        while (NBBridgeBufferedEvents.count > NBBridgeMaximumBufferedEvents) {
            [NBBridgeBufferedEvents removeObjectAtIndex:0];
        }
        bufferedCount = NBBridgeBufferedEvents.count;
    }
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         NBBridgeEventNotificationName,
                                         NULL,
                                         NULL,
                                         true);
    NSLog(@"[NotificationBridge] bridge event=published id=%@ sequence=%llu buffered=%lu bytes=%lu",
          eventDictionary[@"eventIdentifier"],
          (unsigned long long)sequence,
          (unsigned long)bufferedCount,
          (unsigned long)encodedEvent.length);

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(NBBridgePayloadLifetime * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @synchronized (self) {
            NBBridgeRemoveExpiredEventsLocked();
        }
    });
}

+ (void)startClientWithEligibilityHandler:(NBBridgeClientEligibilityHandler)eligibilityHandler
                             eventHandler:(NBBridgeEventHandler)eventHandler {
    if (NBBridgeClientFetchQueue == nil) {
        NBBridgeClientFetchQueue = dispatch_queue_create(
            "com.xcode.notificationbridge.client-fetch",
            DISPATCH_QUEUE_SERIAL
        );
    }
    NBBridgeClientEligibilityHandlerBlock = [eligibilityHandler copy];
    NBBridgeClientEventHandler = [eventHandler copy];
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    NBBridgeDarwinNotificationCallback,
                                    NBBridgeEventNotificationName,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    NSLog(@"[NotificationBridge] bridge event=client-started process=%@",
          NSProcessInfo.processInfo.processName);
}

+ (void)sendClientDiagnosticDictionary:(NSDictionary<NSString *, id> *)diagnosticDictionary {
    NSError *error = nil;
    NSData *payload = [NSPropertyListSerialization dataWithPropertyList:diagnosticDictionary
                                                                  format:NSPropertyListBinaryFormat_v1_0
                                                                 options:0
                                                                   error:&error];
    if (payload.length == 0) {
        return;
    }

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        CFMessagePortRef remotePort = CFMessagePortCreateRemote(kCFAllocatorDefault,
                                                                NBBridgePortName);
        if (remotePort == NULL) {
            return;
        }
        CFMessagePortSendRequest(remotePort,
                                 NBBridgeClientDiagnosticMessageID,
                                 (__bridge CFDataRef)payload,
                                 0.25,
                                 0.0,
                                 NULL,
                                 NULL);
        CFRelease(remotePort);
    });
}

@end
