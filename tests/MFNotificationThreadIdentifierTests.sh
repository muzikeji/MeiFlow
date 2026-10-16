#!/bin/sh
set -eu
# Douyin conversations are found by the notification's thread: a pulled banner
# offers NCNotificationRequest.threadIdentifier, the BBBulletin a barrage keeps
# offers threadID. Both must resolve (0.8.8-423: barrage taps only opened Douyin).
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-thread-identifier.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:])
s=(root/'SmallWindow/Interaction/MFNotificationSmallWindowController.m').read_text()
a=s.index('static id MFNotificationObjectByCallingSelector(');b=s.index('static NSString *MFNotificationSectionIdentifierFromObject(',a)
c=s.index('static NSString *MFNotificationThreadIdentifierFromRequestPresenter(');d=s.index('@interface MFNotificationSmallWindowController ()',c)
out.write_text('''#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <assert.h>
'''+s[a:b]+s[c:d]+'''
@interface MFFakeRequest : NSObject
@property(copy) NSString *threadIdentifier;
@end
@implementation MFFakeRequest @end
@interface MFFakePresenter : NSObject
@property(strong) MFFakeRequest *notificationRequest;
@end
@implementation MFFakePresenter @end
@interface MFFakeBulletin : NSObject
@property(copy) NSString *threadID;
@property(copy) NSString *bulletinID;
@end
@implementation MFFakeBulletin @end
@interface MFFakeOther : NSObject
@property(copy) NSString *title;
@end
@implementation MFFakeOther @end
int main(void) {
    @autoreleasepool {
        MFFakePresenter *presenter = [MFFakePresenter new];
        presenter.notificationRequest = [MFFakeRequest new];
        presenter.notificationRequest.threadIdentifier = @"abcdefghijklmnopqrstuv";
        assert([MFNotificationThreadIdentifierFromRequestPresenter(presenter) isEqualToString:@"abcdefghijklmnopqrstuv"]);
        MFFakeBulletin *bulletin = [MFFakeBulletin new];
        bulletin.threadID = @"1234567890123456789012";
        bulletin.bulletinID = @"not-a-thread";
        assert([MFNotificationThreadIdentifierFromRequestPresenter(bulletin) isEqualToString:@"1234567890123456789012"]);
        bulletin.threadID = @"";
        assert(MFNotificationThreadIdentifierFromRequestPresenter(bulletin) == nil);
        bulletin.threadID = @"line\\nbreak";
        assert(MFNotificationThreadIdentifierFromRequestPresenter(bulletin) == nil);
        assert(MFNotificationThreadIdentifierFromRequestPresenter([MFFakeOther new]) == nil);
        assert(MFNotificationThreadIdentifierFromRequestPresenter(nil) == nil);
    }
    return 0;
}
''')
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-function -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"

NOTIFICATION="$MF_ROOT/SmallWindow/Interaction/MFNotificationSmallWindowController.m"
PRESENTER="$MF_ROOT/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
fail() { echo "FAIL: $1" >&2; exit 1; }
python3 - "$NOTIFICATION" "$PRESENTER" <<'PYCODE' || fail "barrage Douyin fallback or failure-notice placement regressed"
import sys
n=open(sys.argv[1]).read();p=open(sys.argv[2]).read()
a=n.index('- (BOOL)openBarrageBulletin:');b=n.index('\n- (',a+2);barrage=n[a:b]
assert 'MFNotificationThreadIdentifierFromRequestPresenter(bulletin)' in barrage
assert 'opaqueHandleForNotificationIdentityCandidate:candidate' in barrage, 'barrage keeps the bulletin-field fallback'
assert 'stage=douyin-identity' in barrage
a=p.index('- (void)presentNotificationConversationFailure {');b=p.index('\n- (',a+2);notice=p[a:b]
assert 'UIView *card = self.contentCardView;' in notice
assert 'CGRectGetWidth(card.bounds) - 32.0' in notice and '[card addSubview:label];' in notice, 'the notice is centered on the App card'
assert '[self.shellView addSubview:label]' not in notice
PYCODE
echo "PASS notification thread identifier: banner threadIdentifier and bulletin threadID; barrage Douyin fallback; failure notice centered on the App card"
