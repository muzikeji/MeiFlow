#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-quick-discovery.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cat > "$MF_TMP/runtime.h" <<'HEADER'
#import <Foundation/Foundation.h>
FOUNDATION_EXPORT Class MFQuickItemTestClass(NSString *name);
#define NSClassFromString MFQuickItemTestClass
HEADER
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -I "$MF_ROOT/SmallWindow/Interaction" \
 -include "$MF_TMP/runtime.h" -c "$MF_ROOT/SmallWindow/Interaction/MFSmallWindowQuickItemProvider.m" -o "$MF_TMP/provider.o"
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/SmallWindow/Interaction" \
 "$MF_ROOT/tests/MFQuickItemDiscoveryLifetimeTests.m" "$MF_TMP/provider.o" \
 "$MF_ROOT/SmallWindow/Interaction/MFSmallWindowQuickItem.m" \
 "$MF_ROOT/Runtime/MFSmallWindowFunctionCatalog.m" \
 "$MF_ROOT/SmallWindow/Interaction/MFSmallWindowAppCatalog.m" "$MF_ROOT/Runtime/MFPreferences.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- queued in-flight current; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE" "$MF_TMP"; done
