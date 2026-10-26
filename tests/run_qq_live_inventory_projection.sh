#!/bin/sh
# Execute production QQ admission/pruning block with decoded-row evidence.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp -d /private/tmp/mf-qq-live-projection.XXXXXX)
trap 'rm -rf "$MF_OUTPUT"' EXIT HUP INT TERM
python3 - "$MF_PROJECT_DIR" "$MF_OUTPUT/test.m" <<'PY'
from pathlib import Path
import sys
root, output = map(Path, sys.argv[1:])
runtime=(root/'QuickReply/App/MFPlatformQuickReplyRuntime+Private.h').read_text()  # audit D6: the extension lives in the private header
a=runtime.index('@interface MFPlatformQuickReplyRuntime ()')
b=runtime.index('@end',a)
# audit D6, second step: the QQ availability flag is the QQ adapter's, the completed-publication one the runtime's
qqprivate=(root/'QuickReply/App/MFQQQuickReplyAdapter+Private.h').read_text()
qa=qqprivate.index('@interface MFQQQuickReplyAdapter ()');qb=qqprivate.index('@end',qa)
assert 'qqLiveInventoryAvailable' in qqprivate[qa:qb], 'qqLiveInventoryAvailable must be owned by the QQ adapter, not Session'
assert 'lastCompletedLiveDisplayInventoryAvailable' in runtime[a:b], 'lastCompletedLiveDisplayInventoryAvailable must be owned by Runtime, not Session'
s=(root/'QuickReply/App/MFQQQuickReplyAdapter+Inventory.inc').read_text()
a=s.index('- (BOOL)refreshQQLiveDisplayInventoryFromController:')
s=s[a:]
a=s.index('    if (![contacts isKindOfClass:NSArray.class]')
b=s.index('    Class contactClass',a)
raw_gate=s[a:b]
a=s.index('    NSMutableArray *currentNativeKeys =')
b=s.index('    self.qqDisplayInventoryRevision +=',a)
projection=s[a:b]
if "duplicateRejected" in projection:
    projection += "\n    (void)duplicateRejected; (void)pseudonymRejected;\n"
output.write_text('''#import <Foundation/Foundation.h>
#import "MFQuickReplyLimits.h"
#import "MFQuickReplyLiveDisplayState.h"
#import "MFQQLiveDisplayNativeKey.h"
#import "MFQQStableSessionPseudonym.h"
#include <assert.h>
#import "MFQuickReplyRuntimeStub.h"
// This harness starts after native decoding; diagnostic-only receiver inspection is outside its boundary.
#define NSLog(...) ((void)0)
@interface Material : NSObject
@property(copy) NSData *key;
@end
@implementation Material
@end
@interface Harness : NSObject
@property(strong) Material *qqPseudonymKeyMaterial;
@property(strong) MFQuickReplyLiveDisplayClientRegistry *qqLiveClientRegistry;
@property NSUInteger invalidations;
- (void)invalidateQQLiveDisplayInventory;
- (BOOL)applyKeys:(NSArray *)keys rawCount:(NSUInteger)rawCount invalid:(NSUInteger)invalidCount special:(NSUInteger)specialCount;
@end
MF_RUNTIME_SELF_STUB(Harness)
@implementation Harness
- (void)invalidateQQLiveDisplayInventory { self.invalidations++; }
- (BOOL)applyKeys:(NSArray *)keys rawCount:(NSUInteger)rawCount invalid:(NSUInteger)invalidCount special:(NSUInteger)specialCount {
    NSMutableArray *contacts = [NSMutableArray array];
    for (NSUInteger n=0;n<rawCount;n++) [contacts addObject:@0];
'''+raw_gate+'''
    NSMutableArray *rows=[NSMutableArray array];
    NSMutableDictionary<MFQQLiveDisplayNativeKey *, NSNumber *> *counts=[NSMutableDictionary dictionary];
    for (id key in keys) {
        [rows addObject:@{@"key":key}];
        counts[key]=@(counts[key].unsignedIntegerValue+1);
    }
'''+projection+'''
    return YES;
}
@end
int main(void) { @autoreleasepool {
    Harness *h=[Harness new];h.qqPseudonymKeyMaterial=[Material new];
    h.qqPseudonymKeyMaterial.key=[NSMutableData dataWithLength:32];
    h.qqLiveClientRegistry=[[MFQuickReplyLiveDisplayClientRegistry alloc]initWithProcessGeneration:NSUUID.UUID.UUIDString];
    MFQQLiveDisplayNativeKey *a=[[MFQQLiveDisplayNativeKey alloc]initWithChatType:1 peerUID:@"uid_a123456789012345678901" peerUIN:12345];
    MFQQLiveDisplayNativeKey *b=[[MFQQLiveDisplayNativeKey alloc]initWithChatType:1 peerUID:@"uid_b123456789012345678901" peerUIN:23456];
    assert(a && b && [h applyKeys:@[a] rawCount:1 invalid:0 special:0]);
    NSString *first=[h.qqLiveClientRegistry clientRecordIDForNativeSessionKey:a createIfMissing:NO];
    assert(![h applyKeys:@[b] rawCount:2 invalid:1 special:0]);
    assert([[h.qqLiveClientRegistry clientRecordIDForNativeSessionKey:a createIfMissing:NO] isEqual:first]);
    assert((![h applyKeys:@[b,b] rawCount:2 invalid:0 special:0]));
    assert(h.qqLiveClientRegistry.recordCount==1);
    assert(![h applyKeys:@[] rawCount:0 invalid:0 special:0]);
    assert(h.qqLiveClientRegistry.recordCount==1);
    assert([h applyKeys:@[] rawCount:2 invalid:0 special:2]);
    assert(h.qqLiveClientRegistry.recordCount==0);
    assert([h applyKeys:@[a] rawCount:1 invalid:0 special:0]);
    assert(![[h.qqLiveClientRegistry clientRecordIDForNativeSessionKey:a createIfMissing:NO] isEqual:first]);
    NSMutableArray *nativeBatch=[NSMutableArray array];
    for (NSUInteger index=0;index<63;index++) {
        [nativeBatch addObject:[[MFQQLiveDisplayNativeKey alloc] initWithChatType:1
            peerUID:[NSString stringWithFormat:@"current-native-%lu",(unsigned long)index]
            peerUIN:(int64_t)(200000+index)]];
    }
    MFQQLiveDisplayNativeKey *shortGroup=[[MFQQLiveDisplayNativeKey alloc]
        initWithChatType:2 peerUID:@"1234567" peerUIN:1234567];
    assert(shortGroup);[nativeBatch addObject:shortGroup];
    assert([h applyKeys:nativeBatch rawCount:76 invalid:0 special:12]);
    assert(h.qqLiveClientRegistry.recordCount==64 &&
        [h.qqLiveClientRegistry clientRecordIDForNativeSessionKey:shortGroup createIfMissing:NO].length>0);
    puts("QQ live inventory projection tests passed (actual admission/pruning block)");
}return 0;}
''')
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -I "$MF_PROJECT_DIR/tests/fixtures" -I "$MF_PROJECT_DIR/QuickReply/Shared" -I "$MF_PROJECT_DIR/QuickReply/SpringBoard" -I "$MF_PROJECT_DIR/QuickReply/WeChat" -I "$MF_PROJECT_DIR/QuickReply/App" -I "$MF_PROJECT_DIR/QuickReply/Extension" \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" \
    "$MF_PROJECT_DIR/QuickReply/App/MFQQLiveDisplayNativeKey.m" \
    "$MF_PROJECT_DIR/QuickReply/App/MFQQStableSessionPseudonym.m" \
    "$MF_OUTPUT/test.m" -o "$MF_OUTPUT/test"
"$MF_OUTPUT/test"
