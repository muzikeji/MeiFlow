#import "MFBridgeTransport.h"

#import <dlfcn.h>

static CFStringRef const MFBridgePortName = CFSTR("com.xcode.meiflow.ipc");
static CFStringRef const MFBridgeEventNotificationName =
    CFSTR("com.xcode.meiflow.barrage-event");
static const CFIndex MFBridgeFetchEventsMessageID = 1;
static const NSTimeInterval MFBridgePayloadLifetime = 3.0;
static const NSUInteger MFBridgeMaximumBufferedEvents = 40;

static CFMessagePortRef MFBridgeServerPort;
static CFRunLoopSourceRef MFBridgeServerSource;
static NSMutableArray<NSDictionary<NSString *, id> *> *MFBridgeBufferedEvents;
static uint64_t MFBridgeNextSequence;
static MFBridgeEventHandler MFBridgeClientEventHandler;
static MFBridgeClientEligibilityHandler MFBridgeClientEligibilityHandlerBlock;
static void *MFBridgeLibSandyHandle;
static BOOL MFBridgeClientProfileApplied;
static BOOL MFBridgeClientStarted;
static dispatch_queue_t MFBridgeClientFetchQueue;
static uint64_t MFBridgeClientLastSequence;
static NSUInteger MFBridgeExpiredEventCountTotal;
static NSUInteger MFBridgeOverflowEventCountTotal;
static NSUInteger MFBridgeClientIPCFailureCount;

typedef int (*MFLibSandyApplyProfileFunction)(const char *profileName);

static NSUInteger MFBridgeRemoveExpiredEventsLocked(void) {
    NSDate *now = [NSDate date];
    NSIndexSet *expiredIndexes = [MFBridgeBufferedEvents
        indexesOfObjectsPassingTest:^BOOL(NSDictionary<NSString *,id> *event,
                                          __unused NSUInteger index,
                                          __unused BOOL *stop) {
            NSDate *expiration = event[@"bridgeExpiration"];
            return ![expiration isKindOfClass:NSDate.class] ||
                [expiration compare:now] != NSOrderedDescending;
        }];
    if (expiredIndexes.count > 0) {
        [MFBridgeBufferedEvents removeObjectsAtIndexes:expiredIndexes];
    }
    return expiredIndexes.count;
}

static BOOL MFBridgeEnsureClientProfileApplied(void) {
    @synchronized (MFBridgeTransport.class) {
        if (MFBridgeClientProfileApplied) {
            return YES;
        }

        NSMutableArray<NSString *> *candidatePaths = [NSMutableArray array];
        Dl_info imageInfo = {0};
        if (dladdr((const void *)&MFBridgeEnsureClientProfileApplied, &imageInfo) != 0 &&
            imageInfo.dli_fname != NULL) {
            NSString *imagePath = [NSString stringWithUTF8String:imageInfo.dli_fname];
            NSString *usrLibDirectory = [[imagePath stringByDeletingLastPathComponent]
                stringByDeletingLastPathComponent];
            [candidatePaths addObject:[usrLibDirectory
                stringByAppendingPathComponent:@"libsandy.dylib"]];
        }
        [candidatePaths addObject:@"/usr/lib/libsandy.dylib"];

        for (NSString *candidatePath in candidatePaths) {
            MFBridgeLibSandyHandle = dlopen(candidatePath.fileSystemRepresentation,
                                            RTLD_NOW | RTLD_LOCAL);
            if (MFBridgeLibSandyHandle != NULL) {
                break;
            }
        }
        if (MFBridgeLibSandyHandle == NULL) {
            NSLog(@"[MeiFlow] bridge event=libsandy-load-failed error=%s",
                  dlerror());
            return NO;
        }

        MFLibSandyApplyProfileFunction applyProfile =
            (MFLibSandyApplyProfileFunction)dlsym(MFBridgeLibSandyHandle,
                                                   "libSandy_applyProfile");
        if (applyProfile == NULL) {
            NSLog(@"[MeiFlow] bridge event=libsandy-symbol-missing error=%s",
                  dlerror());
            return NO;
        }

        int result = applyProfile("MeiFlow");
        MFBridgeClientProfileApplied = result == 0;
        NSLog(@"[MeiFlow] bridge event=libsandy-profile result=%d process=%@",
              result,
              NSProcessInfo.processInfo.processName);
        return MFBridgeClientProfileApplied;
    }
}

static CFDataRef MFBridgeServerCallback(__unused CFMessagePortRef local,
                                        SInt32 messageID,
                                        CFDataRef data,
                                        __unused void *info) {
    if (messageID != MFBridgeFetchEventsMessageID) {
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
    @synchronized (MFBridgeTransport.class) {
        MFBridgeRemoveExpiredEventsLocked();
        for (NSDictionary<NSString *, id> *event in MFBridgeBufferedEvents) {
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

static NSArray<NSDictionary<NSString *, id> *> *MFBridgeCopyEventsFromServer(
    uint64_t lastSequence
) {
    CFMessagePortRef remotePort = CFMessagePortCreateRemote(kCFAllocatorDefault,
                                                            MFBridgePortName);
    if (remotePort == NULL) {
        MFBridgeClientIPCFailureCount += 1;
        NSLog(@"[MeiFlow] bridge event=fetch-failed reason=no-port failures=%lu",
              (unsigned long)MFBridgeClientIPCFailureCount);
        return nil;
    }

    NSData *requestData = [NSPropertyListSerialization dataWithPropertyList:@{
        @"lastSequence": @(lastSequence)
    } format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];

    CFDataRef replyData = NULL;
    SInt32 status = CFMessagePortSendRequest(remotePort,
                                             MFBridgeFetchEventsMessageID,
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
        MFBridgeClientIPCFailureCount += 1;
        NSLog(@"[MeiFlow] bridge event=fetch-failed status=%d failures=%lu",
              (int)status,
              (unsigned long)MFBridgeClientIPCFailureCount);
        return nil;
    }

    NSData *payload = CFBridgingRelease(replyData);
    NSError *error = nil;
    id propertyList = [NSPropertyListSerialization propertyListWithData:payload
                                                                options:NSPropertyListImmutable
                                                                 format:NULL
                                                                  error:&error];
    if (![propertyList isKindOfClass:NSArray.class]) {
        NSLog(@"[MeiFlow] bridge event=decode-failed error=%@", error);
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

static void MFBridgeDarwinNotificationCallback(__unused CFNotificationCenterRef center,
                                                __unused void *observer,
                                                __unused CFStringRef name,
                                                __unused const void *object,
                                                __unused CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        MFBridgeClientEligibilityHandler eligibilityHandler =
            MFBridgeClientEligibilityHandlerBlock;
        if (eligibilityHandler == nil || !eligibilityHandler()) {
            return;
        }

        dispatch_async(MFBridgeClientFetchQueue, ^{
            if (!MFBridgeEnsureClientProfileApplied()) {
                return;
            }

            NSArray<NSDictionary<NSString *, id> *> *events =
                MFBridgeCopyEventsFromServer(MFBridgeClientLastSequence);
            if (events.count == 0) {
                return;
            }
            for (NSDictionary<NSString *, id> *event in events) {
                MFBridgeClientLastSequence = MAX(
                    MFBridgeClientLastSequence,
                    [event[@"bridgeSequence"] unsignedLongLongValue]
                );
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                MFBridgeEventHandler handler = MFBridgeClientEventHandler;
                if (handler != nil) {
                    for (NSDictionary<NSString *, id> *event in events) {
                        handler(event);
                    }
                }
            });
        });
    });
}

@implementation MFBridgeTransport

+ (BOOL)startServer {
    if (MFBridgeServerPort != NULL) {
        return YES;
    }
    MFBridgeBufferedEvents = [NSMutableArray array];

    Boolean shouldFreeInfo = false;
    CFMessagePortContext context = {0, NULL, NULL, NULL, NULL};
    MFBridgeServerPort = CFMessagePortCreateLocal(kCFAllocatorDefault,
                                                  MFBridgePortName,
                                                  MFBridgeServerCallback,
                                                  &context,
                                                  &shouldFreeInfo);
    if (MFBridgeServerPort == NULL) {
        NSLog(@"[MeiFlow] bridge event=server-start-failed");
        return NO;
    }

    MFBridgeServerSource = CFMessagePortCreateRunLoopSource(kCFAllocatorDefault,
                                                            MFBridgeServerPort,
                                                            0);
    CFRunLoopAddSource(CFRunLoopGetMain(),
                       MFBridgeServerSource,
                       kCFRunLoopCommonModes);
    NSLog(@"[MeiFlow] bridge event=server-started name=%@",
          (__bridge NSString *)MFBridgePortName);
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
    NSUInteger expiredCount = 0;
    NSUInteger overflowCount = 0;
    NSData *encodedEvent = nil;
    @synchronized (self) {
        expiredCount = MFBridgeRemoveExpiredEventsLocked();
        sequence = ++MFBridgeNextSequence;
        NSMutableDictionary<NSString *, id> *bufferedEvent = [eventDictionary mutableCopy];
        bufferedEvent[@"bridgeSequence"] = @(sequence);
        bufferedEvent[@"bridgeExpiration"] =
            [NSDate dateWithTimeIntervalSinceNow:MFBridgePayloadLifetime];
        encodedEvent = [NSPropertyListSerialization dataWithPropertyList:bufferedEvent
                                                                   format:NSPropertyListBinaryFormat_v1_0
                                                                  options:0
                                                                    error:NULL];
        if (encodedEvent.length == 0) {
            return;
        }
        [MFBridgeBufferedEvents addObject:bufferedEvent];
        while (MFBridgeBufferedEvents.count > MFBridgeMaximumBufferedEvents) {
            [MFBridgeBufferedEvents removeObjectAtIndex:0];
            overflowCount += 1;
        }
        MFBridgeExpiredEventCountTotal += expiredCount;
        MFBridgeOverflowEventCountTotal += overflowCount;
        bufferedCount = MFBridgeBufferedEvents.count;
    }
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         MFBridgeEventNotificationName,
                                         NULL,
                                         NULL,
                                         true);
    NSLog(@"[MeiFlow] bridge event=published id=%@ sequence=%llu buffered=%lu bytes=%lu",
          eventDictionary[@"eventIdentifier"],
          (unsigned long long)sequence,
          (unsigned long)bufferedCount,
          (unsigned long)encodedEvent.length);
    if (expiredCount > 0 || overflowCount > 0) {
        NSLog(@"[MeiFlow] bridge event=buffer-pruned expired=%lu overflow=%lu expiredTotal=%lu overflowTotal=%lu",
              (unsigned long)expiredCount,
              (unsigned long)overflowCount,
              (unsigned long)MFBridgeExpiredEventCountTotal,
              (unsigned long)MFBridgeOverflowEventCountTotal);
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(MFBridgePayloadLifetime * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @synchronized (self) {
            NSUInteger removedCount = MFBridgeRemoveExpiredEventsLocked();
            if (removedCount > 0) {
                MFBridgeExpiredEventCountTotal += removedCount;
                NSLog(@"[MeiFlow] bridge event=buffer-expired count=%lu expiredTotal=%lu",
                      (unsigned long)removedCount,
                      (unsigned long)MFBridgeExpiredEventCountTotal);
            }
        }
    });
}

+ (void)startClientWithEligibilityHandler:(MFBridgeClientEligibilityHandler)eligibilityHandler
                             eventHandler:(MFBridgeEventHandler)eventHandler {
    @synchronized (self) {
        if (MFBridgeClientStarted) {
            return;
        }
        MFBridgeClientStarted = YES;
        if (MFBridgeClientFetchQueue == nil) {
            MFBridgeClientFetchQueue = dispatch_queue_create(
                "com.xcode.meiflow.client-fetch",
                DISPATCH_QUEUE_SERIAL
            );
        }
        MFBridgeClientEligibilityHandlerBlock = [eligibilityHandler copy];
        MFBridgeClientEventHandler = [eventHandler copy];
    }
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    MFBridgeDarwinNotificationCallback,
                                    MFBridgeEventNotificationName,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    NSLog(@"[MeiFlow] bridge event=client-started process=%@",
          NSProcessInfo.processInfo.processName);
}

@end
