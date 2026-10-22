#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-presentation-meta.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cat > "$MF_TMP/test.m" <<'EOF'
#import <Foundation/Foundation.h>
#import "Runtime/MFSystemPresentationDiagnostics.h"
#include <assert.h>
static NSUInteger invoked;
@interface TestDisplayLayoutElement:NSObject
- (NSArray *)elements;
- (void)setFrame:(NSRect)frame;
@end
@implementation TestDisplayLayoutElement
- (NSArray*)elements{invoked++;return @[];}
- (void)setFrame:(NSRect)frame{(void)frame;invoked++;}
@end
int main(void){@autoreleasepool{
 NSDictionary *snapshot=[MFSystemPresentationDiagnostics snapshot];BOOL found=NO;
 for(NSDictionary *entry in snapshot[@"classes"])if([entry[@"class"]isEqual:@"TestDisplayLayoutElement"]){
  found=YES;BOOL getter=NO,setter=NO;
  for(NSDictionary *method in entry[@"methods"]){getter|=[method[@"selector"]isEqual:@"elements"];setter|=[method[@"selector"]isEqual:@"setFrame:"]&&[method[@"types"]hasPrefix:@"v"];}assert(getter&&setter);
 }
 assert(found&&invoked==0&&![snapshot[@"privateSelectorsInvoked"]boolValue]);
 puts("PASS runtime presentation ABI snapshot discovers methods without invoking getters/setters");
}}
EOF
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" "$MF_TMP/test.m" "$MF_ROOT/Runtime/MFSystemPresentationDiagnostics.m" "$MF_ROOT/Runtime/MFPrivateABI.m" -o "$MF_TMP/test"
"$MF_TMP/test"
