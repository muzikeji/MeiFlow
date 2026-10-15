#pragma once
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import "MFVerboseLogging.h"

// Optional read-only protocol of our own Presenter, not a private UIKit call.
static inline NSDictionary *MFPresentationContinuityEvidence(id presenter) {
    SEL selector = NSSelectorFromString(@"presentationContinuitySnapshot");
    if (!presenter || ![NSThread isMainThread] || ![presenter respondsToSelector:selector])
        return @{@"available":@NO,@"targetFirstFrameProven":@NO};
    NSDictionary *(*read)(id, SEL) = (void *)objc_msgSend;
    @try {
        id result = read(presenter, selector);
        return [result isKindOfClass:NSDictionary.class] ? result :
            @{@"available":@NO,@"targetFirstFrameProven":@NO};
    } @catch (NSException *exception) {
        return @{@"available":@NO,@"targetFirstFrameProven":@NO,
            @"diagnosticException":exception.name ?: @"unknown"};
    }
}

static inline void MFLogPresentationContinuity(NSString *stage, NSDictionary *evidence) {
    // No timers, files, screenshots, navigation, or layout mutation.
    if (!MFVerboseLoggingEnabled()) return;
    for (NSString *part in @[@"geometry",@"profile",@"visibility",@"session",@"operation"]) {
        if (!evidence[part]) continue;
        NSDictionary *payload=@{@"stage":stage ?: @"",@"part":part,
            @"uptime":@(NSProcessInfo.processInfo.systemUptime),
            @"data":evidence[part] ?: @{@"available":@NO}};
        @try {
            if (![NSJSONSerialization isValidJSONObject:payload]) {
                payload=@{@"stage":stage ?: @"",@"part":part,
                    @"serializationFailed":@YES,@"targetFirstFrameProven":@NO};
            }
            NSData *data=[NSJSONSerialization dataWithJSONObject:payload options:0 error:NULL];
            if (data) NSLog(@"[MeiFlow] presentation-continuity-v349 %@",
                [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]);
        } @catch (NSException *exception) {
            NSLog(@"[MeiFlow] presentation-continuity-v349 diagnostic-failed stage=%@ part=%@ exception=%@",
                stage,part,exception.name);
        }
    }
}
