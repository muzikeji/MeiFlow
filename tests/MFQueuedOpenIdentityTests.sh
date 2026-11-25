#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-queued-identity.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys,re
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Service/MFSmallWindowService+Router.inc').read_text()
a=s.index('- (void)drainPendingRouterRequest');s=s[a:];a=s.index('notificationRequestIdentifier:');s=s[a+len('notificationRequestIdentifier:'):];end=s.index('];')
expression=s[:end].split('operationRequestIdentifier:')[0].strip()
opening=(r/'SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc').read_text();a=opening.index('MFSmallWindowRequest *request = [[MFSmallWindowRequest alloc]');b=opening.index('[coordinator openRequest:',a)
construction=opening[a:b]
head='''#import <Foundation/Foundation.h>
#import "MFSmallWindowRequest.h"
#include <assert.h>
@interface Context:NSObject
@property(copy) NSString *notificationRequestIdentifier,*operationRequestIdentifier,*pendingNotificationConversationIdentifier;
@end
@implementation Context @end
@interface Builder:NSObject
@property(strong) Context *context;
@end
@implementation Builder
- (MFSmallWindowRequest *)build {
 NSString *bundleIdentifier=@"com.example.target";MFSmallWindowRequestSource source=MFSmallWindowRequestSourceEdgeGesture;
'''
tail='''return request;}
@end
static NSString *correlation(MFSmallWindowPendingOpenRequest *request) {return EXPRESSION;}
// 2026-11-25 audit D25: the queue holds typed requests.
static MFSmallWindowPendingOpenRequest *queued(NSString *notificationRequestIdentifier) {
 MFSmallWindowPendingOpenRequest *request=[[MFSmallWindowPendingOpenRequest alloc] initWithBundleIdentifier:@"com.example.target" source:MFSmallWindowRequestSourceEdgeGesture];
 request.notificationRequestIdentifier=notificationRequestIdentifier;return request;
}
int main(void){@autoreleasepool{
 assert(correlation(queued(nil))==nil);
 assert(correlation(queued(@""))==nil && "queue replay must normalize the absent correlation, not manufacture an empty operation ID");
 assert([correlation(queued(@"native-callback")) isEqual:@"native-callback"]);
 Builder *b=[Builder new];b.context=[Context new];
 b.context.notificationRequestIdentifier=@"";b.context.operationRequestIdentifier=@"open-operation-1";
 MFSmallWindowRequest *request=[b build];assert(request.isValid);
 assert([request.requestIdentifier isEqual:@"open-operation-1"] && "Coordinator must receive the operation ID already assigned before queue replay");
 // A queued Full -> Mini replay reports its own source, not the corner gesture's.
 assert([MFSmallWindowRequestSourceName(MFSmallWindowRequestSourceFullscreenShrink) isEqual:@"fullscreen-shrink"] &&
        [MFSmallWindowRequestSourceName(MFSmallWindowRequestSourceEdgeGesture) isEqual:@"edge-gesture"]);
 puts("PASS queued identity: empty correlation normalized, real correlation preserved, operation ID reused, shrink source named");
}return 0;}
'''
out.write_text(head+construction+tail.replace('EXPRESSION',expression))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/SmallWindow/Core" \
 "$MF_TMP/test.m" "$MF_ROOT/SmallWindow/Core/MFSmallWindowRequest.m" -o "$MF_TMP/test"
"$MF_TMP/test"
