#import <Foundation/Foundation.h>
#import "MFSmallWindowRequestOutcome.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        MFSmallWindowRequestOutcome *app = [[MFSmallWindowRequestOutcome alloc]
            initWithRequestIdentifier:@"app-request" bundleIdentifier:@"test.app"
            goal:MFSmallWindowRequestGoalAppWindow];
        assert(!app.terminal && !app.windowCommitted);
        assert([app markWindowCommitted]);
        assert(app.terminal && app.success);
        assert(![app finishConversationWithSuccess:YES reason:@"late"]);
        assert(![app finishWithReason:@"late-close" superseded:YES]);

        MFSmallWindowRequestOutcome *conversation = [[MFSmallWindowRequestOutcome alloc]
            initWithRequestIdentifier:@"conversation-request" bundleIdentifier:@"test.app"
            goal:MFSmallWindowRequestGoalConversationWindow];
        assert(![conversation finishConversationWithSuccess:YES reason:@"too-early"]);
        assert([conversation markWindowCommitted]);
        assert(!conversation.terminal && conversation.windowCommitted);
        assert(![conversation markWindowCommitted]);
        assert([conversation finishConversationWithSuccess:NO reason:@"target-unavailable"]);
        assert(conversation.terminal && !conversation.success && conversation.windowCommitted);
        assert([conversation.snapshot[@"requestIdentifier"] isEqual:@"conversation-request"]);
        assert([conversation.snapshot[@"stage"] isEqual:@"failed"]);
        assert(![conversation finishConversationWithSuccess:YES reason:@"late-ack"]);

        MFSmallWindowRequestOutcome *success = [[MFSmallWindowRequestOutcome alloc]
            initWithRequestIdentifier:@"success" bundleIdentifier:@"test.app"
            goal:MFSmallWindowRequestGoalConversationWindow];
        assert([success markWindowCommitted]);
        assert([success finishConversationWithSuccess:YES reason:@"native-confirmed"]);
        assert(success.success && success.terminal);
        assert([success.snapshot[@"stage"] isEqual:@"conversation-reached"]);

        MFSmallWindowRequestOutcome *replaced = [[MFSmallWindowRequestOutcome alloc]
            initWithRequestIdentifier:@"old" bundleIdentifier:@"test.app"
            goal:MFSmallWindowRequestGoalConversationWindow];
        assert([replaced finishWithReason:@"new-user-intent" superseded:YES]);
        assert(replaced.terminal && !replaced.success && !replaced.windowCommitted);
        assert(![replaced markWindowCommitted]);
        assert([replaced.snapshot[@"stage"] isEqual:@"superseded"]);
        assert(![replaced.snapshot.allKeys containsObject:@"conversationIdentifier"]);
        puts("MFSmallWindowRequestOutcomeTests passed");
    }
}
