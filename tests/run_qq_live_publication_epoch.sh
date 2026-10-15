#!/bin/sh
# Real QQ submission, completion and unchanged gate with Foundation state spies.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp -d /private/tmp/mf-qq-publication-epoch.XXXXXX)
trap 'rm -rf "$MF_OUTPUT"' EXIT HUP INT TERM
python3 - "$MF_PROJECT_DIR" "$MF_OUTPUT/test.m" <<'PY'
from pathlib import Path
import sys
root, output = map(Path,sys.argv[1:])
s=(root/'QuickReply/MFPlatformQuickReplyRuntime.m').read_text()
s=s[s.index('- (void)publishQQLiveDisplaySessions {'):]
a=s.index('        completion:^(BOOL accepted,')
b=s.index('    }];',a)
callback=s[a:b].replace('        completion:','',1)+'    }'
a=s.index('    self.publishInFlight = YES;')
b=s.index('    __weak typeof(self)',a)
submission=s[a:b]
a=s.index('    if (self.liveDisplayHasCompletedPublication')+len('    if (')
b=s.index(') {',a)
gate=s[a:b]
output.write_text('''#import <Foundation/Foundation.h>
@interface MFPlatformQuickReplySession:NSObject
@property uint64_t qqDisplayInventoryRevision;
@property(copy) NSString *opaqueHandle;
@end
@implementation MFPlatformQuickReplySession
@end
@interface Material:NSObject
@property(copy) NSString *keyID;
@end
@implementation Material
@end
@interface Harness:NSObject
@property(copy) NSString *processGeneration;
@property(strong) Material *qqPseudonymKeyMaterial;
@property uint64_t qqDisplayInventoryRevision;
@property uint64_t liveDisplayPublicationRevision,clientConnectionRevision;
@property BOOL publishInFlight;
@property BOOL publishPending;
@property BOOL liveDisplayHasCompletedPublication;
@property BOOL lastCompletedLiveDisplayInventoryAvailable;
@property(copy) NSArray *lastCompletedLiveDisplayItems;
@property(strong) NSMutableDictionary<NSString *,MFPlatformQuickReplySession *> *sessionsByIdentity;
@property(strong) NSMutableDictionary<NSString *,MFPlatformQuickReplySession *> *sessionsByHandle;
@property(copy) NSDictionary *recordIDsByServerHandle;
- (void)publishQQLiveDisplaySessions;
- (void)rememberServerHandleMappings:(NSArray *)mappings;
- (void)beginFlight;
- (BOOL)canSkip:(NSArray *)items available:(BOOL)inventoryAvailable;
- (BOOL)run;
@end
@implementation Harness
- (void)publishQQLiveDisplaySessions {}
- (void)rememberServerHandleMappings:(NSArray *)mappings {(void)mappings;}
- (void)beginFlight {
'''+submission+'''
}
- (BOOL)canSkip:(NSArray *)items available:(BOOL)inventoryAvailable {
    return ('''+gate+''');
}
- (BOOL)run {
    NSString *recordID=NSUUID.UUID.UUIDString,*handle=NSUUID.UUID.UUIDString;
    NSString *generation=NSUUID.UUID.UUIDString,*pseudonymKeyID=NSUUID.UUID.UUIDString;
    self.processGeneration=generation;
    self.qqPseudonymKeyMaterial=[Material new];self.qqPseudonymKeyMaterial.keyID=pseudonymKeyID;
    uint64_t inventoryRevision=1, publicationRevision=1, connectionRevision=0;
    BOOL inventoryAvailable=YES;
    BOOL submittedRouteCapabilityReady=YES,submittedC2CRouteCapabilityReady=YES,submittedGroupRouteCapabilityReady=NO,selectedChatTypeSupported=YES;
    NSUInteger submittedActivationAvailableCount=1,submittedC2CActivationAvailableCount=1,submittedGroupActivationAvailableCount=0;
    NSArray *submittedItems=@[@{@"clientRecordID":recordID}];
    MFPlatformQuickReplySession *session=[MFPlatformQuickReplySession new];
    session.qqDisplayInventoryRevision=1;
    NSDictionary *capturedSessions=@{recordID:session};
    self.sessionsByIdentity=[capturedSessions mutableCopy];
    self.sessionsByHandle=[NSMutableDictionary dictionary];
    self.lastCompletedLiveDisplayItems=@[];
    self.lastCompletedLiveDisplayInventoryAvailable=NO;
    self.liveDisplayHasCompletedPublication=YES;
    self.liveDisplayPublicationRevision=publicationRevision;
    [self beginFlight];
    self.qqDisplayInventoryRevision=2;
    __weak typeof(self) weakSelf=self;
    void (^completion)(BOOL,NSArray *,NSString *)='''+callback+''';
    NSArray *mappings=@[@{@"clientRecordID":recordID,@"opaqueHandle":handle}];
    completion(YES,mappings,@"accepted");
    if(self.sessionsByHandle.count || [self canSkip:@[] available:NO]) {
        puts("FAIL QQ pending unavailable revision skipped or stale handles installed after old acceptance");return NO;
    }
    self.qqDisplayInventoryRevision=1;
    completion(YES,mappings,@"accepted");
    if(self.sessionsByHandle[handle]!=session || ![self canSkip:submittedItems available:YES]) {
        puts("FAIL QQ current acceptance must install handles and restore unchanged dedup");return NO;
    }
    [self beginFlight];
    completion(NO,@[],@"transport-exhausted");
    if([self canSkip:submittedItems available:YES]) {
        puts("FAIL QQ uncertain failed publication reused old server-state dedup cache");return NO;
    }
    self.clientConnectionRevision++;
    [self.sessionsByHandle removeAllObjects];
    completion(YES,mappings,@"accepted");
    if(self.sessionsByHandle.count || [self canSkip:submittedItems available:YES]) {
        puts("FAIL QQ old connection acceptance must not reinstall retired mappings or confirmation");return NO;
    }
    puts("QQ live publication epoch tests passed (actual submission + completion + dedup)");return YES;
}
@end
int main(void) { @autoreleasepool {return [[Harness new]run]?0:1;} }
''')
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation "$MF_OUTPUT/test.m" -o "$MF_OUTPUT/test"
"$MF_OUTPUT/test"
