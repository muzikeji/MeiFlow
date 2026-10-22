#!/bin/sh
# Execute the actual WeChat enumeration publication gate with count evidence.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp -d /private/tmp/mf-live-inventory-completeness.XXXXXX)
trap 'rm -rf "$MF_OUTPUT"' EXIT HUP INT TERM
python3 - "$MF_PROJECT_DIR" "$MF_OUTPUT/test.m" <<'PY'
from pathlib import Path
import sys
root, output = map(Path, sys.argv[1:])
s = (root / 'QuickReply/WeChat/MFWeChatSessionInventory.m').read_text()
start = s.index('    BOOL enumerationComplete =')
end = s.index('    BOOL activationContextContract =',start)
gate = s[start:end]
output.write_text('''#import <Foundation/Foundation.h>
#include <assert.h>
static BOOL accepted(NSUInteger reportedCount, NSUInteger enumeratedCount,
    NSUInteger visiblePrimarySessionCount, NSUInteger candidateCount,
    NSUInteger nilCount, NSUInteger exactSessionInfoCount,
    NSUInteger visibilityContractFailureCount) {
    BOOL countWithinBound = reportedCount <= 4096;
    NSMutableArray *rebindCandidates = [NSMutableArray array];
    for (NSUInteger n=0; n<candidateCount; n++) [rebindCandidates addObject:@0];
'''+gate+'''
    (void)nonemptyVisibleInventory;
    return identityMappingComplete;
}
int main(void) { @autoreleasepool {
    assert(accepted(2,2,2,2,0,2,0));
    if (!accepted(2,2,0,0,0,2,0)) {
        puts("FAIL complete nonzero enumeration with all rows structurally hidden must publish empty");
        return 1;
    }
    assert(!accepted(0,0,0,0,0,0,0));
    assert(!accepted(2,1,0,0,0,1,0));
    assert(!accepted(2,2,0,0,1,1,0));
    assert(!accepted(2,2,0,0,0,2,1));
    assert(!accepted(2,2,2,1,0,2,0));
    puts("Live inventory completeness tests passed (actual WeChat gate)");
} return 0; }
''')
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation "$MF_OUTPUT/test.m" -o "$MF_OUTPUT/test"
"$MF_OUTPUT/test"
