#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/Shared/MFABICapabilityResolver.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/Shared/MFABICapabilityResolver.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_RUNNER="$MF_TEST_DIR/run.sh"
MF_ADMISSION=$(mktemp /private/tmp/mf-abi-capability-admission.XXXXXX)
trap 'rm -f "$MF_ADMISSION"' EXIT HUP INT TERM

fail() {
    echo "MF ABI capability resolver source test failed: $1" >&2
    exit 1
}

contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq -- "$needle" "$file" || fail "$label"
}

reject() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq -- "$needle" "$file"; then
        fail "$label"
    fi
}

count_exactly() {
    file=$1
    needle=$2
    expected=$3
    label=$4
    actual=$(awk -v needle="$needle" '
        {
            line = $0
            while ((position = index(line, needle)) > 0) {
                count += 1
                line = substr(line, position + length(needle))
            }
        }
        END { print count + 0 }
    ' "$file")
    [ "$actual" -eq "$expected" ] ||
        fail "$label (expected $expected, found $actual)"
}

[ -f "$MF_HEADER" ] || fail 'resolver header is missing'
[ -f "$MF_SOURCE" ] || fail 'resolver source is missing'

contains "$MF_HEADER" 'MFABICapabilityResolve(' \
    'resolver API is missing'
contains "$MF_SOURCE" 'MFFirstDirectMethodInHierarchy' \
    'resolver must locate a direct method in the runtime hierarchy'
contains "$MF_SOURCE" '[[NSString stringWithUTF8String:info.dli_fname] lastPathComponent]' \
    'resolver must reduce dladdr image data to a basename'
contains "$MF_SOURCE" '[types isEqualToString:safeExpectedTypes]' \
    'type admission must use exact NSString equality'
contains "$MF_SOURCE" 'directOwner == expectedLookupOwner' \
    'owner admission must use Class pointer identity'
contains "$MF_SOURCE" '@"offsetDiagnosticOnly": @YES' \
    'offset must remain diagnostic-only'
contains "$MF_SOURCE" 'MFABICapabilityImagePolicyWeChatMiYou' \
    'MiYou image-family policy is missing'
contains "$MF_SOURCE" '[actualImageName hasPrefix:prefix]' \
    'MiYou policy must be prefix-anchored'
contains "$MF_SOURCE" '[actualImageName hasSuffix:suffix]' \
    'MiYou policy must be suffix-anchored'
contains "$MF_SOURCE" 'const NSUInteger hexadecimalLength = 16;' \
    'MiYou policy must require exactly sixteen hex characters'
contains "$MF_SOURCE" 'actualImageName.length != prefix.length + hexadecimalLength +' \
    'MiYou policy must reject non-exact image-name lengths'
contains "$MF_SOURCE" 'MFIsHexadecimalCharacter' \
    'MiYou policy must validate every middle character as hexadecimal'
contains "$MF_SOURCE" 'MFABICapabilityDecisionForInputs' \
    'resolver must use one metadata-to-decision calculation'
contains "$MF_SOURCE" '#if defined(MF_ABI_CAPABILITY_RESOLVER_TESTING)' \
    'decision test seam must remain compile-time test-only'

for prohibited in \
    'objc_msgSend' \
    'NSInvocation' \
    'performSelector' \
    'valueForKey:' \
    'objectForKey:' \
    'object_getIvar' \
    'class_getInstanceVariable' \
    'NSLog' \
    '%p' \
    'fullPath'
do
    reject "$MF_SOURCE" "$prohibited" \
        "resolver must remain receiver-free and privacy-preserving: $prohibited"
done

if grep -Eiq '(^|[[:space:](,])receiver([[:space:]*,)]|$)|App[[:space:]]*\*' \
        "$MF_HEADER" "$MF_SOURCE"; then
    fail 'resolver must not accept a receiver or app object'
fi

sed -n '/^    BOOL admitted = inputs.classAvailable/,/imageMatches;/p' \
    "$MF_SOURCE" > "$MF_ADMISSION"
[ -s "$MF_ADMISSION" ] || fail 'admission expression is missing'
contains "$MF_ADMISSION" 'inputs.classAvailable && inputs.methodAvailable' \
    'admission must require an available class and direct method'
contains "$MF_ADMISSION" 'inputs.ownerIdentityMatches && inputs.typesMatch' \
    'admission must require owner and ABI identity'
contains "$MF_ADMISSION" 'inputs.argumentsMatch && directDispatchMatches && imageMatches' \
    'admission must require direct dispatch and image identity'
if grep -Fqi 'offset' "$MF_ADMISSION"; then
    fail 'admission expression must exclude every offset field'
fi

count_exactly "$MF_MAKEFILE" 'QuickReply/Shared/MFABICapabilityResolver.m' 1 \
    'resolver Makefile membership must be exactly one'
count_exactly "$MF_RUNNER" 'MFABICapabilityResolverSourceTests.sh' 1 \
    'resolver source test runner membership must be exactly one'
count_exactly "$MF_RUNNER" 'MFABICapabilityResolver.m' 2 \
    'resolver must feed its own host test and the QQ registry host test'
