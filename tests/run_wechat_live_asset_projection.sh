#!/bin/sh
# Execute the actual producer's asset/publication decision with its real builder.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp -d /private/tmp/mf-wechat-asset-projection.XXXXXX)
trap 'rm -rf "$MF_OUTPUT"' EXIT HUP INT TERM
python3 - "$MF_PROJECT_DIR" "$MF_OUTPUT/test.m" <<'PY'
from pathlib import Path
import os, re, subprocess, sys
root, output = map(Path,sys.argv[1:])
path='QuickReply/WeChat/MFWeChatLiveDisplayProducer.m'
ref=os.environ.get('MF_LIVE_ASSET_BASELINE')
s=subprocess.check_output(['git','show',f'{ref}:{path}'],cwd=root,text=True) if ref else (root/path).read_text()
a=s.index('    NSUInteger avatarCacheEvicted =')
b=s.index('    NSString *inventorySelectionToken',a)
block=s[a:b]
# The production method now returns display readiness to the bounded inventory
# round. This fixture owns a void projection method and only exercises the
# producer's membership/asset invalidation decision, so preserve the same
# early-return control flow without importing the caller-facing return value.
block=re.sub(
    r'return MFWeChatDisplayProjectionReady\(\s*invalidCandidates,\s*avatarUnavailable,\s*NO\);',
    'return;', block)
block=block.replace('return NO;', 'return;')
output.write_text('''#import <Foundation/Foundation.h>
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#import "MFWeChatLiveDisplayItemBuilder.h"
#include <assert.h>
static const NSTimeInterval MFWeChatTransientInventoryRetentionSeconds = 3.0;
@interface Cache : NSObject
- (NSUInteger)retainOnlyCacheKeys:(NSSet *)keys;
@end
@implementation Cache
- (NSUInteger)retainOnlyCacheKeys:(NSSet *)keys { (void)keys; return 0; }
@end
@interface Harness : NSObject
@property(strong) Cache *avatarCache;
@property(strong) MFWeChatLiveDisplayItemBuilder *itemBuilder;
@property BOOL invalidated;
@property BOOL inventoryAvailable,lastPublishedInventoryAvailable,lastPublicationConfirmed,transientInventoryRetentionScheduled;
@property uint64_t inventoryEpoch;
@property(strong) NSDictionary *contactsByHandle;
@property(strong) NSArray *notificationIdentityRecords;
@property(strong) id routeManagerProxy;
@property(copy) NSString *desiredSelectionToken;
@property(copy) NSArray *result;
- (void)invalidateInventory;
- (void)project:(NSArray *)values nativeKeys:(NSArray *)nativeKeys;
@end
@implementation Harness
- (void)invalidateInventory { self.invalidated=YES; self.inventoryAvailable=NO; }
- (void)project:(NSArray *)values nativeKeys:(NSArray *)nativeKeys {
    self.invalidated=NO;self.inventoryAvailable=YES;self.result=nil;
    NSArray *candidates=nativeKeys;
    NSSet *activeAvatarCacheKeys=[NSSet setWithArray:nativeKeys];
    BOOL inventoryAvailable=YES;
    NSUInteger invalidCandidates=0, avatarUnavailable=candidates.count-values.count;
    (void)inventoryAvailable;(void)invalidCandidates;(void)avatarUnavailable;
'''+block+'''
    (void)avatarCacheEvicted;
    self.result=items;
}
@end
static NSDictionary *Value(NSString *username) {
    return @{@"internalUsername":username,@"nickname":@"A",@"avatarData":[@"a" dataUsingEncoding:NSUTF8StringEncoding],@"ordinal":@0,@"selected":@NO,@"hasUnread":@NO,@"activationAvailable":@YES};
}
int main(void) { @autoreleasepool {
    Harness *h=[Harness new];h.avatarCache=[Cache new];
    h.itemBuilder=[[MFWeChatLiveDisplayItemBuilder alloc]initWithProcessGeneration:NSUUID.UUID.UUIDString key:[NSMutableData dataWithLength:32] keyID:NSUUID.UUID.UUIDString];
    [h project:@[Value(@"wxid_a")] nativeKeys:@[@"wxid_a",@"wxid_b"]];
    if(h.invalidated || h.result.count!=1) { puts("FAIL one missing avatar erased the ready display item"); return 1; }
    NSString *recordA=h.result[0][@"clientRecordID"];
    [h project:@[] nativeKeys:@[@"wxid_a",@"wxid_b"]];
    if(!h.invalidated) { puts("FAIL all missing avatars were treated as authoritative empty inventory"); return 1; }
    assert([[h.itemBuilder existingClientRecordIDForInternalUsername:@"wxid_a"] isEqual:recordA]);
    [h project:@[] nativeKeys:@[]];
    assert(!h.invalidated && h.result!=nil && h.result.count==0);
    puts("WeChat live asset projection tests passed (actual producer decision)");
}return 0;}
''')
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -I "$MF_PROJECT_DIR/QuickReply/Shared" -I "$MF_PROJECT_DIR/QuickReply/SpringBoard" -I "$MF_PROJECT_DIR/QuickReply/WeChat" -I "$MF_PROJECT_DIR/QuickReply/App" -I "$MF_PROJECT_DIR/QuickReply/Extension" \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" \
    "$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatStableSessionPseudonym.m" \
    "$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatLiveDisplayItemBuilder.m" \
    "$MF_OUTPUT/test.m" -o "$MF_OUTPUT/test"
"$MF_OUTPUT/test"
