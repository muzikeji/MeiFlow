#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatSessionInventory.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatSessionInventory.m"
MF_DISPLAY_REGISTRY="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatDisplayCapabilityRegistry.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChat session-inventory source test failed: $1" >&2
    exit 1
}

contains() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

excludes() {
    if grep -Fq -- "$2" "$1"; then
        fail "$3"
    fi
}

count_exactly() {
    actual=$(grep -Fc -- "$2" "$1" || true)
    [ "$actual" -eq "$3" ] ||
        fail "$4 (expected $3, found $actual)"
}

count_fixed_occurrences() {
    actual=$(awk -v needle="$2" '
        {
            line = $0
            while (length(needle) > 0 &&
                    (position = index(line, needle)) > 0) {
                count += 1
                line = substr(line, position + length(needle))
            }
        }
        END { print count + 0 }
    ' "$1")
    [ "$actual" -eq "$3" ] ||
        fail "$4 (expected $3, found $actual)"
}

count_regex_occurrences() {
    actual=$({ grep -Eo -- "$2" "$1" || true; } | awk 'END { print NR }')
    [ "$actual" -eq "$3" ] ||
        fail "$4 (expected $3, found $actual)"
}

materialize_direct_quoted_headers_and_source() {
    source_file=$1
    source_directory=$(dirname "$source_file")
    while IFS= read -r source_line || [ -n "$source_line" ]; do
        case "$source_line" in
            '#import "'*'"'|'#include "'*'"')
                header_name=${source_line#*'"'}
                header_name=${header_name%%'"'*}
                header_path="$source_directory/$header_name"
                if [ ! -f "$header_path" ]; then
                    echo "missing direct quoted header: $header_path" >&2
                    return 1
                fi
                awk '
                    /^[[:space:]]*#[[:space:]]*(include|import)[[:space:]]/ {
                        print ""
                        next
                    }
                    { print }
                ' "$header_path"
                ;;
            '#import <'*'>'|'#include <'*'>')
                printf '\n'
                ;;
            *)
                printf '%s\n' "$source_line"
                ;;
        esac
    done < "$source_file"
}

extract_abi189_contract_invocations() {
    awk '
        {
            source = source $0 "\n"
        }
        END {
            needle = "MFInventoryEmitABI189Contract("
            cursor = 1
            while ((relative = index(substr(source, cursor), needle)) > 0) {
                start = cursor + relative - 1
                depth = 0
                inString = 0
                escaped = 0
                invocation = ""
                for (indexInSource = start;
                     indexInSource <= length(source);
                     indexInSource += 1) {
                    character = substr(source, indexInSource, 1)
                    invocation = invocation character
                    if (inString) {
                        if (escaped) {
                            escaped = 0
                        } else if (character == "\\") {
                            escaped = 1
                        } else if (character == "\"") {
                            inString = 0
                        }
                        continue
                    }
                    if (character == "\"") {
                        inString = 1
                        continue
                    }
                    if (character == "(") {
                        depth += 1
                    } else if (character == ")") {
                        depth -= 1
                        if (depth == 0) {
                            break
                        }
                    }
                }
                if (depth != 0 || inString) {
                    exit 1
                }
                gsub(/[[:space:]]+/, "", invocation)
                print invocation
                cursor = indexInSource + 1
            }
        }
    ' "$1"
}

assert_abi189_metadata_allowlist() {
    awk '
        function allowed_function(name) {
            return name == "MFInventoryABI189ClassSnapshot" ||
                name == "NSClassFromString" ||
                name == "class_getSuperclass" ||
                name == "NSStringFromClass" ||
                name == "MFInventoryEmitABI189ClassSnapshot" ||
                name == "NSLog" ||
                name == "MFInventoryEmitABI189Contract" ||
                name == "MFABIContractMetadataSnapshot" ||
                name == "MFInventoryEmitABI189Metadata" ||
                name == "if" || name == "for"
        }
        function allowed_property(receiver, property) {
            return (receiver == "name" && property == "length") ||
                (receiver == "chain" && property == "count") ||
                (receiver == "expectedOffset" &&
                    property == "unsignedLongLongValue")
        }
        function allowed_message(receiver, selector) {
            return (receiver == "NSMutableArray" && selector == "array") ||
                (receiver == "chain" && selector == "addObject:") ||
                (receiver == "chain" &&
                    selector == "componentsJoinedByString:") ||
                (receiver == "snapshot" && selector == "boolValue") ||
                (receiver == "snapshot" &&
                    selector == "unsignedIntegerValue") ||
                (receiver == "snapshot" &&
                    selector == "unsignedLongLongValue") ||
                (receiver == "snapshot" &&
                    selector == "isEqualToString:")
        }
        function strip_strings(text,    output, indexInText, character,
                               inString, escaped) {
            output = ""
            for (indexInText = 1;
                 indexInText <= length(text);
                 indexInText += 1) {
                character = substr(text, indexInText, 1)
                if (inString) {
                    if (escaped) {
                        escaped = 0
                    } else if (character == "\\") {
                        escaped = 1
                    } else if (character == "\"") {
                        inString = 0
                    }
                    continue
                }
                if (character == "\"") {
                    inString = 1
                    continue
                }
                output = output character
            }
            return output
        }
        {
            source = source $0 "\n"
        }
        END {
            code = strip_strings(source)
            gsub(/[[:space:]]+/, " ", code)

            properties = code
            while (match(properties,
                    /[A-Za-z_][A-Za-z0-9_]*[ ]*\.[ ]*[A-Za-z_][A-Za-z0-9_]*/)) {
                propertyToken = substr(properties, RSTART, RLENGTH)
                gsub(/[ ]+/, "", propertyToken)
                split(propertyToken, propertyParts, ".")
                if (!allowed_property(propertyParts[1], propertyParts[2])) {
                    printf "unrecognized dot property: %s.%s\n",
                        propertyParts[1], propertyParts[2] > "/dev/stderr"
                    bad = 1
                }
                properties = substr(properties, RSTART + RLENGTH)
            }

            messages = code
            while (match(messages,
                    /\[[A-Za-z_][A-Za-z0-9_]*(\[\])?[ ]+[A-Za-z_][A-Za-z0-9_]*:?/)) {
                token = substr(messages, RSTART, RLENGTH)
                sub(/^\[/, "", token)
                receiver = token
                sub(/[ ].*$/, "", receiver)
                sub(/\[\]$/, "", receiver)
                selector = token
                sub(/^[^ ]+[ ]+/, "", selector)
                if (!allowed_message(receiver, selector)) {
                    printf "unrecognized Objective-C message: %s %s\n",
                        receiver, selector > "/dev/stderr"
                    bad = 1
                }
                messages = substr(messages, RSTART + RLENGTH)
            }

            for (bracketIndex = 1;
                 bracketIndex <= length(code);
                 bracketIndex += 1) {
                if (substr(code, bracketIndex, 1) != "[") {
                    continue
                }
                tail = substr(code, bracketIndex)
                arrayLiteral = bracketIndex > 1 &&
                    substr(code, bracketIndex - 1, 1) == "@"
                snapshotSubscript = bracketIndex > 8 &&
                    substr(code, bracketIndex - 8, 9) == "snapshot["
                allowedReceiver = tail ~ /^\[NSMutableArray[[:space:]]/ ||
                    tail ~ /^\[chain[[:space:]]/ ||
                    tail ~ /^\[snapshot\[/
                if (!arrayLiteral && !snapshotSubscript &&
                    !allowedReceiver) {
                    printf "unrecognized Objective-C bracket receiver\n" > "/dev/stderr"
                    bad = 1
                }
            }
            if (code ~ /\[\[/ || code ~ /\[\(/ ||
                code ~ /\[[A-Za-z_][A-Za-z0-9_]*\(/) {
                printf "unrecognized Objective-C receiver expression\n" > "/dev/stderr"
                bad = 1
            }

            calls = code
            while (match(calls,
                    /[A-Za-z_][A-Za-z0-9_]*[ ]*\(/)) {
                call = substr(calls, RSTART, RLENGTH)
                sub(/[ ]*\($/, "", call)
                if (!allowed_function(call)) {
                    printf "unrecognized function call: %s\n",
                        call > "/dev/stderr"
                    bad = 1
                }
                calls = substr(calls, RSTART + RLENGTH)
            }
            if (code ~ /\)[[:space:]]*\(/) {
                printf "function-pointer or cast-call shape\n" > "/dev/stderr"
                bad = 1
            }
            if (bad) exit 1
        }
    ' "$1" || fail "candidate-189 metadata crossed its structural call allowlist"
}

assert_sequence() {
    file=$1
    first=$2
    second=$3
    third=$4
    fourth=$5
    label=$6
    awk -v first="$first" -v second="$second" \
        -v third="$third" -v fourth="$fourth" '
        stage == 0 && index($0, first) > 0 { stage = 1; next }
        stage == 1 && index($0, second) > 0 { stage = 2; next }
        stage == 2 && index($0, third) > 0 { stage = 3; next }
        stage == 3 && index($0, fourth) > 0 { stage = 4 }
        END { if (stage != 4) exit 1 }
    ' "$file" || fail "$label"
}

[ -f "$MF_SOURCE" ] || fail "probe source is missing"
[ -f "$MF_HEADER" ] || fail "probe header is missing"
[ -f "$MF_DISPLAY_REGISTRY" ] || fail "display registry source is missing"
contains "$MF_MAKEFILE" 'QuickReply/WeChat/MFWeChatSessionInventory.m' \
    "probe must be linked"
contains "$MF_SOURCE" '#import "../Shared/MFQuickReplyPlatform.h"' \
    "inventory must import centralized platform identity"
contains "$MF_SOURCE" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "inventory must use centralized platform process identity"
contains "$MF_SOURCE" 'MFQuickReplyPlatformWeChat' \
    "inventory must request exact WeChat process identity"
contains "$MF_SOURCE" '#import "../Shared/MFABIContractMetadata.h"' \
    "inventory must consume the receiver-free ABI metadata helper"
contains "$MF_SOURCE" '#import "../Shared/MFABICapabilityResolver.h"' \
    "inventory must consume the reviewed receiver-free capability resolver"
for obsolete in MFInventoryBundleIdentifier MFInventoryVersion \
                MFInventoryBuild CFBundleShortVersionString \
                CFBundleVersion 8.0.75; do
    excludes "$MF_SOURCE" "$obsolete" \
        "inventory must not retain version admission token $obsolete"
done
excludes "$MF_HEADER" 'Exact-build' \
    "inventory header must describe capability admission"
contains "$MF_SOURCE" 'MFQuickReplySessionCountSafetyLimit' \
    "reported count must retain an ABI corruption safety ceiling"
excludes "$MF_SOURCE" 'MFInventoryMaximumSampleCount' \
    "visible session enumeration must not retain the old 32-item sample cap"
contains "$MF_SOURCE" 'index < (NSUInteger)reportedCount' \
    "the exact session manager reported set must be enumerated in full"
contains "$MF_SOURCE" 'enumeratedCount += 1' \
    "completion evidence must count every attempted reported session"
contains "$MF_SOURCE" 'MFInventorySessionInfoIsChatSessionOffset = 66321620' \
    "session-type diagnostics must use the device-proven isChatSession getter"
contains "$MF_SOURCE" 'MFInventorySessionInfoIsHiddenOffset = 66321240' \
    "visible chat admission must use the device-proven isHidden getter"
contains "$MF_SOURCE" 'MFInventorySessionInfoIsInChatBoxOffset = 66320888' \
    "visible chat admission must use the device-proven isInChatBox getter"
contains "$MF_SOURCE" 'if (isHidden)' \
    "hidden session records must be rejected before identity reads"
excludes "$MF_SOURCE" 'if (!isChatSession)' \
    "session type must not exclude public or service entries from the primary list"
contains "$MF_SOURCE" 'if (isInChatBox)' \
    "sessions folded into ChatBox must be excluded from the primary list"
contains "$MF_SOURCE" 'visiblePrimarySessionCount += 1' \
    "every structurally visible primary-list record must be counted"
contains "$MF_SOURCE" 'chatSessionCount += 1' \
    "chat-session type must remain bounded diagnostic evidence"
contains "$MF_SOURCE" 'nonChatSessionCount += 1' \
    "non-chat primary-list records must remain visible and counted"
contains "$MF_SOURCE" 'enumeratedCount == (NSUInteger)reportedCount' \
    "partial enumeration must not replace the last complete visible set"
contains "$MF_SOURCE" 'exactSessionInfoCount == (NSUInteger)reportedCount' \
    "every reported item must remain the exact proven session-info class"
contains "$MF_SOURCE" 'rebindCandidates.count == visiblePrimarySessionCount' \
    "identity mapping must cover every admitted primary-list entry before handoff"
contains "$MF_SOURCE" '@"contact": exactContactValue ?: NSNull.null' \
    "missing native contact anchors must remain representable without dropping identity"
contains "$MF_SOURCE" 'isChatSessionDiagnosticOnly=1' \
    "completion evidence must declare that session type is not an admission gate"
contains "$MF_SOURCE" 'BOOL nonemptyVisibleInventory = reportedCount > 0 &&' \
    "an unexpected zero projection must preserve the previous complete store"
contains "$MF_SOURCE" 'identityMappingComplete = enumerationComplete && reportedCount > 0 &&' \
    "only a successful nonzero native enumeration may authorize an empty projection"
contains "$MF_SOURCE" 'sharedProducer] invalidateInventory]' \
    "unavailable inventory must invalidate old display capability"
contains "$MF_SOURCE" 'MFInventoryMaximumClassChainDepth = 8' \
    "runtime class-chain evidence must be bounded"
contains "$MF_SOURCE" 'MFInventoryMaximumSessionInfoMethodCount = 64' \
    "MMSessionInfo method metadata must be bounded"
contains "$MF_SOURCE" 'MFInventoryMaximumSessionInfoPropertyCount = 64' \
    "MMSessionInfo property metadata must be bounded"
contains "$MF_SOURCE" 'MFInventoryMaximumContactMetadataClassCount = 2' \
    "contact metadata must be limited to CContact and CBaseContact"
contains "$MF_SOURCE" 'MFInventoryMaximumContactMethodScanCount = 1024' \
    "contact method metadata scanning must be bounded"
contains "$MF_SOURCE" 'MFInventoryMaximumContactPropertyScanCount = 256' \
    "contact property metadata scanning must be bounded"
contains "$MF_SOURCE" 'MFInventoryMaximumNicknameCandidateCount = 32' \
    "nickname ABI candidates must be bounded"
contains "$MF_SOURCE" 'MFInventoryInitialDelay = 0.35' \
    "live inventory must begin promptly after WeChat process startup"
contains "$MF_SOURCE" 'MFInventoryRetryDelay = 0.40' \
    "an early unavailable runtime must retry on one short bounded cadence"
contains "$MF_SOURCE" 'MFInventoryMaximumStartupAttempts = 6' \
    "startup readiness retries must remain bounded"
contains "$MF_SOURCE" 'reason:@"private-contract-not-ready"' \
    "private ABI readiness failure must defer without invoking unmatched methods"
contains "$MF_SOURCE" '@"identity-inventory-not-ready"' \
    "incomplete identity enumeration must retry instead of becoming authoritative"
contains "$MF_SOURCE" '@"display-projection-not-ready"' \
    "transient contact/avatar readiness must keep the bounded inventory round alive"
contains "$MF_SOURCE" 'self.invocationFinished = YES;' \
    "the probe must settle after success or bounded retry exhaustion"
excludes "$MF_SOURCE" 'delayMs=6000' \
    "Dock startup must not retain the obsolete fixed six-second delay"
contains "$MF_DISPLAY_REGISTRY" 'MFABICapabilityResolve(' \
    "every production private call must use the reviewed ABI resolver"
# The descriptor dictionary is built by the shared resolver since 436.
contains "$MF_PROJECT_DIR/QuickReply/Shared/MFABICapabilityResolver.m" '@"diagnosticOffset": @(diagnosticOffset)' \
    "production capabilities must retain diagnostic offset evidence"
contains "$MF_DISPLAY_REGISTRY" 'owner, types, arguments, image, imagePolicy, diagnosticOffset);' \
    "WeChat descriptors must pass their diagnostic offset to the shared resolver"
excludes "$MF_DISPLAY_REGISTRY" '@"requiredOffset"' \
    "production capabilities must not admit by a required offset"
contains "$MF_SOURCE" 'MFInventoryClassBelongsToFamily' \
    "private receiver calls must require a proven runtime class family"
contains "$MF_SOURCE" 'MFInventoryContextGetServiceOffset = 361882672' \
    "MMContext service lookup must use the device-proven implementation"
contains "$MF_SOURCE" 'MFInventoryWrapperMethodSignatureOffset = 361826088' \
    "wrapper signature lookup must use the device-proven implementation"
contains "$MF_SOURCE" 'MFInventoryGetSessionByUsernameOffset = 64873332' \
    "on-demand contact lookup must use the device-proven session-manager implementation"
contains "$MF_SOURCE" 'MFInventorySessionInfoContactOffset = 66321956' \
    "MMSessionInfo contact getter must use the device-proven implementation"
contains "$MF_SOURCE" 'MFInventorySessionInfoUsernameOffset = 66321860' \
    "MMSessionInfo username getter must use the device-proven implementation"
contains "$MF_DISPLAY_REGISTRY" '@"MMContext", @"getService:", NO, @"MMContext"' \
    "service lookup must require the exact MMContext receiver ABI"
contains "$MF_DISPLAY_REGISTRY" '@"MMSessionInfo", @"m_contact", NO, @"MMSessionInfo"' \
    "MMSessionInfo contact getter must require the exact receiver ABI"
contains "$MF_DISPLAY_REGISTRY" 'MFABICapabilityImagePolicyExact, 66321956' \
    "MMSessionInfo contact getter must retain diagnostic offset evidence"
contains "$MF_DISPLAY_REGISTRY" '@"MMSessionInfo", @"m_nsUserName", NO, @"MMSessionInfo"' \
    "MMSessionInfo username getter must require the exact receiver ABI"
contains "$MF_DISPLAY_REGISTRY" 'MFABICapabilityImagePolicyExact, 66321860' \
    "MMSessionInfo username getter must retain diagnostic offset evidence"
contains "$MF_DISPLAY_REGISTRY" '@"MMNewSessionMgr", @"GetSessionByUserName:", NO' \
    "on-demand contact lookup must require the exact MMNewSessionMgr ABI"
contains "$MF_DISPLAY_REGISTRY" 'MFABICapabilityImagePolicyExact, 64873332' \
    "on-demand contact lookup must retain diagnostic offset evidence"
contains "$MF_SOURCE" 'if (contextExactClass)' \
    "service lookup must be gated by the exact proven MMContext receiver"
contains "$MF_SOURCE" 'if (sessionManagerClassFamily)' \
    "session reads must be gated by the session-manager family"
contains "$MF_SOURCE" 'if (serviceWrapperExactClass)' \
    "signature lookup must require the exact proven wrapper"
contains "$MF_SOURCE" 'methodSignatureImplementation)(sessionManager' \
    "signature lookup must call only the verified wrapper implementation"
contains "$MF_SOURCE" 'countSignatureReturned=%d countSignatureMatches=%d countSignature=%@' \
    "count signature evidence must be logged"
contains "$MF_SOURCE" 'indexSignatureReturned=%d indexSignatureMatches=%d indexSignature=%@' \
    "index signature evidence must be logged"
contains "$MF_SOURCE" 'quick-reply-contact-resolution-context event=session-manager-service' \
    "the correct session-manager forwarding contract must be logged separately"
contains "$MF_SOURCE" 'lookupSignatureReturned=%d lookupSignatureMatches=%d lookupSignature=%@' \
    "the session-manager proxy lookup signature must be explicit evidence"
contains "$MF_SOURCE" 'resultApplied=0 anchorMutated=0 navigationMutated=0 managerMessageInvoked=0' \
    "candidate 32 session lookup context must remain diagnostic-only"
if sed -n '/_inventoryReady =/,/_nicknameReady =/p' \
        "$MF_DISPLAY_REGISTRY" | grep -Fq \
            'MFWeChatDisplayCapabilitySessionByUsername'; then
    fail "diagnostic lookup ABI must not gate the established inventory path"
fi

# Candidate 189 must emit the complete receiver-free ABI boundary once, before
# established inventory admission can reject the current runtime. The helper
# inputs are literal/current production contracts; the snapshot may observe
# runtime metadata but must never invoke or read an object value.
contains "$MF_SOURCE" '@property (nonatomic, assign) BOOL abiMetadataEmitted;' \
    "ABI metadata must have an explicit one-shot state"
count_fixed_occurrences "$MF_SOURCE" 'MFInventoryEmitABI189Metadata();' 1 \
    "the one-shot ABI metadata boundary must have one call site"
count_fixed_occurrences "$MF_SOURCE" 'self.abiMetadataEmitted = YES;' 1 \
    "ABI metadata must have exactly one state write and it must arm once"
count_regex_occurrences "$MF_SOURCE" \
    'self[.]abiMetadataEmitted[[:space:]]*=' 1 \
    "ABI metadata state must never be reset"
count_fixed_occurrences "$MF_SOURCE" 'abiMetadataEmitted' 3 \
    "ABI metadata state must have only its property, guard, and one YES write"
excludes "$MF_SOURCE" 'self.abiMetadataEmitted = NO;' \
    "ABI metadata state must never reset through property assignment"
excludes "$MF_SOURCE" 'setAbiMetadataEmitted:' \
    "ABI metadata state must never reset through its setter"
excludes "$MF_SOURCE" '_abiMetadataEmitted' \
    "ABI metadata state must never bypass its one-shot property write"
assert_sequence "$MF_SOURCE" \
    'if (!self.abiMetadataEmitted)' \
    'self.abiMetadataEmitted = YES;' \
    'MFInventoryEmitABI189Metadata();' \
    'if (!allContracts)' \
    "ABI metadata must be marked and emitted before inventory rejection"

inventory_test_temp_dir=$(mktemp -d /private/tmp/mf-wechat-inventory-tests.XXXXXX)
trap 'rm -rf "$inventory_test_temp_dir"' EXIT HUP INT TERM
metadata_slice="$inventory_test_temp_dir/abi-189-slice.m"
metadata_function="$inventory_test_temp_dir/abi-189-function.m"
metadata_slice_preprocessed="$inventory_test_temp_dir/abi-189-slice-preprocessed.m"
metadata_function_preprocessed="$inventory_test_temp_dir/abi-189-function-preprocessed.m"
metadata_invocations="$inventory_test_temp_dir/abi-189-invocations.txt"
capability_translation_input="$inventory_test_temp_dir/capability-translation-input.m"
capability_translation_preprocessed="$inventory_test_temp_dir/capability-translation-preprocessed.m"
sed -n '/static NSDictionary<NSString \*, id> \*MFInventoryABI189ClassSnapshot(/,/^static void MFInventoryEmitCapability190Contract(/p' \
    "$MF_SOURCE" | sed '$d' > "$metadata_slice"
awk '
    /^static void MFInventoryEmitABI189Metadata\(void\) \{/ {
        inside = 1
    }
    inside {
        print
        opens = $0
        closes = $0
        openCount = gsub(/\{/, "{", opens)
        closeCount = gsub(/\}/, "}", closes)
        depth += openCount - closeCount
        if (depth == 0) {
            exit
        }
    }
' "$MF_SOURCE" > "$metadata_function"
[ -s "$metadata_slice" ] || fail "candidate-189 metadata slice is missing"
[ -s "$metadata_function" ] || fail "candidate-189 emitter function is missing"
cc -E -P -x objective-c "$metadata_slice" > "$metadata_slice_preprocessed"
cc -E -P -x objective-c "$metadata_function" > \
    "$metadata_function_preprocessed"
extract_abi189_contract_invocations "$metadata_function_preprocessed" > \
    "$metadata_invocations"
[ -s "$metadata_slice_preprocessed" ] ||
    fail "candidate-189 preprocessed metadata slice is missing"
[ -s "$metadata_function_preprocessed" ] ||
    fail "candidate-189 preprocessed emitter function is missing"
[ -s "$metadata_invocations" ] ||
    fail "candidate-189 executable contract invocations are missing"
count_fixed_occurrences "$metadata_invocations" 'MFInventoryEmitABI189Contract(' 18 \
    "candidate-189 emitter must contain exactly eleven inventory and seven downstream rows"

for exact_invocation in \
    'MFInventoryEmitABI189Contract(@"MMServiceCenter",@"defaultCenter",YES,@"MMServiceCenter",@"@@:",2,@"GMLite-90786a3f84f28c65-MiYou.dylib",@(MFInventoryDefaultCenterOffset),NO)' \
    'MFInventoryEmitABI189Contract(@"MMContext",@"getService:",NO,@"MMContext",@"@24@0:8#16",3,@"WeChat",@(MFInventoryContextGetServiceOffset),NO)' \
    'MFInventoryEmitABI189Contract(@"MMServiceWrapper",@"methodSignatureForSelector:",NO,@"MMServiceWrapper",@"@24@0:8:16",3,@"WeChat",@(MFInventoryWrapperMethodSignatureOffset),NO)' \
    'MFInventoryEmitABI189Contract(@"MMNewSessionMgr",@"GetSessionCount",NO,@"MMNewSessionMgr",@"I16@0:8",2,@"WeChat",@(MFInventoryGetSessionCountOffset),NO)' \
    'MFInventoryEmitABI189Contract(@"MMNewSessionMgr",@"GetSessionAtIndex:",NO,@"MMNewSessionMgr",@"@20@0:8I16",3,@"WeChat",@(MFInventoryGetSessionAtIndexOffset),NO)' \
    'MFInventoryEmitABI189Contract(@"MMNewSessionMgr",@"GetSessionByUserName:",NO,@"MMNewSessionMgr",@"@24@0:8@16",3,@"WeChat",@(MFInventoryGetSessionByUsernameOffset),NO)' \
    'MFInventoryEmitABI189Contract(@"MMSessionInfo",@"m_contact",NO,@"MMSessionInfo",@"@16@0:8",2,@"WeChat",@(MFInventorySessionInfoContactOffset),NO)' \
    'MFInventoryEmitABI189Contract(@"MMSessionInfo",@"m_nsUserName",NO,@"MMSessionInfo",@"@16@0:8",2,@"WeChat",@(MFInventorySessionInfoUsernameOffset),NO)' \
    'MFInventoryEmitABI189Contract(@"MMSessionInfo",@"isChatSession",NO,@"MMSessionInfo",@"B16@0:8",2,@"WeChat",@(MFInventorySessionInfoIsChatSessionOffset),NO)' \
    'MFInventoryEmitABI189Contract(@"MMSessionInfo",@"isHidden",NO,@"MMSessionInfo",@"B16@0:8",2,@"WeChat",@(MFInventorySessionInfoIsHiddenOffset),NO)' \
    'MFInventoryEmitABI189Contract(@"MMSessionInfo",@"isInChatBox",NO,@"MMSessionInfo",@"B16@0:8",2,@"WeChat",@(MFInventorySessionInfoIsInChatBoxOffset),NO)'
do
    count_fixed_occurrences "$metadata_invocations" "$exact_invocation" 1 \
        "ABI metadata must contain the complete inventory invocation once: $exact_invocation"
done

for exact_invocation in \
    'MFInventoryEmitABI189Contract(@"CContact",@"m_nsUsrName",NO,@"CBaseContact",@"@16@0:8",2,@"WeChat",@(0x00cadd10),YES)' \
    'MFInventoryEmitABI189Contract(@"CContact",@"m_nsNickName",NO,@"CBaseContact",@"@16@0:8",2,@"WeChat",@(0x00caa130),YES)' \
    'MFInventoryEmitABI189Contract(@"CContact",@"getContactHeadImage",NO,@"CBaseContact",@"@16@0:8",2,@"WeChat",@(0x00cacfd0),YES)' \
    'MFInventoryEmitABI189Contract(@"CContact",@"isBrandContact",NO,@"CContact",@"B16@0:8",2,@"WeChat",@(0x00cb5284),NO)' \
    'MFInventoryEmitABI189Contract(@"CContact",@"isChatroom",NO,@"CBaseContact",@"B16@0:8",2,@"WeChat",nil,YES)' \
    'MFInventoryEmitABI189Contract(@"CContact",@"isOpenIMChatroom",NO,@"CBaseContact",@"B16@0:8",2,@"WeChat",nil,YES)' \
    'MFInventoryEmitABI189Contract(@"MMKernelUtil",@"IsOpenIMChatRoom:",YES,@"MMKernelUtil",@"B24@0:8@16",3,@"WeChat",nil,NO)'
do
    count_fixed_occurrences "$metadata_invocations" "$exact_invocation" 1 \
        "ABI metadata must contain the complete downstream invocation once: $exact_invocation"
done

awk '
    BEGIN {
        expected["MMServiceCenter"] = 1
        expected["MMContext"] = 1
        expected["MMServiceWrapper"] = 1
        expected["MMNewSessionMgr"] = 1
        expected["MMSessionInfo"] = 1
        expected["CContact"] = 1
        expected["CBaseContact"] = 1
    }
    /NSArray<NSString \*> \*classNames = @\[/ { inArray = 1; next }
    inArray && /\];/ { inArray = 0; arrayEnded = 1; next }
    inArray {
        line = $0
        while (match(line, /@"[^"]+"/)) {
            token = substr(line, RSTART + 2, RLENGTH - 3)
            seen[token] += 1
            entryCount += 1
            line = substr(line, RSTART + RLENGTH)
        }
    }
    END {
        if (!arrayEnded || entryCount != 7) exit 1
        for (token in expected) {
            if (seen[token] != 1) exit 1
        }
        for (token in seen) {
            if (!(token in expected)) exit 1
        }
    }
' "$metadata_function_preprocessed" ||
    fail "candidate-189 class array must contain exactly the seven required classes once"

contains "$MF_SOURCE" 'abi-189 event=contract platform=wechat' \
    "each exact ABI snapshot must use the candidate-189 event"
contains "$MF_SOURCE" 'directCContactOverride=%d' \
    "inherited lookup rows must report a direct CContact override"
contains "$MF_SOURCE" '[snapshot[@"argumentsMatch"] boolValue]' \
    "candidate-189 rows must report the helper's exact argument-match field"
contains "$MF_SOURCE" 'MFInventoryMaximumClassChainDepth);' \
    "class-only ABI chains must use the established depth-eight bound"
contains "$MF_SOURCE" 'abi-189 event=class-chain platform=wechat' \
    "class availability and bounded chains must have a dedicated event"
contains "$MF_SOURCE" 'metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 kvcRead=0 objectValueRead=0 ivarValueRead=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nicknameValueRead=0 nicknameLogged=0 avatarValueRead=0 avatarLogged=0 eligibilityValueRead=0 eligibilityLogged=0 kindValueRead=0 kindLogged=0 contentCaptured=0 snapshotPublished=0 navigationMutated=0 storeMutated=0 dockInteractionMutated=0 transportMutated=0 retryChanged=0' \
    "candidate-189 metadata must preserve the complete privacy and mutation boundary"

assert_abi189_metadata_allowlist "$metadata_slice_preprocessed"

# Candidate 190 shadows the same 18 runtime surfaces through the reviewed
# receiver-free resolver.  Parse active, balanced Objective-C so comments,
# strings, disabled preprocessor branches, nested guards, and copied table
# counts cannot satisfy the contract.
contains "$MF_SOURCE" \
    '@property (nonatomic, assign) BOOL capability190MetadataEmitted;' \
    "capability-190 metadata must have an independent one-shot state"
count_fixed_occurrences "$MF_SOURCE" \
    'MFInventoryEmitCapability190Metadata();' 1 \
    "capability-190 metadata must have one production call site"
count_fixed_occurrences "$MF_SOURCE" \
    'self.capability190MetadataEmitted = YES;' 1 \
    "capability-190 one-shot state must arm exactly once"
count_regex_occurrences "$MF_SOURCE" \
    'self[.]capability190MetadataEmitted[[:space:]]*=' 1 \
    "capability-190 one-shot state must never reset"
count_fixed_occurrences "$MF_SOURCE" 'capability190MetadataEmitted' 3 \
    "capability-190 state must have only its property, guard, and YES write"
excludes "$MF_SOURCE" 'self.capability190MetadataEmitted = NO;' \
    "capability-190 one-shot state must never reset to NO"
excludes "$MF_SOURCE" 'setCapability190MetadataEmitted:' \
    "capability-190 one-shot state must not use a setter reset path"
excludes "$MF_SOURCE" '_capability190MetadataEmitted' \
    "capability-190 state must not bypass its one-shot property"

if ! materialize_direct_quoted_headers_and_source "$MF_SOURCE" \
    > "$capability_translation_input"
then
    fail "capability-190 direct-header materialization failed"
fi
cc -E -P -x objective-c "$capability_translation_input" > \
    "$capability_translation_preprocessed"
[ -s "$capability_translation_preprocessed" ] ||
    fail "capability-190 preprocessed translation is missing"

if ! perl -0777 - "$MF_SOURCE" "$capability_translation_preprocessed" <<'MF_WECHAT_CAPABILITY190_PERL'
use strict;
use warnings;

sub read_file {
    my ($path) = @_;
    open my $handle, '<', $path or die "cannot read $path: $!\n";
    local $/;
    my $contents = <$handle>;
    close $handle;
    return $contents;
}

my $source = read_file(shift @ARGV);
my $preprocessed_source = read_file(shift @ARGV);

sub blank_line_aligned {
    my ($value) = @_;
    $value =~ s/[^\n]/ /g;
    return $value;
}

sub deterministic_value {
    my ($value) = @_;
    $value =~ s{(?:/\*.*?\*/|//.*$)}{}g;
    $value =~ s/^\s+|\s+$//g;
    $value =~ s/^\(\s*([01])\s*\)$/$1/;
    return 0 if $value eq q{0};
    return 1 if $value eq q{1};
    return;
}

sub mask_inactive_preprocessor {
    my ($text) = @_;
    my $masked = $text;
    my @frames;
    my $position = 0;
    while ($position < length($text)) {
        my $newline = index($text, qq{\n}, $position);
        my $end = $newline >= 0 ? $newline + 1 : length($text);
        my $line = substr($text, $position, $end - $position);
        my $parent_active = !grep { !$_->{current} } @frames;
        if ($line =~ /^\s*#\s*(if|ifdef|ifndef|elif|else|endif)\b(.*)$/) {
            my ($directive, $remainder) = ($1, $2);
            substr($masked, $position, length($line),
                blank_line_aligned($line));
            if ($directive eq q{if}) {
                my $value = deterministic_value($remainder);
                push @frames, {
                    parent => $parent_active,
                    current => $parent_active && (!defined($value) || $value),
                    deterministic => defined($value),
                    taken => defined($value) && $value ? 1 : 0
                };
            } elsif ($directive eq q{ifdef} || $directive eq q{ifndef}) {
                push @frames, {
                    parent => $parent_active,
                    current => $parent_active,
                    deterministic => 0,
                    taken => 0
                };
            } elsif ($directive eq q{elif} && @frames) {
                my $frame = $frames[-1];
                my $value = deterministic_value($remainder);
                if ($frame->{deterministic} && $frame->{taken}) {
                    $frame->{current} = 0;
                } elsif (defined($value)) {
                    $frame->{current} = $frame->{parent} && $value;
                    $frame->{taken} ||= $value;
                } else {
                    $frame->{current} = $frame->{parent};
                    $frame->{deterministic} = 0;
                }
            } elsif ($directive eq q{else} && @frames) {
                my $frame = $frames[-1];
                $frame->{current} = $frame->{deterministic} ?
                    ($frame->{parent} && !$frame->{taken}) : $frame->{parent};
            } elsif ($directive eq q{endif} && @frames) {
                pop @frames;
            }
        } elsif (!$parent_active) {
            substr($masked, $position, length($line),
                blank_line_aligned($line));
        }
        $position = $end;
    }
    return $masked;
}

sub structural_mask {
    my ($text) = @_;
    my $mask = $text;
    my $index = 0;
    while ($index < length($text)) {
        my $character = substr($text, $index, 1);
        my $next = $index + 1 < length($text) ?
            substr($text, $index + 1, 1) : q{};
        if ($character eq q{"} || $character eq q{'}) {
            my $quote = $character;
            substr($mask, $index, 1, q{ });
            $index += 1;
            while ($index < length($text)) {
                my $quoted = substr($text, $index, 1);
                substr($mask, $index, 1, q{ }) if $quoted ne qq{\n};
                if ($quoted eq chr(92)) {
                    $index += 1;
                    substr($mask, $index, 1, q{ })
                        if $index < length($text);
                } elsif ($quoted eq $quote) {
                    $index += 1;
                    last;
                }
                $index += 1;
            }
            next;
        }
        if ($character eq q{/} && $next eq q{/}) {
            substr($mask, $index, 2, q{  });
            $index += 2;
            while ($index < length($text) &&
                   substr($text, $index, 1) ne qq{\n}) {
                substr($mask, $index, 1, q{ });
                $index += 1;
            }
            next;
        }
        if ($character eq q{/} && $next eq q{*}) {
            substr($mask, $index, 2, q{  });
            $index += 2;
            while ($index + 1 < length($text)) {
                my $pair = substr($text, $index, 2);
                substr($mask, $index, 1, q{ })
                    if substr($text, $index, 1) ne qq{\n};
                if ($pair eq q{*/}) {
                    substr($mask, $index + 1, 1, q{ });
                    $index += 2;
                    last;
                }
                $index += 1;
            }
            next;
        }
        $index += 1;
    }
    return $mask;
}

sub balanced_close {
    my ($mask, $open, $left, $right) = @_;
    my $depth = 0;
    for (my $index = $open; $index < length($mask); $index += 1) {
        my $character = substr($mask, $index, 1);
        $depth += 1 if $character eq $left;
        if ($character eq $right && --$depth == 0) {
            return $index;
        }
    }
    return -1;
}

sub compact {
    my ($value) = @_;
    $value =~ s/\s+//g;
    return $value;
}

sub split_arguments {
    my ($text, $normalizer) = @_;
    $normalizer //= \&compact;
    my @arguments;
    my $start = 0;
    my $quote = q{};
    my $depth = 0;
    for (my $index = 0; $index < length($text); $index += 1) {
        my $character = substr($text, $index, 1);
        if ($quote ne q{}) {
            if ($character eq chr(92)) {
                $index += 1;
            } elsif ($character eq $quote) {
                $quote = q{};
            }
            next;
        }
        if ($character eq q{"} || $character eq q{'}) {
            $quote = $character;
            next;
        }
        $depth += 1 if $character =~ /[\(\[\{]/;
        $depth -= 1 if $character =~ /[\)\]\}]/;
        if ($character eq q{,} && $depth == 0) {
            push @arguments, $normalizer->(substr($text, $start,
                $index - $start));
            $start = $index + 1;
        }
    }
    push @arguments, $normalizer->(substr($text, $start));
    return @arguments;
}

# Preserve lexical boundaries: whitespace around tokens is irrelevant, while
# whitespace inside a literal or between two identifier/number tokens is not.
sub descriptor_tokens {
    my ($value) = @_;
    my @tokens;
    my $index = 0;
    while ($index < length($value)) {
        my $character = substr($value, $index, 1);
        if ($character =~ /\s/) {
            $index += 1;
            next;
        }

        my $quote_index = $index;
        if ($character eq q{@} && $index + 1 < length($value) &&
            substr($value, $index + 1, 1) =~ /["']/) {
            $quote_index = $index + 1;
        }
        my $quote = substr($value, $quote_index, 1);
        if ($quote eq q{"} || $quote eq q{'}) {
            my $literal_start = $index;
            $index = $quote_index + 1;
            my $closed = 0;
            while ($index < length($value)) {
                my $quoted = substr($value, $index, 1);
                if ($quoted eq chr(92)) {
                    $index += 2;
                    next;
                }
                $index += 1;
                if ($quoted eq $quote) {
                    $closed = 1;
                    last;
                }
            }
            die "unterminated descriptor literal\n" unless $closed;
            push @tokens, substr($value, $literal_start,
                $index - $literal_start);
            next;
        }

        my $remainder = substr($value, $index);
        if ($remainder =~ /\A([A-Za-z_][A-Za-z0-9_]*)/) {
            push @tokens, $1;
            $index += length($1);
            next;
        }
        if ($remainder =~
            /\A(0[xX][0-9A-Fa-f]+[uUlL]*|[0-9]+(?:\.[0-9]*)?(?:[eE][+-]?[0-9]+)?[uUlLfF]*)/) {
            push @tokens, $1;
            $index += length($1);
            next;
        }
        if ($remainder =~
            /\A(>>=|<<=|\.\.\.|->|\+\+|--|==|!=|<=|>=|&&|\|\||<<|>>|\+=|-=|\*=|\/=|%=|&=|\|=|\^=|::)/) {
            push @tokens, $1;
            $index += length($1);
            next;
        }
        push @tokens, $character;
        $index += 1;
    }
    return @tokens;
}

sub token_balanced_close {
    my ($tokens, $open, $left, $right) = @_;
    return -1 unless $open >= 0 && $open < @{$tokens} &&
        $tokens->[$open] eq $left;
    my $depth = 0;
    for my $index ($open .. $#{$tokens}) {
        my $token = $tokens->[$index];
        $depth += 1 if $token eq $left;
        if ($token eq $right) {
            $depth -= 1;
            return $index if $depth == 0;
            return -1 if $depth < 0;
        }
    }
    return -1;
}

sub split_descriptor_argument_tokens {
    my ($tokens) = @_;
    my @arguments;
    my @stack;
    my $start = 0;
    my %closing_for = (
        q{(} => q{)},
        q{[} => q{]},
        q!{! => q!}!,
    );
    for my $index (0 .. $#{$tokens}) {
        my $token = $tokens->[$index];
        if (exists($closing_for{$token})) {
            push @stack, $closing_for{$token};
            next;
        }
        if ($token eq q{)} || $token eq q{]} || $token eq q!}!) {
            die "unbalanced descriptor argument delimiters\n"
                unless @stack && pop(@stack) eq $token;
            next;
        }
        if ($token eq q{,} && !@stack) {
            push @arguments, [@{$tokens}[$start .. $index - 1]];
            $start = $index + 1;
        }
    }
    die "unbalanced descriptor argument delimiters\n" if @stack;
    push @arguments, [@{$tokens}[$start .. $#{$tokens}]];
    return @arguments;
}

sub strip_balanced_outer_parentheses_tokens {
    my ($tokens) = @_;
    my @stripped = @{$tokens};
    while (@stripped >= 2 && $stripped[0] eq q{(} &&
           $stripped[-1] eq q{)}) {
        last unless token_balanced_close(\@stripped, 0, q{(}, q{)}) ==
                    $#stripped;
        @stripped = @stripped[1 .. $#stripped - 1];
    }
    return \@stripped;
}

sub normalized_descriptor_argument_tokens {
    my ($tokens) = @_;
    my $stripped = strip_balanced_outer_parentheses_tokens($tokens);
    my @normalized = @{$stripped};
    if (@normalized >= 3 && $normalized[0] eq q{@} &&
        $normalized[1] eq q{(} && $normalized[-1] eq q{)} &&
        token_balanced_close(\@normalized, 1, q{(}, q{)}) ==
            $#normalized) {
        my @inner = @normalized[2 .. $#normalized - 1];
        my $normalized_inner =
            strip_balanced_outer_parentheses_tokens(\@inner);
        @normalized = (q{@}, q{(}, @{$normalized_inner}, q{)});
    }
    return \@normalized;
}

sub encode_descriptor_tokens {
    my ($tokens) = @_;
    return join(q{}, map { length($_) . q{:} . $_ } @{$tokens});
}

sub descriptor_row_signature {
    my ($arguments) = @_;
    my @encoded = map {
        encode_descriptor_tokens(normalized_descriptor_argument_tokens($_))
    } @{$arguments};
    return join(q{}, map { length($_) . q{#} . $_ } @encoded);
}

sub descriptor_row_display {
    my ($arguments) = @_;
    return join(q{, }, map {
        join(q{ }, @{normalized_descriptor_argument_tokens($_)})
    } @{$arguments});
}

sub function_range {
    my ($text, $mask, $needle) = @_;
    my $start = index($mask, $needle);
    die "missing function $needle\n" if $start < 0;
    my $open = index($mask, "{", $start);
    my $close = balanced_close($mask, $open, "{", "}");
    die "unbalanced function $needle\n" if $open < 0 || $close < 0;
    return ($start, $open, $close,
        substr($text, $start, $close - $start + 1),
        substr($mask, $start, $close - $start + 1));
}

sub brace_depth_at {
    my ($mask, $limit) = @_;
    my $depth = 0;
    for (my $index = 0; $index < $limit; $index += 1) {
        my $character = substr($mask, $index, 1);
        $depth += 1 if $character eq "{";
        $depth -= 1 if $character eq "}";
    }
    return $depth;
}

sub interval_is_whitespace {
    my ($mask, $start, $end) = @_;
    return 0 if $start < 0 || $end < $start;
    return substr($mask, $start, $end - $start) =~ /^\s*$/s;
}

my $active = mask_inactive_preprocessor($source);
my $mask = structural_mask($active);
my $preprocessed_mask = structural_mask($preprocessed_source);

my ($emitter_start, $emitter_open, $emitter_close, $emitter,
    $emitter_mask) = function_range(
    $active, $mask, q{static void MFInventoryEmitCapability190Metadata(void)});
my @actual;
while ($emitter_mask =~ /\bMFInventoryEmitCapability190Contract\s*\(/g) {
    my $start = $-[0];
    my $open = index($emitter_mask, q{(}, $start);
    my $close = balanced_close($emitter_mask, $open, q{(}, q{)});
    die "unbalanced capability descriptor\n" if $close < 0;
    push @actual, join(q{,}, split_arguments(substr($emitter,
        $open + 1, $close - $open - 1)));
}

my @expected = map { compact($_) } (
    q{@"MMServiceCenter",@"defaultCenter",YES,@"MMServiceCenter",@"@@:",2,@"GMLite-<16hex>-MiYou.dylib",MFABICapabilityImagePolicyWeChatMiYou,@(MFInventoryDefaultCenterOffset)},
    q{@"MMContext",@"getService:",NO,@"MMContext",@"@24@0:8#16",3,@"WeChat",MFABICapabilityImagePolicyExact,@(MFInventoryContextGetServiceOffset)},
    q{@"MMServiceWrapper",@"methodSignatureForSelector:",NO,@"MMServiceWrapper",@"@24@0:8:16",3,@"WeChat",MFABICapabilityImagePolicyExact,@(MFInventoryWrapperMethodSignatureOffset)},
    q{@"MMNewSessionMgr",@"GetSessionCount",NO,@"MMNewSessionMgr",@"I16@0:8",2,@"WeChat",MFABICapabilityImagePolicyExact,@(MFInventoryGetSessionCountOffset)},
    q{@"MMNewSessionMgr",@"GetSessionAtIndex:",NO,@"MMNewSessionMgr",@"@20@0:8I16",3,@"WeChat",MFABICapabilityImagePolicyExact,@(MFInventoryGetSessionAtIndexOffset)},
    q{@"MMNewSessionMgr",@"GetSessionByUserName:",NO,@"MMNewSessionMgr",@"@24@0:8@16",3,@"WeChat",MFABICapabilityImagePolicyExact,@(MFInventoryGetSessionByUsernameOffset)},
    q{@"MMSessionInfo",@"m_contact",NO,@"MMSessionInfo",@"@16@0:8",2,@"WeChat",MFABICapabilityImagePolicyExact,@(MFInventorySessionInfoContactOffset)},
    q{@"MMSessionInfo",@"m_nsUserName",NO,@"MMSessionInfo",@"@16@0:8",2,@"WeChat",MFABICapabilityImagePolicyExact,@(MFInventorySessionInfoUsernameOffset)},
    q{@"MMSessionInfo",@"isChatSession",NO,@"MMSessionInfo",@"B16@0:8",2,@"WeChat",MFABICapabilityImagePolicyExact,@(MFInventorySessionInfoIsChatSessionOffset)},
    q{@"MMSessionInfo",@"isHidden",NO,@"MMSessionInfo",@"B16@0:8",2,@"WeChat",MFABICapabilityImagePolicyExact,@(MFInventorySessionInfoIsHiddenOffset)},
    q{@"MMSessionInfo",@"isInChatBox",NO,@"MMSessionInfo",@"B16@0:8",2,@"WeChat",MFABICapabilityImagePolicyExact,@(MFInventorySessionInfoIsInChatBoxOffset)},
    q{@"CContact",@"m_nsUsrName",NO,@"CBaseContact",@"@16@0:8",2,@"WeChat",MFABICapabilityImagePolicyExact,@(0x00cadd10)},
    q{@"CContact",@"m_nsNickName",NO,@"CContact",@"@16@0:8",2,@"GMLite-<16hex>-MiYou.dylib",MFABICapabilityImagePolicyWeChatMiYou,@(0x00caa130)},
    q{@"CContact",@"getContactHeadImage",NO,@"CBaseContact",@"@16@0:8",2,@"WeChat",MFABICapabilityImagePolicyExact,@(0x00cacfd0)},
    q{@"CContact",@"isBrandContact",NO,@"CContact",@"B16@0:8",2,@"WeChat",MFABICapabilityImagePolicyExact,@(0x00cb5284)},
    q{@"CContact",@"isChatroom",NO,@"CBaseContact",@"B16@0:8",2,@"WeChat",MFABICapabilityImagePolicyExact,nil},
    q{@"CContact",@"isOpenIMChatroom",NO,@"CBaseContact",@"B16@0:8",2,@"WeChat",MFABICapabilityImagePolicyExact,nil},
    q{@"MMKernelUtil",@"IsOpenIMChatRoom:",YES,@"MMKernelUtil",@"B24@0:8@16",3,@"WeChat",MFABICapabilityImagePolicyExact,nil}
);
die "expected 18 capability descriptors, found " . scalar(@actual) . "\n"
    unless @actual == 18;
my %expected_count;
$expected_count{$_} += 1 for @expected;
my %actual_count;
$actual_count{$_} += 1 for @actual;
for my $row (@expected) {
    die "missing or duplicated capability descriptor: $row\n"
        unless ($actual_count{$row} // 0) == 1;
}
for my $row (@actual) {
    die "unexpected capability descriptor: $row\n"
        unless ($expected_count{$row} // 0) == 1;
}

my ($expanded_emitter_start, $expanded_emitter_open,
    $expanded_emitter_close, $expanded_emitter,
    $expanded_emitter_mask) = function_range(
        $preprocessed_source, $preprocessed_mask,
        q{static void MFInventoryEmitCapability190Metadata(void)});
# Consume the complete expanded body as statements. Finding 18 nested helper
# calls is insufficient because a wrapper or an extra statement can still run.
my $expanded_emitter_body_open = index($expanded_emitter_mask, q!{!);
my $expanded_emitter_body_close = balanced_close($expanded_emitter_mask,
    $expanded_emitter_body_open, q!{!, q!}!);
die "preprocessed inventory capability emitter body is unbalanced\n"
    if $expanded_emitter_body_open < 0 ||
       $expanded_emitter_body_close < 0;
my $expanded_emitter_body = substr($expanded_emitter,
    $expanded_emitter_body_open + 1,
    $expanded_emitter_body_close - $expanded_emitter_body_open - 1);
my @expanded_emitter_tokens = descriptor_tokens($expanded_emitter_body);
my @expanded_actual;
my @expanded_actual_display;
my $expanded_emitter_cursor = 0;
while ($expanded_emitter_cursor < @expanded_emitter_tokens) {
    die "preprocessed inventory emitter statement must begin with the capability helper\n"
        unless $expanded_emitter_tokens[$expanded_emitter_cursor] eq
                   q{MFInventoryEmitCapability190Contract} &&
               $expanded_emitter_cursor + 1 < @expanded_emitter_tokens &&
               $expanded_emitter_tokens[$expanded_emitter_cursor + 1] eq q{(};
    my $call_open = $expanded_emitter_cursor + 1;
    my $call_close = token_balanced_close(\@expanded_emitter_tokens,
        $call_open, q{(}, q{)});
    die "preprocessed inventory capability descriptor is unbalanced\n"
        if $call_close < 0;
    my $semicolon = $call_close + 1;
    die "preprocessed inventory emitter statement must be one helper invocation followed by a semicolon\n"
        unless $semicolon < @expanded_emitter_tokens &&
               $expanded_emitter_tokens[$semicolon] eq q{;};
    my @call_argument_tokens = @expanded_emitter_tokens[
        $call_open + 1 .. $call_close - 1];
    my @arguments =
        split_descriptor_argument_tokens(\@call_argument_tokens);
    die "preprocessed inventory capability descriptor must have exactly nine arguments\n"
        unless @arguments == 9;
    push @expanded_actual, descriptor_row_signature(\@arguments);
    push @expanded_actual_display, descriptor_row_display(\@arguments);
    $expanded_emitter_cursor = $semicolon + 1;
}
my (@expanded_expected, @expanded_expected_display);
for my $expected_row (@expected) {
    my @expected_tokens = descriptor_tokens($expected_row);
    my @expected_arguments =
        split_descriptor_argument_tokens(\@expected_tokens);
    die "expected capability descriptor must have exactly nine arguments\n"
        unless @expected_arguments == 9;
    push @expanded_expected, descriptor_row_signature(\@expected_arguments);
    push @expanded_expected_display,
        descriptor_row_display(\@expected_arguments);
}
die "expected 18 preprocessed capability descriptors, found " .
    scalar(@expanded_actual) . "\n"
    unless @expanded_actual == 18;
for my $index (0 .. $#expanded_expected) {
    die "preprocessed capability descriptor row " . ($index + 1) .
        " is not exact: expected $expanded_expected_display[$index], found " .
        ($expanded_actual_display[$index] // q{<missing>}) . "\n"
        unless defined($expanded_actual[$index]) &&
               $expanded_actual[$index] eq $expanded_expected[$index];
}

my ($helper_start, $helper_open, $helper_close, $helper,
    $helper_mask) = function_range(
    $active, $mask, q{static void MFInventoryEmitCapability190Contract(});
my @resolver_starts;
while ($helper_mask =~ /\bMFABICapabilityResolve\s*\(/g) {
    push @resolver_starts, $-[0];
}
die "expected one resolver call in inventory shadow helper\n"
    unless @resolver_starts == 1;
my $resolver_open = index($helper_mask, q{(}, $resolver_starts[0]);
my $resolver_close = balanced_close($helper_mask, $resolver_open,
    q{(}, q{)});
my @resolver_arguments = split_arguments(substr($helper,
    $resolver_open + 1, $resolver_close - $resolver_open - 1));
my @expected_resolver = qw(className selectorName classMethod
    expectedOwnerName expectedTypes expectedArgumentCount expectedImageName
    imagePolicy diagnosticExpectedOffset NULL);
die "inventory shadow resolver arguments or NULL output are not exact\n"
    unless "@resolver_arguments" eq "@expected_resolver";

my (@shadow_logs, @shadow_ranges);
while ($helper_mask =~ /\bNSLog\s*\(/g) {
    my $start = $-[0];
    my $open = index($helper_mask, q{(}, $start);
    my $close = balanced_close($helper_mask, $open, q{(}, q{)});
    next if $close < 0;
    my $raw = substr($helper, $start, $close - $start + 1);
    if ($raw =~ /abi-capability-190\s+event=shadow/) {
        push @shadow_logs, $raw;
        push @shadow_ranges, [$start, $close];
    }
}
die "expected one inventory shadow log\n" unless @shadow_logs == 1;
my ($shadow_start, $shadow_close) = @{$shadow_ranges[0]};
my $shadow_open = index($helper_mask, q{(}, $shadow_start);
my @shadow_arguments = split_arguments(substr($helper,
    $shadow_open + 1, $shadow_close - $shadow_open - 1));
my $shadow_format = shift @shadow_arguments;
die "inventory shadow schema is missing\n"
    unless $shadow_format =~ /abi-capability-190event=shadowplatform=wechatsurface=inventory/;
my @schema_keys = qw(class selector classMethod expectedOwner directOwner
    ownerNameMatches ownerIdentityMatches expectedTypes types typesMatch
    expectedArguments arguments argumentsMatch expectedImage image imagePolicy
    imageResolved imageMatches directImplementationPresent
    dispatchImplementationPresent directDispatchMatches
    diagnosticExpectedOffsetPresent diagnosticExpectedOffset offsetKnown offset
    offsetMatches admitted reason);
my @expected_shadow = map { 'capability[@"' . $_ . '"]' } @schema_keys;
die "inventory shadow field mapping is not resolver-owned and exact\n"
    unless "@shadow_arguments" eq "@expected_shadow";
my ($format_literal) = $shadow_logs[0] =~
    /NSLog\s*\(\s*\@"([^"]*)"/s;
die "inventory shadow format must be one literal\n"
    unless defined($format_literal);
my @actual_format_tokens = grep { length($_) > 0 }
    split /\s+/, $format_literal;
my @schema_before_offset_diagnostic =
    @schema_keys[0 .. ($#schema_keys - 2)];
my @expected_format_tokens = (
    '[MeiFlow]', 'abi-capability-190', 'event=shadow',
    'platform=wechat', 'surface=inventory',
    (map { $_ . '=%@' } @schema_before_offset_diagnostic),
    'offsetDiagnosticOnly=1', 'admitted=%@', 'reason=%@',
    'metadataOnly=1', 'privateInvocation=0', 'receiverRead=0',
    'getterInvoked=0', 'impCalled=0', 'resultConsumedByProduction=0',
    'behaviorMutated=0', 'snapshotPublished=0', 'activationMutated=0',
    'navigationMutated=0', 'storeMutated=0',
    'dockInteractionMutated=0', 'transportMutated=0'
);
die "inventory shadow format token sequence is not exact\n"
    unless join("\x1f", @actual_format_tokens) eq
           join("\x1f", @expected_format_tokens);
my @actual_dynamic_labels;
for my $token (@actual_format_tokens) {
    push @actual_dynamic_labels, $1
        if $token =~ /^([A-Za-z][A-Za-z0-9]*)=%\@$/;
}
die "inventory shadow dynamic labels do not map one-to-one to arguments\n"
    unless "@actual_dynamic_labels" eq "@schema_keys" &&
           @actual_dynamic_labels == @shadow_arguments;
my $placeholder_count = () = $format_literal =~ /%@/g;
die "inventory shadow placeholder count does not match arguments\n"
    unless $placeholder_count == @schema_keys &&
           $placeholder_count == @shadow_arguments;

my ($expanded_helper_start, $expanded_helper_open, $expanded_helper_close,
    $expanded_helper, $expanded_helper_mask) = function_range(
        $preprocessed_source, $preprocessed_mask,
        q{static void MFInventoryEmitCapability190Contract(});
my @expanded_resolver_ranges;
while ($expanded_helper_mask =~ /\bMFABICapabilityResolve\s*\(/g) {
    my $start = $-[0];
    my $open = index($expanded_helper_mask, q{(}, $start);
    my $close = balanced_close($expanded_helper_mask, $open, q{(}, q{)});
    die "preprocessed inventory resolver call is unbalanced\n" if $close < 0;
    push @expanded_resolver_ranges, [$start, $open, $close];
}
die "preprocessed inventory helper must contain one resolver call\n"
    unless @expanded_resolver_ranges == 1;
my @expanded_resolver_arguments = split_arguments(substr($expanded_helper,
    $expanded_resolver_ranges[0][1] + 1,
    $expanded_resolver_ranges[0][2] - $expanded_resolver_ranges[0][1] - 1));
die "preprocessed inventory resolver arguments or NULL output are not exact\n"
    unless "@expanded_resolver_arguments" eq "@expected_resolver";
my $expanded_helper_body_open = index($expanded_helper_mask, "{");
my $expanded_helper_body_close = balanced_close($expanded_helper_mask,
    $expanded_helper_body_open, "{", "}");
die "preprocessed inventory shadow helper body is unbalanced\n"
    if $expanded_helper_body_open < 0 || $expanded_helper_body_close < 0;
my $expanded_helper_body_mask = substr($expanded_helper_mask,
    $expanded_helper_body_open + 1,
    $expanded_helper_body_close - $expanded_helper_body_open - 1);
die "inventory shadow helper may not contain nested executable scopes\n"
    if $expanded_helper_body_mask =~ /[{}]/;
my @expanded_helper_statements = grep { length($_) > 0 }
    map { compact($_) } split /;/, $expanded_helper_body_mask;
die "inventory shadow helper must contain exactly resolver assignment and log\n"
    unless @expanded_helper_statements == 2 &&
           $expanded_helper_statements[0] =~
               /^NSDictionary<NSString\*,id>\*capability=MFABICapabilityResolve\(/ &&
           $expanded_helper_statements[1] =~ /^NSLog\(/;
my %allowed_c_calls = (
    MFABICapabilityResolve => 1,
    NSLog => 1,
);
my %observed_c_calls;
while ($expanded_helper_body_mask =~
        /\b([A-Za-z_][A-Za-z0-9_]*)\s*\(/g) {
    my $call = $1;
    die "inventory shadow helper contains non-allowlisted C call: $call\n"
        unless $allowed_c_calls{$call};
    $observed_c_calls{$call} += 1;
}
die "inventory shadow helper must call only one resolver and one log\n"
    unless ($observed_c_calls{MFABICapabilityResolve} // 0) == 1 &&
           ($observed_c_calls{NSLog} // 0) == 1;

my @expanded_shadow_ranges;
while ($expanded_helper_mask =~ /\bNSLog\s*\(/g) {
    my $start = $-[0];
    my $open = index($expanded_helper_mask, q{(}, $start);
    my $close = balanced_close($expanded_helper_mask, $open, q{(}, q{)});
    die "preprocessed inventory shadow log is unbalanced\n" if $close < 0;
    push @expanded_shadow_ranges, [$start, $close];
}
die "preprocessed inventory helper must contain one log\n"
    unless @expanded_shadow_ranges == 1;
my ($expanded_shadow_start, $expanded_shadow_close) =
    @{$expanded_shadow_ranges[0]};
my $expanded_shadow_open = index($expanded_helper_mask, q{(},
    $expanded_shadow_start);
my @expanded_shadow_arguments = split_arguments(substr($expanded_helper,
    $expanded_shadow_open + 1,
    $expanded_shadow_close - $expanded_shadow_open - 1));
my $expanded_shadow_format = shift @expanded_shadow_arguments;
die "preprocessed inventory log format or keyed argument mapping is not exact\n"
    unless $expanded_shadow_format eq $shadow_format &&
           "@expanded_shadow_arguments" eq "@expected_shadow";

$expanded_helper_mask =~
    /NSDictionary<NSString\s*\*,\s*id>\s*\*(capability)\s*=\s*MFABICapabilityResolve\s*\(/s
    or die "preprocessed inventory capability must be initialized directly by resolver\n";
my $expanded_capability_declaration = $-[1];
my $expanded_capability_use_count = 0;
while ($expanded_helper_mask =~ /\bcapability\b/g) {
    my $use = $-[0];
    $expanded_capability_use_count += 1;
    next if $use == $expanded_capability_declaration;
    next if $use > $expanded_shadow_start &&
            $use < $expanded_shadow_close;
    die "preprocessed inventory whole capability result escapes declaration/log at offset $use\n";
}
die "preprocessed inventory capability uses are not one declaration plus exact keyed log arguments\n"
    unless $expanded_capability_use_count == 1 + @schema_keys;
while ($expanded_helper =~ /\bcapability\s*\[\s*\@"[^"]+"\s*\]/g) {
    die "inventory capability result escapes its log\n"
        unless $-[0] > $expanded_shadow_start &&
               $-[0] < $expanded_shadow_close;
}
die "inventory helper branches on telemetry\n"
    if $expanded_helper_mask =~ /\b(?:if|switch|for|while)\s*\(/;
die "inventory helper stages an implementation output\n"
    if $expanded_helper_mask =~
        /\bIMP\b|admittedImplementation|implementationOut/;
for (my $index = 0; $index < length($expanded_helper_mask); $index += 1) {
    next unless substr($expanded_helper_mask, $index, 1) eq q{[};
    next if $index > 0 &&
        substr($expanded_helper_mask, $index - 1, 1) =~ /[A-Za-z0-9_]/;
    my $close = balanced_close($expanded_helper_mask, $index, q{[}, q{]});
    next if $close < 0;
    my $expression = compact(substr($expanded_helper, $index,
        $close - $index + 1));
    die "inventory shadow helper contains behavior message: $expression\n";
}

my ($run_start, $run_open, $run_close, $run, $run_mask) = function_range(
    $preprocessed_source, $preprocessed_mask,
    "- (void)runInventoryAttempt:(NSUInteger)attempt {");
my $abi_guard = index($run_mask, q{if (!self.abiMetadataEmitted)});
my $cap_guard = index($run_mask,
    q{if (!self.capability190MetadataEmitted)});
my $rejection = index($run_mask, q{if (!allContracts)});
die "inventory one-shot or rejection guard is missing\n"
    if $abi_guard < 0 || $cap_guard < 0 || $rejection < 0;
die "capability shadow must follow 189 and precede aggregate rejection\n"
    unless $abi_guard < $cap_guard && $cap_guard < $rejection;
for my $guard ($abi_guard, $cap_guard, $rejection) {
    die "metadata/rejection guard must remain top-level in inventory attempt\n"
        unless brace_depth_at($run_mask, $guard) == 1;
}
my $abi_condition_open = index($run_mask, q{(}, $abi_guard);
my $abi_condition_close = balanced_close($run_mask, $abi_condition_open,
    q{(}, q{)});
my $abi_body_open = index($run_mask, "{", $abi_condition_close);
my $abi_body_close = balanced_close($run_mask, $abi_body_open,
    "{", "}");
die "candidate-189 guard must close before capability-190 guard\n"
    unless $abi_body_open >= 0 && $abi_body_close < $cap_guard;
my $abi_body = compact(substr($run_mask, $abi_body_open + 1,
    $abi_body_close - $abi_body_open - 1));
die "candidate-189 guard must contain exactly arm then emit\n"
    unless $abi_body eq
        q{self.abiMetadataEmitted=YES;MFInventoryEmitABI189Metadata();};
my $cap_condition_open = index($run_mask, q{(}, $cap_guard);
my $cap_condition_close = balanced_close($run_mask, $cap_condition_open,
    q{(}, q{)});
my $cap_body_open = index($run_mask, "{", $cap_condition_close);
my $cap_body_close = balanced_close($run_mask, $cap_body_open,
    "{", "}");
my $cap_body = compact(substr($run_mask, $cap_body_open + 1,
    $cap_body_close - $cap_body_open - 1));
die "capability one-shot body must only arm then emit\n"
    unless $cap_body eq
        q{self.capability190MetadataEmitted=YES;MFInventoryEmitCapability190Metadata();};
die "capability-190 guard must close before aggregate rejection\n"
    unless $cap_body_close < $rejection;
die "candidate-189 and capability-190 guards must be consecutive top-level statements\n"
    unless interval_is_whitespace($run_mask, $abi_body_close + 1,
                                  $cap_guard);
die "capability-190 guard and aggregate rejection must be consecutive top-level statements\n"
    unless interval_is_whitespace($run_mask, $cap_body_close + 1,
                                  $rejection);

print "inventoryCapabilityRows=18 resolverOutput=NULL logOnly=1 chronology=189-190-rejection oneShot=1 reachable=1 schemaExact=1 cCallAllowlist=1 wholeResultContained=1 preprocessedStructure=1 exactIntervals=1 directHeaders=1 expandedTableExact=1 expandedEmitterBodyExact=1 descriptorTokenSequenceExact=1 expandedResolverArgs=1 expandedLogArgs=1\n";
MF_WECHAT_CAPABILITY190_PERL
then
    fail "capability-190 inventory structure or exact table is invalid"
fi

contains "$MF_SOURCE" 'signatureRead=1 visibilityValueRead=1 contactObjectRead=1 usernameValueRead=1 contentCaptured=0' \
    "completion log must declare the exact value-read boundary"
contains "$MF_SOURCE" 'MFInventoryMethodSignatureMatches' \
    "proxy forwarding must require exact runtime method signatures"
contains "$MF_SOURCE" 'BOOL forwardingSignaturesMatch = serviceWrapperExactClass &&' \
    "proxy forwarding must require the exact proven wrapper"
contains "$MF_SOURCE" 'countSignatureMatches && indexSignatureMatches;' \
    "both proxy signatures must match before invocation"
contains "$MF_SOURCE" \
    'SEL unreadCountSelector =' \
    "inventory unread must use the device-observed session-manager selector"
contains "$MF_SOURCE" \
    'unreadCountSignature, "q", 3, unreadCountArgumentTypes' \
    "unread invocation must require the logged 64-bit one-object ABI"
contains "$MF_SOURCE" \
    '((MFInventoryUnreadCountIMP)(void *)objc_msgSend)(' \
    "unread must be read through the exact service-wrapper forwarding route"
contains "$MF_SOURCE" \
    'sessionManager,' \
    "unread forwarding must target the authenticated session-manager proxy"
contains "$MF_SOURCE" \
    'exactInternalUsername);' \
    "unread forwarding must receive only the validated internal username string"
if sed -n \
        '/((MFInventoryUnreadCountIMP)(void *)objc_msgSend)(/,/);/p' \
        "$MF_SOURCE" | grep -Fq 'object);'; then
    fail "unread forwarding must never pass the native MMSessionInfo object"
fi
awk '
    /exactInternalUsername = username;/ { identity = NR }
    /unreadInvocationAttemptCount \+= 1;/ { unread = NR }
    END { if (identity == 0 || unread == 0 || identity >= unread) exit 1 }
' "$MF_SOURCE" ||
    fail "validated internal identity must be established before unread invocation"
contains "$MF_SOURCE" \
    'exactInternalUsername.length > 0 &&' \
    "unread forwarding must fail closed without a validated internal username"
contains "$MF_SOURCE" \
    '@"unreadStateKnown": @(unreadStateKnown)' \
    "inventory must transmit whether the unread value is authoritative"
contains "$MF_SOURCE" \
    'unreadCountsLogged=0 identityLogged=0 contentCaptured=0' \
    "unread evidence must not expose counts, identities or message content"
contains "$MF_SOURCE" 'else if (forwardingSignaturesMatch)' \
    "proxy invocation must be isolated from the direct-manager route"
contains "$MF_SOURCE" 'reportedCount = ((MFInventoryCountIMP)(void *)objc_msgSend)(' \
    "proxy count must use normal Objective-C forwarding"
contains "$MF_SOURCE" 'objc_msgSend)(' \
    "proxy calls must use message dispatch instead of the real-manager IMP"
contains "$MF_SOURCE" 'invocationRoute = @"proxy-forwarding"' \
    "proxy invocation route must be explicit in evidence"
contains "$MF_SOURCE" 'contextClassChain=%@' \
    "MMContext runtime class evidence must be logged"
contains "$MF_SOURCE" 'sessionManagerClassChain=%@' \
    "session-manager runtime class evidence must be logged"
contains "$MF_SOURCE" 'object_getClass(object)' \
    "sampled values may expose only runtime class evidence"
contains "$MF_SOURCE" 'class_copyMethodList(runtimeClass, &methodCount)' \
    "MMSessionInfo ABI evidence must use runtime method metadata"
contains "$MF_SOURCE" 'class_copyPropertyList(runtimeClass, &propertyCount)' \
    "MMSessionInfo ABI evidence must use runtime property metadata"
contains "$MF_SOURCE" 'quick-reply-session-info-abi event=completed' \
    "MMSessionInfo metadata completion must be explicit"
contains "$MF_SOURCE" 'if (sessionInfoContactContract)' \
    "MMSessionInfo contact getter must fail closed when its contract changes"
contains "$MF_SOURCE" 'sessionInfoContactImplementation)(' \
    "MMSessionInfo contact getter must use only the exact verified IMP"
contains "$MF_SOURCE" 'sessionInfoContactExactClassCount=%lu' \
    "MMSessionInfo contact result must expose only bounded class evidence"
contains "$MF_SOURCE" 'visibilityValueRead=1 contactObjectRead=1 usernameValueRead=1 contentCaptured=0' \
    "MMSessionInfo value probe must declare its narrow read boundary"
contains "$MF_SOURCE" 'if (sessionInfoUsernameContract)' \
    "MMSessionInfo username getter must fail closed when its contract changes"
contains "$MF_SOURCE" 'sessionInfoUsernameImplementation)(' \
    "MMSessionInfo username getter must use only the exact verified IMP"
contains "$MF_SOURCE" 'usernameValueLogged=0 usernameDisplayed=0 usernamePersisted=0 usernameTransmitted=0' \
    "username values must not leave the WeChat process in this diagnostic"
contains "$MF_SOURCE" 'usernameValueRead=1 contentCaptured=0 snapshotPublished=0 navigationMutated=0' \
    "username diagnostics must declare the bounded value-read boundary"
contains "$MF_SOURCE" 'metadataOnly=1 newSelectorInvocation=0 ivarValueRead=0 identityRead=0 contentCaptured=0 snapshotPublished=0 navigationMutated=0' \
    "MMSessionInfo metadata log must declare the no-value boundary"
contains "$MF_SOURCE" 'MFInventoryEmitContactNicknameABIMetadata(observedExactContactClass)' \
    "nickname ABI metadata must require an observed exact CContact"
contains "$MF_SOURCE" 'current != contactClass && current != baseContactClass' \
    "nickname ABI metadata must stop outside CContact and CBaseContact"
contains "$MF_SOURCE" 'candidateBasis=runtime-name-contains-nick metadataOnly=1 getterInvoked=0 valueRead=0 valueLogged=0 aliasTargeted=0' \
    "nickname candidates must remain metadata-only and exclude alias targeting"
contains "$MF_SOURCE" 'quick-reply-contact-nickname-abi event=completed' \
    "nickname ABI metadata completion must be explicit"
contains "$MF_SOURCE" 'newSelectorInvocation=0 ivarValueRead=0 nicknameValueRead=0 usernameValueRead=0 aliasTargeted=0' \
    "nickname ABI metadata completion must declare the no-value boundary"
contains "$MF_SOURCE" 'privateInvocation=1 objectClassRead=1 signatureRead=1 visibilityValueRead=1 contactObjectRead=1 usernameValueRead=1 contentCaptured=0 snapshotPublished=0 navigationMutated=0' \
    "completion log must declare its narrow data and mutation boundary"
contains "$MF_SOURCE" '#import <UIKit/UIKit.h>' \
    "activation-context diagnostics must use the existing UIKit surface"
contains "$MF_SOURCE" 'MFInventoryMaximumActivationWindowCount = 16' \
    "activation surface inspection must have a fixed window bound"
contains "$MF_SOURCE" 'MFInventoryMaximumActivationControllerCount = 32' \
    "activation containment inspection must have a fixed node bound"
contains "$MF_SOURCE" 'MFInventoryMaximumActivationControllerDepth = 8' \
    "activation containment inspection must have a fixed depth bound"
contains "$MF_SOURCE" \
    'UINavigationController *activationNavigationController =' \
    "the one-shot inventory must retain only the proven activation navigation"
contains "$MF_SOURCE" 'for (UIScene *scene in application.connectedScenes)' \
    "surface diagnostics must inspect only existing connected scenes"
contains "$MF_SOURCE" 'for (UIWindow *window in windowScene.windows)' \
    "surface diagnostics must inspect only existing scene windows"
contains "$MF_SOURCE" 'stack.count == 1 && first == top && firstIsList && topIsList' \
    "the list-root candidate must require the settled one-controller stack"
contains "$MF_SOURCE" 'NSPointerFunctionsObjectPointerPersonality' \
    "containment traversal must deduplicate controller identity"
contains "$MF_SOURCE" 'controller.presentedViewController' \
    "containment traversal must inspect an existing presented controller"
contains "$MF_SOURCE" 'tab.selectedViewController' \
    "containment traversal must inspect the selected tab controller"
contains "$MF_SOURCE" 'navigation.visibleViewController' \
    "containment traversal must inspect the visible navigation controller"
contains "$MF_SOURCE" 'controller.childViewControllers ?: @[]' \
    "containment traversal must inspect existing UIKit children"
contains "$MF_SOURCE" 'controller.viewIfLoaded.window == window' \
    "a navigation candidate must belong to the inspected visible window"
contains "$MF_SOURCE" \
    'return listRootCandidateCount == 1 && !truncated &&' \
    "activation navigation must require exactly one untruncated candidate"
contains "$MF_SOURCE" 'quick-reply-activation-context event=container-controller' \
    "each bounded containment node must have a diagnostic event"
contains "$MF_SOURCE" 'quick-reply-activation-context event=container-completed' \
    "containment diagnostics must publish a bounded completion event"
contains "$MF_SOURCE" 'publicUIKitContainmentOnly=1 privateInvocation=0' \
    "containment diagnostics must explicitly remain public and read-only"
contains "$MF_SOURCE" 'quick-reply-activation-context event=surface-window' \
    "each bounded surface row must have a dedicated diagnostic event"
contains "$MF_SOURCE" 'quick-reply-activation-context event=surface-completed' \
    "surface diagnostics must publish an aggregate completion row"
contains "$MF_SOURCE" 'logicManagerClass = NSClassFromString(@"MMMsgLogicManager")' \
    "the manager service lookup must target the exact observed manager class"
contains "$MF_SOURCE" 'getServiceImplementation)(context,' \
    "the manager lookup must reuse the exact verified MMContext service path"
contains "$MF_SOURCE" 'logicManagerServiceWrapperExactClass' \
    "manager evidence must distinguish the exact service wrapper"
contains "$MF_SOURCE" 'logicManagerExactClass' \
    "manager evidence must distinguish the exact native manager"
contains "$MF_SOURCE" 'logicSourcePushSignatureMatches =' \
    "the wrapper source-relative Push signature must be compared without invocation"
contains "$MF_SOURCE" \
    '@"PushOtherBaseMsgControllerByContact:navigationController:animated:"' \
    "inventory must hand off only the source-relative native route contract"
contains "$MF_SOURCE" 'quick-reply-activation-context event=manager-service' \
    "manager acquisition must have a dedicated diagnostic event"
contains "$MF_SOURCE" 'serviceLookupOnly=1 signatureRead=1 managerMessageInvoked=0' \
    "manager diagnostics must explicitly prohibit manager behavior calls"
contains "$MF_SOURCE" 'BOOL activationContextContract =' \
    "behavior handoff must have one explicit activation-context gate"
contains "$MF_SOURCE" \
    'logicSourcePushSignatureMatches &&' \
    "route diagnostics must require the source-relative proxy Push signature"
contains "$MF_SOURCE" \
    'publishInventoryCandidates:rebindCandidates' \
    "display handoff must enter the live producer"
excludes "$MF_SOURCE" \
    'navigationController:activationContextContract ?' \
    "234 display handoff must not carry a navigation anchor"
excludes "$MF_SOURCE" \
    'managerProxy:activationContextContract ?' \
    "234 display handoff must not carry a manager proxy"
contains "$MF_SOURCE" 'objectAddressLogged=0 identityLogged=0 contentCaptured=0 navigationMutated=0 dockInteractionMutated=0 rebindCompleteMutated=0' \
    "activation-context diagnostics must preserve privacy and behavior"

for forbidden in \
    object_getIvar valueForKey: displayName \
    messageContent m_nsContent sqlite3_ WCDB FMDatabase NSManagedObjectContext \
    publishClientSnapshotItems activateOpaqueSessionHandle pushViewController \
    popViewController openURL CFPreferences writeToFile:
do
    excludes "$MF_SOURCE" "$forbidden" \
        "probe crossed its read-only class-inventory boundary: $forbidden"
done

echo "MFWeChat session-inventory source tests passed"
