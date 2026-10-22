#!/bin/sh
# Execute the production WeChat publication completion with Foundation spies.
# MF_LIVE_EPOCH_BASELINE=HEAD reruns against the original source for red evidence.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp -d /private/tmp/mf-live-publication-epoch.XXXXXX)
trap 'rm -rf "$MF_OUTPUT"' EXIT HUP INT TERM
python3 - "$MF_PROJECT_DIR" "$MF_OUTPUT/test.m" <<'PY'
from pathlib import Path
import os, subprocess, sys
root, output = map(Path, sys.argv[1:])
path = 'QuickReply/WeChat/MFWeChatLiveDisplayProducer.m'
ref = os.environ.get('MF_LIVE_EPOCH_BASELINE')
s = subprocess.check_output(['git','show',f'{ref}:{path}'],cwd=root,text=True) if ref else (root/path).read_text()
a = s.index('        completion:^(BOOL accepted,',s.index('publishLiveDisplayItems:items'))
b = s.index('    }];',a)
callback = s[a:b].replace('        completion:', '',1) + '    }'
submission_start = s.index('    self.publishInFlight = YES;', s.index('publishInventoryCandidates:'))
submission_end = s.index('    uint64_t revision =', submission_start)
submission = s[submission_start:submission_end]
gate_start = s.index('    if (self.lastPublicationConfirmed &&') + len('    if (')
gate_end = s.index(') {', gate_start)
gate = s[gate_start:gate_end]
helper=''
needle='static NSDictionary<NSString *, id> *MFWeChatLiveContactsByHandle('
if needle in s:
 a=s.index(needle);b=s.index('\n}\n',a)+3;helper=s[a:b]
output.write_text('''#import <Foundation/Foundation.h>
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
'''+helper+'''
@interface EpochHarness : NSObject
@property uint64_t revision;
@property uint64_t inventoryEpoch;
@property BOOL publishInFlight;
@property BOOL lastPublishedInventoryAvailable;
@property BOOL lastPublicationConfirmed;
@property(copy) NSArray *lastPublishedItems,*lastPublishedMappings;
@property(copy) NSDictionary *contactsByHandle;
@property(strong) id routeManagerProxy;
@property(copy) NSString *appliedSelectionToken;
@property(copy) NSArray *notificationIdentityRecords;
- (void)drainPendingInventory;
- (void)drainSelectionDelta;
- (void)beginFlight;
- (BOOL)canSkip:(NSArray *)items available:(BOOL)inventoryAvailable;
- (BOOL)run;
@end
@implementation EpochHarness
- (void)drainPendingInventory {}
- (void)drainSelectionDelta {}
- (void)beginFlight {
'''+submission+'''
}
- (BOOL)canSkip:(NSArray *)items available:(BOOL)inventoryAvailable {
    (void)inventoryAvailable;
    return ('''+gate+''');
}
- (BOOL)run {
    NSString *recordID = NSUUID.UUID.UUIDString;
    NSString *handle = NSUUID.UUID.UUIDString;
    id contact = [NSObject new];
    NSArray *items = @[@{@"clientRecordID": recordID}];
    NSDictionary *capturedContactsByRecordID = @{recordID:contact};
    NSArray *capturedIdentityRecords = @[@{@"clientRecordID":recordID}];
    NSString *capturedSelectionToken = recordID;
    id capturedRouteManagerProxy = [NSObject new];
    uint64_t revision = 1, inventoryEpoch = 1;
    BOOL inventoryAvailable = YES, routeReady = YES;
    (void)inventoryAvailable; (void)inventoryEpoch;
    self.revision = 0;
    self.lastPublicationConfirmed = YES;
    self.lastPublishedInventoryAvailable = NO;
    [self beginFlight];
    self.inventoryEpoch = 2;
    self.contactsByHandle = @{};
    self.notificationIdentityRecords = @[];
    self.lastPublishedItems = @[];
    __weak typeof(self) weakSelf = self;
    void (^completion)(BOOL, NSArray *, NSString *) = '''+callback+''';
    NSArray *mappings = @[@{@"clientRecordID":recordID,@"opaqueHandle":handle}];
    completion(YES,mappings,@"accepted");
    if (self.contactsByHandle.count || self.notificationIdentityRecords.count ||
        self.lastPublishedItems.count) {
        puts("FAIL late inventory completion restored contact capability after invalidation");
        return NO;
    }
    if ([self canSkip:@[] available:NO]) {
        puts("FAIL pending unavailable revision skipped after a stale accepted publication");
        return NO;
    }
    self.inventoryEpoch = 1;
    completion(YES,mappings,@"accepted");
    if (self.contactsByHandle.count != 1 || self.contactsByHandle[handle] != contact) {
        puts("FAIL current inventory completion did not install contact capability");
        return NO;
    }
    if (![self canSkip:items available:YES]) {
        puts("FAIL confirmed unchanged publication lost its dedup optimization");
        return NO;
    }
    [self beginFlight];
    completion(NO,@[],@"transport-exhausted");
    if ([self canSkip:items available:YES]) {
        puts("FAIL uncertain failed publication reused old server-state dedup cache");
        return NO;
    }
    puts("Live inventory publication epoch tests passed (actual WeChat completion + submission + dedup)");
    return YES;
}
@end
int main(void) { @autoreleasepool { return [[EpochHarness new] run] ? 0 : 1; } }
''')
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation "$MF_OUTPUT/test.m" -o "$MF_OUTPUT/test"
"$MF_OUTPUT/test"
