#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-wechat-main-list.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT/QuickReply/WeChat/MFWeChatSessionInventory.m" "$MF_TMP/visibility.inc" <<'PY'
import sys
src = open(sys.argv[1], encoding='utf-8').read()
start = src.index('                BOOL isChatSession = NO;')
end = src.index('                BOOL unreadStateKnown = NO;', start)
open(sys.argv[2], 'w').write(src[start:end])
PY
cat > "$MF_TMP/test.m" <<'EOM'
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <assert.h>
typedef BOOL (*MFInventoryBooleanIMP)(id, SEL);
@interface MMSessionInfo : NSObject
@property (nonatomic) BOOL isHidden, isInChatBox, isInBrandServiceBox, isChatSession;
@end
@implementation MMSessionInfo @end

static NSArray<MMSessionInfo *> *Rows(NSUInteger count, BOOL chat, BOOL brandServiceBox) {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger index = 0; index < count; index += 1) {
        MMSessionInfo *row = [MMSessionInfo new];
        row.isChatSession = chat;
        row.isInBrandServiceBox = brandServiceBox;
        [rows addObject:row];
    }
    return rows;
}

// The production visibility block, run over a session list.
static NSUInteger MainListRows(NSArray<MMSessionInfo *> *sessions, BOOL brandServiceBoxSelector,
                               NSUInteger *inBrandServiceBoxOut) {
    SEL sessionInfoIsChatSessionSelector = @selector(isChatSession);
    SEL sessionInfoIsHiddenSelector = @selector(isHidden);
    SEL sessionInfoIsInChatBoxSelector = @selector(isInChatBox);
    SEL sessionInfoIsInBrandServiceBoxSelector = @selector(isInBrandServiceBox);
    IMP sessionInfoIsChatSessionImplementation =
        class_getMethodImplementation(MMSessionInfo.class, sessionInfoIsChatSessionSelector);
    IMP sessionInfoIsHiddenImplementation =
        class_getMethodImplementation(MMSessionInfo.class, sessionInfoIsHiddenSelector);
    IMP sessionInfoIsInChatBoxImplementation =
        class_getMethodImplementation(MMSessionInfo.class, sessionInfoIsInChatBoxSelector);
    IMP sessionInfoIsInBrandServiceBoxImplementation = brandServiceBoxSelector ?
        class_getMethodImplementation(MMSessionInfo.class, sessionInfoIsInBrandServiceBoxSelector) : NULL;
    (void)sessionInfoIsInBrandServiceBoxSelector; (void)sessionInfoIsInBrandServiceBoxImplementation;
    NSUInteger exceptionCount = 0, visibilityContractFailureCount = 0, hiddenSessionCount = 0;
    NSUInteger inChatBoxCount = 0, inBrandServiceBoxCount = 0, visiblePrimarySessionCount = 0;
    NSUInteger chatSessionCount = 0, nonChatSessionCount = 0;
    for (MMSessionInfo *object in sessions) {
#include "visibility.inc"
    }
    assert(exceptionCount == 0 && visibilityContractFailureCount == 0);
    (void)hiddenSessionCount; (void)inChatBoxCount;
    assert(chatSessionCount + nonChatSessionCount == visiblePrimarySessionCount);
    *inBrandServiceBoxOut = inBrandServiceBoxCount;
    return visiblePrimarySessionCount;
}

int main(void) { @autoreleasepool {
    // The session manager's list on the iPhone 15 Pro (WeChat 8.0.80.34): 284
    // rows, of which the main list shows 216. The 68 it leaves out are the
    // accounts folded into the service account box; the box's own row, the
    // other brand contacts and the non-chat rows are all on the list.
    NSMutableArray<MMSessionInfo *> *sessions = [NSMutableArray array];
    [sessions addObjectsFromArray:Rows(138 + 45 + 3 + 1, YES, NO)];
    [sessions addObjectsFromArray:Rows(23 + 4 + 1 + 1, NO, NO)];
    [sessions addObjectsFromArray:Rows(68, NO, YES)];
    assert(sessions.count == 284);
    NSUInteger inBox = 0;
    NSUInteger listed = MainListRows(sessions, YES, &inBox);
    if (listed != 216 || inBox != 68) {
        printf("FAIL main list membership: %lu rows admitted, %lu counted in the service account box; the list shows 216 and folds 68\n",
               (unsigned long)listed, (unsigned long)inBox);
        return 1;
    }

    // Hidden rows and rows in the chat box stay out, whatever else they are.
    MMSessionInfo *hidden = Rows(1, YES, NO).firstObject; hidden.isHidden = YES;
    MMSessionInfo *chatBox = Rows(1, YES, NO).firstObject; chatBox.isInChatBox = YES;
    [sessions addObjectsFromArray:@[hidden, chatBox]];
    assert(MainListRows(sessions, YES, &inBox) == 216 && inBox == 68);

    // A WeChat without the selector has no such box: every other row is listed.
    assert(MainListRows(sessions, NO, &inBox) == 284 && inBox == 0);
    puts("PASS WeChat main list membership: rows folded into the service account box stay out (284 -> 216, as on the device); hidden and chat-box rows stay out; without the selector nothing changes");
}}
EOM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_TMP" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
