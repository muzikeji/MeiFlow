#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TRANSPORT="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyTransport.m"
MF_PLATFORM_ROOT="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_ADAPTER=$(mktemp /private/tmp/mf-platform-production.XXXXXX)
MF_SERVICE=$(mktemp /private/tmp/mf-platform-small-window.XXXXXX)
MF_TRANSPORT_MUTATION=$(mktemp /private/tmp/mf-platform-transport-mutation.XXXXXX)
MF_HOOK_COORDINATOR="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyHookCoordinator.m"
trap 'rm -f "$MF_ADAPTER" "$MF_SERVICE" "$MF_TRANSPORT_MUTATION"' EXIT HUP INT TERM
# Inspect the runtime and its explicit stateless native-access/catalog owners.
cat "$MF_PROJECT_DIR/QuickReply/MFQuickReplyRuntimeValueProbe.m" \
    "$MF_PROJECT_DIR/QuickReply/MFPlatformObservedABIContracts.m" \
    "$MF_PROJECT_DIR/QuickReply/MFPlatformNativeAccess.m" > "$MF_ADAPTER"
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m" \
    >> "$MF_ADAPTER"
cat "$MF_HOOK_COORDINATOR" >> "$MF_ADAPTER"
MF_NOTIFICATION="$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationSmallWindowController.m"
MF_NOTIFICATION_LOOKUP="$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationConversationLookup.m"
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m" > "$MF_SERVICE"
MF_SESSION="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSessionContext.m"
MF_STORE="$MF_PROJECT_DIR/QuickReply/MFQuickReplySpringBoardStore.m"
MF_PLATFORM="$MF_PROJECT_DIR/QuickReply/MFQuickReplyPlatform.m"
MF_PLATFORM_HEADER="$MF_PROJECT_DIR/QuickReply/MFQuickReplyPlatform.h"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_ABI_DIAGNOSTIC="$MF_PROJECT_DIR/QuickReply/MFPlatformConversationABIDiagnosticProbe.m"
MF_LAUNCHER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
MF_WECHAT_PROFILE="$MF_PROJECT_DIR/layout/Library/libSandy/MeiFlowQuickReply.plist"
MF_QQ_PROFILE="$MF_PROJECT_DIR/layout/Library/libSandy/MeiFlowQuickReplyQQ.plist"
MF_DOUYIN_PROFILE="$MF_PROJECT_DIR/layout/Library/libSandy/MeiFlowQuickReplyDouyin.plist"

require() {
    file=$1
    pattern=$2
    message=$3
    if ! grep -Fq "$pattern" "$file"; then
        echo "MFPlatform QuickReply production source test failed: $message" >&2
        exit 1
    fi
}

reject() {
    file=$1
    pattern=$2
    message=$3
    if grep -Fq "$pattern" "$file"; then
        echo "MFPlatform QuickReply production source test failed: $message" >&2
        exit 1
    fi
}

# Production behavior is guarded by the explicit contracts below and focused
# platform tests. Do not pin the complete Douyin slice to a historical commit;
# that would reject an authorized behavior change without testing its contract.

assert_exact_platform_hello_server_schema() {
    file=$1
    awk '
        function add(key) {
            keyCount += 1
            seen[key] += 1
        }
        BEGIN {
            expected["protocolVersion"] = 1
            expected["op"] = 1
            expected["platform"] = 1
            expected["bundleIdentifier"] = 1
            expected["processName"] = 1
            expected["processGeneration"] = 1
            expected["clientNonce"] = 1
        }
        /^static BOOL MFPlatformHelloRequestIsValid\(/ {
            inFunction = 1
            foundFunction = 1
            next
        }
        inFunction && /^static BOOL MFPlatformRequestMatchesEndpoint\(/ {
            foundFunctionEnd = 1
            exit
        }
        inFunction && !inArray &&
            /NSArray<NSString[[:space:]]*\*>[[:space:]]*\*keys[[:space:]]*=[[:space:]]*@\[/ {
            inArray = 1
            foundArrayStart = 1
            next
        }
        inArray {
            if ($0 ~ /^[[:space:]]*\];[[:space:]]*$/) {
                inArray = 0
                foundArrayEnd = 1
                next
            }
            line = $0
            while (match(line, /@"[^"]+"/)) {
                token = substr(line, RSTART, RLENGTH)
                add(substr(token, 3, length(token) - 3))
                line = substr(line, RSTART + RLENGTH)
            }
            next
        }
        inFunction && foundArrayEnd &&
            /MFPlatformDictionaryHasExactlyKeys\(request,[[:space:]]*keys\)/ {
            usesExactKeys = 1
        }
        inFunction &&
            /MFPlatformReadInteger\(request\[@"protocolVersion"\],[[:space:]]*&protocolVersion\)/ {
            usesStrictProtocol = 1
        }
        END {
            if (!foundFunction || !foundFunctionEnd || !foundArrayStart ||
                !foundArrayEnd || !usesExactKeys || !usesStrictProtocol ||
                keyCount != 7) {
                exit 1
            }
            for (key in expected) {
                if (seen[key] != 1) exit 1
            }
            for (key in seen) {
                if (!(key in expected)) exit 1
            }
        }
    ' "$file" || {
        echo 'MFPlatform QuickReply production source test failed: server hello must use the exact seven-key schema and strict protocol type' >&2
        exit 1
    }
}

assert_exact_platform_hello_client_schema() {
    file=$1
    awk '
        function add(key) {
            keyCount += 1
            seen[key] += 1
        }
        BEGIN {
            expected["protocolVersion"] = 1
            expected["op"] = 1
            expected["platform"] = 1
            expected["bundleIdentifier"] = 1
            expected["processName"] = 1
            expected["processGeneration"] = 1
            expected["clientNonce"] = 1
        }
        /^static BOOL MFPlatformClientHandshake\(void\)/ {
            inFunction = 1
            foundFunction = 1
            next
        }
        inFunction && /^static NSTimeInterval MFPlatformClientRetryDelay/ {
            foundFunctionEnd = 1
            exit
        }
        inFunction && !inDictionary &&
            /NSDictionary[[:space:]]*\*[[:space:]]*request[[:space:]]*=[[:space:]]*@\{/ {
            inDictionary = 1
            foundDictionaryStart = 1
            next
        }
        inDictionary {
            if ($0 ~ /^[[:space:]]*};[[:space:]]*$/) {
                inDictionary = 0
                foundDictionaryEnd = 1
                next
            }
            line = $0
            while (match(line, /@"[^"]+"[[:space:]]*:/)) {
                token = substr(line, RSTART, RLENGTH)
                sub(/^@"/, "", token)
                sub(/"[[:space:]]*:$/, "", token)
                add(token)
                line = substr(line, RSTART + RLENGTH)
            }
            next
        }
        inFunction && foundDictionaryEnd && /MFPlatformClientSend\(/ {
            sendsHello = 1
        }
        END {
            if (!foundFunction || !foundFunctionEnd ||
                !foundDictionaryStart || !foundDictionaryEnd ||
                !sendsHello || keyCount != 7) {
                exit 1
            }
            for (key in expected) {
                if (seen[key] != 1) exit 1
            }
            for (key in seen) {
                if (!(key in expected)) exit 1
            }
        }
    ' "$file" || {
        echo 'MFPlatform QuickReply production source test failed: client hello must use the exact seven-key schema' >&2
        exit 1
    }
}

platform_server_source() {
    sed -n '/expectedPlatform:(MFQuickReplyPlatform)expectedPlatform {/,/NSString \*operation =/p' "$1"
}

assert_platform_server_uses_expected_bundle() {
    source=$(platform_server_source "$1")
    printf '%s\n' "$source" | grep -Fq \
        'MFQuickReplyPlatformBundleIdentifier(expectedPlatform)' || {
        echo 'MFPlatform QuickReply production source test failed: server does not derive the callback-bound bundle' >&2
        exit 1
    }
    printf '%s\n' "$source" | grep -Fq \
        'MFPlatformServerStates[expectedBundleIdentifier]' || {
        echo 'MFPlatform QuickReply production source test failed: server state is not selected from the callback-bound bundle' >&2
        exit 1
    }
    if printf '%s\n' "$source" | grep -Fq \
            'MFPlatformServerStates[request[@"bundleIdentifier"]]'; then
        echo 'MFPlatform QuickReply production source test failed: request bundle selects server state' >&2
        exit 1
    fi
}

assert_platform_same_session_precedes_clear() {
    source=$(platform_server_source "$1")
    printf '%s\n' "$source" | awk '
        /BOOL sameSession =/ { sawSame = 1 }
        sawSame && /if \(sameSession\)/ { sawBranch = 1 }
        sawBranch && /MFPlatformRetainedReply\(/ { sawReturn = 1 }
        !sawReturn && /state\.pending(RequestIdentifier|OpaqueHandle|Expiration|Completion)[[:space:]]*=/ {
            prematureClear = 1
        }
        sawReturn && /MFPlatformQuickReplyActivationCompletion superseded/ {
            sawReplacement = 1
        }
        END {
            if (!sawSame || !sawBranch || !sawReturn || prematureClear ||
                !sawReplacement) exit 1
        }
    ' || {
        echo 'MFPlatform QuickReply production source test failed: same hello session must return before replacement clears state' >&2
        exit 1
    }
}

platform_protocol_gate_source() {
    file=$1
    function_name=$2
    sed -n "/^static BOOL $function_name(/,/^}/p" "$file"
}

assert_platform_protocol_string_gates() {
    file=$1
    helper=$(sed -n \
        '/^static BOOL MFPlatformProtocolStringMatches(/,/^}/p' "$file")
    printf '%s\n' "$helper" | grep -Fq \
        'MFPlatformBoundedString(value, NO, maximumCharacters, maximumBytes)' || {
        echo 'MFPlatform QuickReply production source test failed: protocol string helper must bound untrusted values' >&2
        exit 1
    }
    printf '%s\n' "$helper" | grep -Fq \
        '[expected isEqualToString:(NSString *)value]' || {
        echo 'MFPlatform QuickReply production source test failed: protocol string helper must use the trusted expected value as receiver' >&2
        exit 1
    }

    hello=$(platform_protocol_gate_source "$file" \
        MFPlatformHelloRequestIsValid)
    endpoint=$(platform_protocol_gate_source "$file" \
        MFPlatformRequestMatchesEndpoint)
    authenticated=$(platform_protocol_gate_source "$file" \
        MFPlatformAuthenticatedRequest)
    for field in op platform bundleIdentifier processName; do
        printf '%s\n' "$hello" | grep -Fq \
            "MFPlatformProtocolStringMatches(request[@\"$field\"]" || {
            echo "MFPlatform QuickReply production source test failed: hello $field is not bounded before comparison" >&2
            exit 1
        }
    done
    for field in bundleIdentifier platform; do
        printf '%s\n' "$endpoint" | grep -Fq \
            "MFPlatformProtocolStringMatches(request[@\"$field\"]" || {
            echo "MFPlatform QuickReply production source test failed: endpoint $field is not bounded before comparison" >&2
            exit 1
        }
    done
    for field in op bundleIdentifier platform processGeneration clientNonce serverNonce; do
        printf '%s\n' "$authenticated" | grep -Fq \
            "MFPlatformProtocolStringMatches(request[@\"$field\"]" || {
            echo "MFPlatform QuickReply production source test failed: authenticated $field is not bounded before comparison" >&2
            exit 1
        }
    done
    for source in "$hello" "$endpoint" "$authenticated"; do
        if printf '%s\n' "$source" | grep -Eq \
            '\[request\[@"(op|platform|bundleIdentifier|processName|processGeneration|clientNonce|serverNonce)"\][[:space:]]*isEqualToString:'; then
            echo 'MFPlatform QuickReply production source test failed: an untrusted protocol request object is the string comparison receiver' >&2
            exit 1
        fi
    done
}

# Only Douyin's records protocol persists in SpringBoard; WeChat and QQ are
# live-v2 and their former Store files have no writer.
require "$MF_STORE" 'sessions-douyin-v1.plist' "platform Store file is missing: sessions-douyin-v1.plist"
for value in 'sessions-v2.plist' 'sessions-qq-v1.plist'; do
    reject "$MF_STORE" "$value" "retired platform Store file is back: $value"
done

for value in com.tencent.xin com.tencent.mqq com.ss.iphone.ugc.Aweme; do
    require "$MF_PROJECT_DIR/Runtime/MFConstants.h" "\"$value\"" \
        "shared constants omit $value"
done
for value in MF_BUNDLE_ID_WECHAT MF_BUNDLE_ID_QQ MF_BUNDLE_ID_DOUYIN; do
    require "$MF_PLATFORM" "MF_NS($value)" "platform mapping omits $value"
    require "$MF_SERVICE" "MF_NS($value)" "notification activation omits $value"
done
if [ -e "$MF_WECHAT_PROFILE" ]; then
    echo 'MFPlatform QuickReply production source test failed: retired legacy WeChat profile is still installed' >&2
    exit 1
fi
require "$MF_QQ_PROFILE" 'com.tencent.mqq' \
    'QQ profile omits its exact bundle'
require "$MF_QQ_PROFILE" 'com.xcode.meiflow.quickreply.qq.ipc' \
    'QQ profile omits its exact port'
reject "$MF_QQ_PROFILE" 'com.tencent.xin' \
    'QQ profile grants WeChat access'
reject "$MF_QQ_PROFILE" 'com.ss.iphone.ugc.Aweme' \
    'QQ profile grants Douyin access'
require "$MF_DOUYIN_PROFILE" 'com.ss.iphone.ugc.Aweme' \
    'Douyin profile omits its exact bundle'
require "$MF_DOUYIN_PROFILE" 'com.xcode.meiflow.quickreply.douyin.ipc' \
    'Douyin profile omits its exact port'
reject "$MF_DOUYIN_PROFILE" 'com.tencent.xin' \
    'Douyin profile grants WeChat access'
reject "$MF_DOUYIN_PROFILE" 'com.tencent.mqq' \
    'Douyin profile grants QQ access'
require "$MF_SERVICE" 'MFQuickReplyPlatformFromBundleIdentifier' \
    "Dock ownership must use the shared platform mapping"

require "$MF_MAKEFILE" 'QuickReply/MFPlatformQuickReplyRuntime.m' \
    'production adapter is not compiled'
require "$MF_MAKEFILE" 'QuickReply/MFPlatformConversationABIDiagnosticProbe.m' \
    'passive ABI diagnostic is not compiled'
if grep -Fq 'QuickReply/MFPlatformConversationGetterDiagnosticProbe.m' \
        "$MF_MAKEFILE"; then
    echo 'MFPlatform QuickReply production source test failed: getter diagnostic remains compiled' >&2
    exit 1
fi

require "$MF_ADAPTER" '#import "MFPlatformConversationABIDiagnosticProbe.h"' \
    'runtime does not own the passive ABI observer integration'
require "$MF_ADAPTER" '#import "MFABIContractMetadata.h"' \
    'runtime does not consume receiver-free metadata for returned-shape evidence'
require "$MF_ADAPTER" 'startPassiveForPlatform:self.platform' \
    'runtime does not start the passive ABI observer after platform selection'
require "$MF_ADAPTER" 'observeViewControllerDidAppear:controller' \
    'unique lifecycle hook does not forward to the passive ABI observer'
if [ "$(grep -Fc 'MSHookMessageEx(UIViewController.class, @selector(viewDidAppear:)' "$MF_HOOK_COORDINATOR")" -ne 1 ] ||
   [ "$(grep -Fc 'static void MFObservedViewDidAppearHook(' "$MF_HOOK_COORDINATOR")" -ne 1 ]; then
    echo 'MFPlatform QuickReply production source test failed: coordinator must retain exactly one production UIViewController viewDidAppear hook declaration and installation' >&2
    exit 1
fi

awk '
    /static void MFObservedViewDidAppearHook\(UIViewController \*controller,/ { inHook = 1 }
    inHook && /MFObservedOriginalViewDidAppear\(controller, selector, animated\);/ { original = NR }
    inHook && /didObserveViewControllerDidAppear:animated:/ { sink = NR }
    inHook && /^}/ { exit !(original > 0 && sink > original) }
    END { exit !(original > 0 && sink > original) }
' "$MF_HOOK_COORDINATOR" || {
    echo 'MFPlatform QuickReply production source test failed: coordinator must forward viewDidAppear only after the App original returns' >&2
    exit 1
}
awk '
    /- \(void\)hookCoordinator:\(id\)coordinator/ { inMethod = 1 }
    inMethod && /\[self observeControllerDidAppear:controller\]/ { runtime = NR }
    inMethod && /observeViewControllerDidAppear:controller/ { passive = NR }
    inMethod && /^}/ && runtime > 0 { exit !(passive > runtime) }
    END { exit !(runtime > 0 && passive > runtime) }
' "$MF_PLATFORM_ROOT" 2>/dev/null || {
    echo 'MFPlatform QuickReply production source test failed: passive ABI observer must remain after runtime observation' >&2
    exit 1
}
reject "$MF_ABI_DIAGNOSTIC" 'CFBundleShortVersionString' \
    'passive ABI observer reads an App version'
reject "$MF_ABI_DIAGNOSTIC" 'CFBundleVersion' \
    'passive ABI observer reads an App build'

require "$MF_TRANSPORT" 'MFPlatformQuickReplyHelloMessageID = 100' \
    'isolated protocol range is missing'
require "$MF_TRANSPORT" 'opaqueHandleForNotificationThreadIdentifier' \
    'unique notification identity resolver is missing'
require "$MF_TRANSPORT" 'opaqueHandleForNotificationIdentityCandidate' \
    'QQ object-graph identity candidate resolver is missing'
require "$MF_TRANSPORT" 'if (matches.count > 1)' \
    'ambiguous notification identity is not fail-closed'
require "$MF_TRANSPORT" 'state.pendingRequestIdentifier.length > 0' \
    'single-flight activation gate is missing'
require "$MF_TRANSPORT" '@"timed-out"' \
    'activation timeout terminal state is missing'
require "$MF_TRANSPORT" 'MFSandboxApplyProfile(profileName.UTF8String' \
    'platform transport must use the shared libSandy loader'
require "$MF_PROJECT_DIR/Runtime/MFSandboxProfile.h" '"libSandy_applyProfile"' \
    'shared libSandy loader must use the device-proven libSandy symbol'
if grep -Fq '"SandyApplyProfile"' "$MF_TRANSPORT" "$MF_PROJECT_DIR/Runtime/MFSandboxProfile.h"; then
    echo 'MFPlatform QuickReply production source test failed: 78 nonexistent libSandy symbol returned' >&2
    exit 1
fi
require "$MF_TRANSPORT" 'MFPlatformQuickReplyMaximumClientAttempts = 4' \
    'startup profile/hello retry must remain bounded'
require "$MF_TRANSPORT" 'MFPlatformClientPrepareHandshakeAttempt(attempt + 1)' \
    'hello must retry after a startup profile race'
require "$MF_TRANSPORT" 'MFPlatformClientPublishRecordsAttempt(records, completion,' \
    'publish must retry rather than permanently drop the first inventory'
require "$MF_TRANSPORT" 'client-publish-normalize-rejected' \
    'client record normalization failures are not diagnosable'
require "$MF_TRANSPORT" 'normalizationReason' \
    'client normalization does not return a value-free reason'
for obsolete in \
    MFPlatformQQVersion \
    MFPlatformQQBuild \
    MFPlatformDouyinVersion \
    MFPlatformDouyinBuild \
    CFBundleShortVersionString \
    CFBundleVersion \
    bundleVersion \
    bundleBuild; do
    if grep -Fq "$obsolete" "$MF_TRANSPORT"; then
        echo "MFPlatform QuickReply production source test failed: version/build transport token remains: $obsolete" >&2
        exit 1
    fi
done
require "$MF_TRANSPORT" 'MFQuickReplyCurrentProcessMatchesPlatform' \
    'platform transport must gate the current process through shared identity'
require "$MF_TRANSPORT" 'processName' \
    'versionless hello must preserve exact process identity'
require "$MF_TRANSPORT" 'MFPlatformQuickReplyQQPortName' \
    'QQ endpoint must have a dedicated port'
require "$MF_TRANSPORT" 'MFPlatformQuickReplyDouyinPortName' \
    'Douyin endpoint must have a dedicated port'
require "$MF_TRANSPORT" 'MFPlatformQuickReplyPortNameForPlatform' \
    'client/server port mapping must derive from central platform identity'
require "$MF_TRANSPORT" 'MFPlatformQuickReplyProfileNameForPlatform' \
    'client profile mapping must derive from central platform identity'
require "$MF_TRANSPORT" 'MFPlatformQuickReplyServerCallback' \
    'platform endpoints must own their local callbacks'
require "$MF_TRANSPORT" 'expectedBundleIdentifier' \
    'server state must be selected from callback-bound bundle identity'
reject "$MF_TRANSPORT" 'CFSTR("com.xcode.meiflow.quickreply.ipc")' \
    'platform transport still uses the WeChat shared endpoint'
reject "$MF_TRANSPORT" '[request[@"protocolVersion"] integerValue]' \
    'platform protocol admission remains coercive'
assert_exact_platform_hello_server_schema "$MF_TRANSPORT"
assert_exact_platform_hello_client_schema "$MF_TRANSPORT"
assert_platform_server_uses_expected_bundle "$MF_TRANSPORT"
assert_platform_same_session_precedes_clear "$MF_TRANSPORT"
assert_platform_protocol_string_gates "$MF_TRANSPORT"
sed 's|MFPlatformProtocolStringMatches(request\[@"op"\], operation, 32, 64)|[request[@"op"] isEqualToString:operation]|' \
    "$MF_TRANSPORT" > "$MF_TRANSPORT_MUTATION"
if (assert_platform_protocol_string_gates "$MF_TRANSPORT_MUTATION") \
    >/dev/null 2>&1; then
    echo 'MFPlatform QuickReply production source test failed: protocol comparison mutation did not fail the source guard' >&2
    exit 1
fi

require "$MF_ADAPTER" 'MFObservedDouyinSelectOffset = 524069020' \
    'Douyin connector is not pinned to the observed ABI'
require "$MF_ADAPTER" 'MFQuickReplyCurrentProcessMatchesPlatform(platform)' \
    'platform runtime must use centralized exact process identity'
require "$MF_ADAPTER" \
    'notificationIdentityHandlerReady=%d capabilityDiscovery=started versionRead=0' \
    'platform runtime startup log must state versionless capability discovery'
for obsolete in MFObservedQQVersion MFObservedQQBuild \
                MFObservedDouyinVersion MFObservedDouyinBuild \
                CFBundleShortVersionString CFBundleVersion \
                9.3.35 9.3.35.609 39.9.0 399017 exactVersion= \
                version-pinned; do
    reject "$MF_ADAPTER" "$obsolete" \
        "platform runtime must not retain version admission token: $obsolete"
done
require "$MF_PLATFORM_HEADER" \
    'A platform adapter admits exact process identity, then independently gates' \
    'platform adapter contract must separate process identity from capability safety'
reject "$MF_PLATFORM_HEADER" 'exact App-version gate' \
    'platform adapter contract must not require an App-version gate'
require "$MF_ADAPTER" 'MFObservedQQContextOffset = 134031840' \
    'QQ completion getter is not pinned'
require "$MF_ADAPTER" 'collectionView:didSelectItemAtIndexPath:' \
    'QQ actual collection selection observer is missing'
require "$MF_ADAPTER" 'MFObservedQQListPartOffset = 2114740' \
    'QQ current msgListViewPart getter is not pinned to the installed binary'
require "$MF_ADAPTER" 'MFObservedQQSessionRawDataOffset = 149965068' \
    'QQ current sessionRawData getter is not pinned'
require "$MF_ADAPTER" 'MFObservedQQSessionIndexMapOffset = 149965516' \
    'QQ current sessionIndexMap getter is not pinned'
require "$MF_ADAPTER" 'MFObservedQQCurrentContactClass' \
    'QQ OCRecentContactInfo exact owner is missing'
require "$MF_ADAPTER" 'MFObservedQQCurrentPeerUIDOffset = 103705292' \
    'QQ current peerUid getter is not pinned'
require "$MF_ADAPTER" 'MFObservedQQCurrentPeerUINOffset = 103705312' \
    'QQ current integer peerUin getter is not pinned'
require "$MF_ADAPTER" 'event=qq-inventory-bound' \
    'QQ full current-list inventory contract is missing'
for shape_field in \
    'partGetterContract=%d' \
    'partPresent=%d' \
    'partRuntimeClass=%@' \
    'expectedPartClassAvailable=%d' \
    'partExact=%d' \
    'rawDataPresent=%d' \
    'rawDataRuntimeClass=%@' \
    'indexMapPresent=%d' \
    'indexMapRuntimeClass=%@' \
    'partViewPresent=%d' \
    'partViewRuntimeClass=%@'; do
    require "$MF_ADAPTER" "$shape_field" \
        "QQ returned list shape is missing: $shape_field"
done
require "$MF_ADAPTER" 'MFABIContractMetadataSnapshot(' \
    'QQ part getter shape does not use receiver-free exact metadata'
require "$MF_ADAPTER" 'object_getClass(part) == partClass' \
    'QQ list part exact runtime class is not reported'
require "$MF_ADAPTER" \
    'phase=qq-public-topology gate=qq-collection-selection' \
    'QQ exact public selection metadata lacks a stable phase/gate'
require "$MF_ADAPTER" 'arguments=%u' \
    'QQ exact public selection metadata omits its argument count'
require "$MF_ADAPTER" \
    'metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0 URLLogged=0 pathLogged=0 fullPathLogged=0 contentCaptured=0 navigationMutated=0' \
    'QQ topology/shape evidence does not state the complete privacy boundary'
require "$MF_ADAPTER" 'unsupportedClassCount=' \
    'QQ skipped native rows cannot be classified value-free'
require "$MF_ADAPTER" 'remoteAvatarCandidateCount=' \
    'QQ placeholder sources cannot be distinguished value-free'
require "$MF_ADAPTER" 'MFObservedQQDataLineController' \
    'QQ DataLine settled surface is missing'
require "$MF_ADAPTER" '@"qq-special|dataline|%llu|%llu|%@"' \
    'QQ DataLine lacks a stable special-session identity'
require "$MF_ADAPTER" 'sessionType == 10' \
    'QQ DataLine identity is not gated by the observed session type'
require "$MF_ADAPTER" 'chatType == 8' \
    'QQ DataLine identity is not gated by the observed chat type'
require "$MF_ADAPTER" '@"contactId", "Q16@0:8"' \
    'QQ DataLine identity does not consume the exact contactId ABI'
require "$MF_ADAPTER" '[keys addObject:nativeIdentifier]' \
    'QQ special session cannot resolve through the current native index map'
if grep -Fq '[self emitQQNativeDiagnosticForPart:' "$MF_ADAPTER" ||
   grep -Fq '[self emitQQControllerDiagnostic:' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: 86 QQ diagnostic traversal remains active' >&2
    exit 1
fi
require "$MF_ADAPTER" 'MFQuickReplyNormalizedNickname' \
    'platform nicknames are not normalized to the transport contract'
require "$MF_ADAPTER" 'event=qq-list-context' \
    'QQ current part/container shape is not logged value-free'
require "$MF_ADAPTER" 'event=qq-production-route-preflight' \
    'QQ activation lacks its native high-level preflight'
require "$MF_ADAPTER" 'provider=commonutil-c2c' \
    'QQ C2C activation lost its validated provider'
require "$MF_ADAPTER" 'provider=groupremote-group' \
    'QQ group activation lost its validated provider'
require "$MF_ADAPTER" 'event=qq-production-settle-observed' \
    'QQ activation lacks exact route-key settlement'
require "$MF_ADAPTER" 'event=qq-list-selection-observed' \
    'QQ selected cell avatar observation is missing'
require "$MF_ADAPTER" 'observerOnly=1 navigationMutated=0 identityLogged=0 avatarBytesLogged=0' \
    'QQ selection observer must remain value-free and non-navigating'
require "$MF_ADAPTER" 'MFObservedDouyinConversationIDOffset = 513169468' \
    'Douyin completion getter is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinSessionIDOffset = 524127672' \
    'Douyin sessionId getter is not pinned to 79 evidence'
require "$MF_ADAPTER" 'MFObservedDouyinAvatarImageOffset = 524115272' \
    'Douyin model avatar getter is not pinned to 79 evidence'
require "$MF_ADAPTER" 'MFObservedDouyinConversationClass' \
    'Douyin TIMXOConversation exact owner is missing'
require "$MF_ADAPTER" 'MFObservedDouyinConversationIdentifierOffset = 613281684' \
    'Douyin conversation identifier getter is not pinned to the installed binary'
require "$MF_ADAPTER" 'MFObservedDouyinConversationShortIDOffset = 613281840' \
    'Douyin conversation ShortID getter is not pinned to the installed binary'
require "$MF_ADAPTER" 'MFObservedDouyinConversationSortOrderOffset =' \
    'Douyin native conversation order getter is not pinned'
require "$MF_ADAPTER" '613282440' \
    'Douyin native conversation order offset does not match the installed binary'
require "$MF_ADAPTER" 'MFObservedDouyinCoreFactorySharedOffset = 317802452' \
    'Douyin process bootstrap factory is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinGlobalChatManagerOffset = 518151516' \
    'Douyin global chat manager getter is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinGlobalChatDictionaryOffset = 518066020' \
    'Douyin global chat dictionary getter is not pinned'
require "$MF_ADAPTER" 'event=douyin-global-bootstrap' \
    'Douyin inventory still depends only on the private-message page'
for shape_field in \
    'factoryPresent=%d' \
    'factoryClass=%@' \
    'managerPresent=%d' \
    'managerClass=%@' \
    'chatDictPresent=%d' \
    'chatDictClass=%@'; do
    require "$MF_ADAPTER" "$shape_field" \
        "Douyin returned bootstrap shape is missing: $shape_field"
done
require "$MF_ADAPTER" \
    'factoryPresent=%d factoryClass=%@ managerPresent=%d managerClass=%@ chatDictPresent=%d chatDictClass=%@' \
    'Douyin bootstrap shapes must preserve factory-manager-dictionary order'
require "$MF_ADAPTER" 'MFObservedDouyinHighLevelTransferOffset = 522714060' \
    'Douyin high-level conversation route is not pinned'
require "$MF_ADAPTER" 'route=high-level-transfer' \
    'Douyin has no route when ChatList is absent'
require "$MF_ADAPTER" 'event=douyin-high-level-completion' \
    'Douyin high-level route still discards native completion evidence'
require "$MF_ADAPTER" 'firstArgumentClass=' \
    'Douyin high-level completion does not classify its native result'
require "$MF_ADAPTER" 'errorDescriptionLogged=0 errorDomainLogged=0' \
    'Douyin high-level completion diagnostic can leak native error text'
require "$MF_ADAPTER" 'completionAttached=1' \
    'Douyin high-level route does not report its completion contract'
require "$MF_ADAPTER" 'exactSessionIdentifier' \
    'Douyin full inventory does not bind sessionId to conversation identifier'
require "$MF_ADAPTER" 'event=douyin-selection-identity-validated' \
    'Douyin selected model must be related to the settled page identity'
require "$MF_ADAPTER" 'session.nativeListIdentity = nativeListIdentityValidated ?' \
    'an unvalidated Douyin sessionId must never drive activation'
require "$MF_ADAPTER" 'MFObservedClassMatchesExpectedBase' \
    'Douyin dynamic subclasses are not bounded to the installed base class'
require "$MF_ADAPTER" 'avatarIsPlaceholder' \
    'platform sessions cannot preserve a previously valid avatar'
require "$MF_ADAPTER" 'if (realAvatar || session.avatarData == nil)' \
    'a placeholder can overwrite a previously valid avatar'
require "$MF_ADAPTER" 'MFObservedQQCurrentAvatarURLOffset = 103705528' \
    'QQ remote avatar source is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinAvatarURLModelOffset = 524127744' \
    'Douyin avatar URL model is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinIsFromIMSDKOffset = 524098428' \
    'Douyin native eligibility is not pinned to isFromIMSDK'
require "$MF_ADAPTER" 'MFObservedDouyinDSAvatarImageOffset = 524138148' \
    'Douyin native dsAvatarImage diagnostic ABI is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinModelTypeOffset = 524127680' \
    'Douyin model type diagnostic ABI is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinServiceTypeOffset = 524127688' \
    'Douyin service type diagnostic ABI is not pinned'
require "$MF_ADAPTER" 'nativeEligibility=isFromIMSDK' \
    'Douyin list does not publish from App-native eligibility'
require "$MF_ADAPTER" 'if (!fromIMSDK)' \
    'Douyin non-conversation rows are not explicitly excluded'
require "$MF_ADAPTER" 'candidates.count == eligibleCount' \
    'Douyin eligible list is not committed atomically'
require "$MF_ADAPTER" 'MFObservedDouyinAvatarOffset = 524117960' \
    'Douyin native NSURL avatar getter is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinAvatarUtilitySharedOffset = 521445168' \
    'Douyin App-native avatar utility singleton is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinAvatarUtilityLoadOffset = 521445284' \
    'Douyin App-native avatar load ABI is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinAvatarCancelOffset = 521466820' \
    'Douyin App-native avatar cancellation ABI is not pinned'
require "$MF_ADAPTER" 'source=app-native-loader' \
    'Douyin avatar completion does not use the App-native loader'
require "$MF_ADAPTER" 'MFObservedCancelDouyinAvatarCaptureView(captureView)' \
    'Douyin App-native avatar request is not cancelled at lifecycle boundaries'
require "$MF_ADAPTER" 'if ([self.platformIdentifier isEqualToString:@"douyin"])' \
    'Douyin avatar work is not separated from the generic URLSession path'
require "$MF_ADAPTER" '[self startDouyinNativeAvatarLoadForSession:session' \
    'Douyin placeholder avatars do not enter the App-native loader'
require "$MF_ADAPTER" 'MFObservedDouyinListSetChatListOffset = 524033260' \
    'Douyin authoritative ChatList update event is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinChatsUpdatedOffset = 518009592' \
    'Douyin homepage chat readiness event is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinChatsUpdatedLegacyOffset = 518008152' \
    'Douyin legacy homepage chat readiness event is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinLoadSessionsOffset = 517997384' \
    'Douyin one-shot native session load ABI is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinDidLoadAllOffset = 518020480' \
    'Douyin native load completion event is not pinned'
require "$MF_ADAPTER" '!self.douyinLoadSessionsInvoked' \
    'Douyin native session load is not process-bounded to one invocation'
require "$MF_ADAPTER" 'self.douyinLoadSessionsInvoked = YES;' \
    'Douyin one-shot gate is not committed before native invocation'
require "$MF_ADAPTER" 'event=douyin-native-load-completed' \
    'Douyin native load completion cannot refresh the homepage seed'
require "$MF_ADAPTER" 'source=native-chat-update' \
    'Douyin homepage bootstrap cannot recover after initial exhaustion'
if grep -Fq '[self emitDouyinNativeDiagnosticForController:' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: 86 Douyin cache traversal remains active' >&2
    exit 1
fi
DOUYIN_NATIVE_AVATAR_SOURCE=$(awk '
    /^- \(void\)startDouyinNativeAvatarLoadForSession:/ {
        seen += 1
        if (seen == 2) inside = 1
    }
    inside { print }
    inside && /^- \(void\)cancelAvatarLoadsForBackground:/ { exit }
' "$MF_ADAPTER")
if printf '%s\n' "$DOUYIN_NATIVE_AVATAR_SOURCE" | \
        grep -Fq 'dataTaskWithURL'; then
    echo 'MFPlatform QuickReply production source test failed: Douyin native avatar loader starts a plugin URLSession request' >&2
    exit 1
fi
require "$MF_ADAPTER" 'MFObservedIESIMURLModelClass = @"IESIMURLModel"' \
    'Douyin avatar URL model class is not pinned to the current App model'
require "$MF_ADAPTER" 'MFObservedIESIMURLModelURLListOffset = 523465648' \
    'Douyin avatar URL list getter is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinSecondaryAvatarURLModelOffset =' \
    'Douyin secondary avatar URL model is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinAvatarIconURLModelOffset = 524127760' \
    'Douyin icon avatar URL model is not pinned'
require "$MF_ADAPTER" '@"secondaryAvatarURLModel"' \
    'Douyin secondary avatar candidates are not consumed'
require "$MF_ADAPTER" '@"avatarIconURLModel"' \
    'Douyin icon avatar candidates are not consumed'
require "$MF_ADAPTER" 'MFObservedQQProAvatarViewClass =' \
    'QQ native ProAvatarView diagnostic class is missing'
require "$MF_ADAPTER" 'MFObservedQQProAvatarListBindOffset = 157191448' \
    'QQ message-list avatar binding ABI is not pinned'
require "$MF_ADAPTER" 'MFObservedQQProAvatarLoadOffset = 157186724' \
    'QQ actual avatar-load ABI is not pinned'
require "$MF_ADAPTER" 'MFObservedQQProAvatarGetImageOffset = 157187592' \
    'QQ displayed-image getter ABI is not pinned'
require "$MF_ADAPTER" '"v64@0:8@16q24q32q40q48@56"' \
    'QQ avatar-load types are not exact'
require "$MF_ADAPTER" 'event=qq-avatar-native-load' \
    'QQ actual avatar parameters are not observable'
require "$MF_ADAPTER" 'identityMatchesBoundPeer=%d' \
    'QQ diagnostic cannot correlate load identity with the bound list row'
require "$MF_ADAPTER" 'MFObservedOriginalQQAvatarListBind(' \
    'QQ avatar binding hook does not forward the App implementation'
require "$MF_ADAPTER" 'MFObservedOriginalQQAvatarLoad(view' \
    'QQ avatar load hook does not forward the App implementation'
require "$MF_ADAPTER" 'MFObservedQQAvatarDiagnosticMaximumEvents = 128' \
    'QQ avatar diagnostic is not process bounded'
require "$MF_ADAPTER" 'qqAvatarDiagnosticBindSignatures' \
    'QQ avatar binding diagnostic is still exhausted by duplicate rows'
require "$MF_ADAPTER" 'qqAvatarDiagnosticLoadSignatures' \
    'QQ avatar load diagnostic is still exhausted by duplicate calls'
require "$MF_ADAPTER" 'deduplicatedBySignature=1' \
    'QQ avatar diagnostic does not report its unique-signature contract'
require "$MF_ADAPTER" 'MFObservedQQAvatarIdentitySourcesForBinding' \
    'QQ avatar identity is not correlated with the current contact'
for match_field in \
    matchesPeerUID \
    matchesPeerUIN \
    matchesNativeID \
    matchesContactID \
    matchesDiffIdentifier; do
    require "$MF_ADAPTER" "$match_field=%d" \
        "QQ avatar diagnostic omits identity source: $match_field"
done
require "$MF_ADAPTER" 'observerOnly=1 forceDownloadInvoked=0 identityLogged=0 avatarBytesLogged=0' \
    'QQ avatar diagnostic can mutate or expose private values'
require "$MF_ADAPTER" 'MFObservedQQProAvatarServiceClass =' \
    'QQ exact global ProAvatar service class is missing'
require "$MF_ADAPTER" 'MFObservedQQProAvatarMemoryOffset = 157156384' \
    'QQ exact in-memory avatar provider is not pinned'
require "$MF_ADAPTER" 'MFObservedQQProAvatarAsyncLoadOffset = 157161168' \
    'QQ exact asynchronous avatar provider is not pinned'
require "$MF_ADAPTER" 'MFObservedQQProAvatarPathOffset = 157169508' \
    'QQ exact avatar cache path provider is not pinned'
require "$MF_ADAPTER" '"@56@0:8@16q24q32q40@?48"' \
    'QQ asynchronous avatar provider types are not exact'
require "$MF_ADAPTER" 'chatType == 1 ? 1 : 4' \
    'QQ C2C and Group avatar types do not use the observed native mapping'
require "$MF_ADAPTER" 'session.qqAvatarProviderSize = 140;' \
    'QQ avatar provider does not use the observed native size'
if grep -Fq 'messageType2AvatarIdentityType:' "$MF_ADAPTER" ||
   grep -Fq 'forceDownloadAvatar' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: guessed or force-download QQ provider remains active' >&2
    exit 1
fi
require "$MF_ADAPTER" 'MFObservedDouyinCustomizedAvatarBlockOffset =' \
    'Douyin customized avatar getter is not pinned'
require "$MF_ADAPTER" '"@?16@0:8"' \
    'Douyin customized avatar getter types are not exact'
require "$MF_ADAPTER" 'event=douyin-avatar-source-summary' \
    'Douyin avatar source coverage is not summarized'
require "$MF_ADAPTER" 'conversationIcon=%lu' \
    'Douyin inherited conversation icon source is not classified'
require "$MF_ADAPTER" 'customizedOnly=%lu noCandidate=%lu URLLogged=0' \
    'Douyin missing avatar candidates are not value-free diagnosable'
require "$MF_ADAPTER" 'event=douyin-avatar-no-candidate-shape' \
    'Douyin no-candidate sessions lack a type-only diagnostic'
require "$MF_ADAPTER" 'modelTypeHistogram=%@ serviceTypeHistogram=%@ conversationTypeHistogram=%@ numericOnly=1' \
    'Douyin no-candidate diagnostic is not limited to numeric type histograms'
require "$MF_ADAPTER" 'routeEligibilityKnown=%d routeEligible=%d' \
    'Douyin high-level eligibility is not auditable'
require "$MF_ADAPTER" 'modelType == 0 && serviceType == 0 && conversationType == 1' \
    'Douyin one-to-one TIM-to-transfer type binding is not exact'
require "$MF_ADAPTER" 'modelType == 100 && serviceType == 0 && conversationType == 2' \
    'Douyin group TIM-to-transfer type binding is not exact'
require "$MF_ADAPTER" '*transferTypeOut = group ? 1 : 0;' \
    'Douyin native transfer type does not map TIM 1/2 to utility 0/1'
require "$MF_ADAPTER" 'transferMapping=tim-1-2_to_native-0-1' \
    'Douyin transfer type mapping is not observable'
require "$MF_ADAPTER" 'cachedEvidenceUsed' \
    'Douyin page-independent activation still requires a live weak route model'
require "$MF_ADAPTER" 'session.douyinRouteEligibilityVerified' \
    'Douyin verified route eligibility is not retained with the stable session'
require "$MF_ADAPTER" 'transferConversationType, fromController, nil,' \
    'Douyin high-level transfer still receives the TIM conversation type directly'
require "$MF_ADAPTER" 'eligibilityUnknown=%lu' \
    'Douyin full Base-model inventory does not report unknown eligibility'
require "$MF_ADAPTER" 'MFObservedDouyinListRefreshDebounce = 0.12' \
    'Douyin list updates are not event-coalesced'
require "$MF_ADAPTER" 'event=douyin-list-refresh-drained' \
    'Douyin list event batch is not auditable'
require "$MF_ADAPTER" 'periodicTimer=0' \
    'Douyin list coalescing can be confused with polling'
require "$MF_ADAPTER" 'lastDouyinInventoryStructure' \
    'Douyin list publication lacks a structural digest'
require "$MF_ADAPTER" 'structuralDigestChanged=%d stableAvatarChanged=%d publishRequested=%d globalInventoryPreserved=1 dynamicCellRecapture=0' \
    'Douyin structural/avatar publication decision is not explicit'
require "$MF_ADAPTER" 'if (publishRequested)' \
    'Douyin unchanged list snapshots still publish'
require "$MF_ADAPTER" 'existingSession.avatarIsPlaceholder' \
    'Douyin native model refresh must not treat cached display as current avatar completion'
require "$MF_ADAPTER" 'MFObservedMaximumConcurrentAvatarLoads = 2' \
    'platform avatar downloads lack a process-wide concurrency bound'
if grep -Fq 'MFObservedDouyinAutomaticAvatarLoadLimit' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: Douyin avatar work is still limited to a partial inventory' >&2
    exit 1
fi
require "$MF_ADAPTER" 'MFObservedMaximumConcurrentAvatarLoads;' \
    'the URL session does not consume the process-wide concurrency bound'
require "$MF_ADAPTER" 'MFObservedMaximumAvatarURLCandidates = 4' \
    'avatar CDN fallback fan-out is not bounded'
require "$MF_ADAPTER" 'event=avatar-updated' \
    'asynchronous avatar completion does not trigger an audited update'
require "$MF_ADAPTER" 'event=avatar-load-failed' \
    'avatar fallback failures are not diagnosable without exposing values'
require "$MF_ADAPTER" 'nextAttempt < candidateSnapshot.count' \
    'avatar URLList candidates do not use bounded event-driven fallback'
require "$MF_ADAPTER" 'event=avatar-loads-cancelled' \
    'backgrounding does not terminate queued platform avatar work'
require "$MF_ADAPTER" 'event=avatar-batch-publish' \
    'avatar completions are not consolidated before publication'
require "$MF_ADAPTER" 'lastCompletedPublicationRecords' \
    'identical platform snapshots can still rewrite Store and Dock'
require "$MF_ADAPTER" 'session.nativeOrder = (NSUInteger)indexPath.row;' \
    'Douyin visible list does not refresh the homepage native order'
require "$MF_ADAPTER" 'session.nativeOrder = nativeOrder++;' \
    'platform inventories do not assign stable native order'
require "$MF_ADAPTER" 'twoPhaseCommit=1' \
    'Douyin list order is not committed atomically'
DOUYIN_LIST_SOURCE=$(sed -n \
    '/- (void)enumerateDouyinListController:/,/- (NSDictionary<NSString \*, id> \*)douyinIdentityValuesFromModel:/p' \
    "$MF_ADAPTER")
if printf '%s\n' "$DOUYIN_LIST_SOURCE" | \
        grep -Fq 'removeObjectForKey:identity'; then
    echo 'MFPlatform QuickReply production source test failed: page-local ChatList can still delete the global inventory' >&2
    exit 1
fi
require "$MF_ADAPTER" 'globalInventoryPreserved=1' \
    'Douyin page bindings do not report global-inventory preservation'
require "$MF_ADAPTER" 'event=douyin-global-route-selected' \
    'Douyin Dock does not select the unique high-level route'
require "$MF_ADAPTER" 'route=unique-high-level' \
    'Douyin Dock route is not explicitly unique'
require "$MF_ADAPTER" 'listNavigationInvoked=0 rowMaterialized=0 rootResetInvoked=0' \
    'Douyin Dock still depends on ChatList navigation'
require "$MF_ADAPTER" 'scrollToRowAtIndexPath:indexPath' \
    'Douyin exact-cell avatar recovery no longer materializes its App row'
require "$MF_ADAPTER" 'atScrollPosition:UITableViewScrollPositionMiddle' \
    'Douyin exact-cell avatar materialization is not deterministic'
require "$MF_ADAPTER" '[tableView setContentOffset:originalOffset animated:NO]' \
    'Douyin exact-cell avatar recovery leaves the native list scrolled'
if grep -Fq 'scrollToRowAtIndexPath:indexPath' "$MF_ADAPTER" &&
   grep -Fq 'animated:YES' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: Douyin offscreen row materialization animates visible UI' >&2
    exit 1
fi
require "$MF_ADAPTER" 'immediateNegativeAck=%d' \
    'Douyin high-level completion errors are not terminal immediately'
require "$MF_ADAPTER" 'reason:@"native-failed"' \
    'Douyin high-level completion errors lack a bounded negative ACK'
require "$MF_TRANSPORT" '@"avatarIsPlaceholder"' \
    'platform transport cannot distinguish placeholders from real avatars'
require "$MF_TRANSPORT" '@"avatarCacheReal"' \
    'platform transport does not preserve a retained real avatar cache'
require "$MF_TRANSPORT" 'existing.avatarVerified' \
    'legacy avatar bytes can still be promoted to verified cache by inequality alone'
require "$MF_TRANSPORT" '@"avatarVerified": @(avatarVerified)' \
    'platform App-native avatar provenance is not persisted with the stable record'
require "$MF_ADAPTER" 'MFQuickReplyAvatarImageHasVisualDetail' \
    'blank or near-uniform native images are not rejected before publication'
require "$MF_ADAPTER" 'qq-avatar-loader event=completed' \
    'QQ production ProAvatar loader does not update the stable platform session'
require "$MF_ADAPTER" 'startQQNativeAvatarLoadForSession:' \
    'QQ placeholder sessions do not enter the exact native provider'
require "$MF_ADAPTER" 'activeQQAvatarIdentities' \
    'QQ asynchronous avatar loads are not identity-single-flight'
require "$MF_ADAPTER" 'session.avatarURLsExhausted = NO;' \
    'QQ late-observed special-session provider cannot re-enter the native queue'
require "$MF_ADAPTER" 'MFObservedDouyinListCellAvatarContainerOffset =' \
    'Douyin exact chat-list avatar container contract is missing'
require "$MF_ADAPTER" '523838148' \
    'Douyin exact chat-list avatar container ABI is not pinned'
require "$MF_ADAPTER" 'source=app-native-exact-cell' \
    'Douyin no-candidate sessions do not use the exact App avatar container'
if grep -Fq 'loadRemainSessionsWithCompletion:' "$MF_ADAPTER" ||
   grep -Fq 'MFObservedDouyinLoadRemainingSessionsOffset' "$MF_ADAPTER" ||
   grep -Fq 'event=douyin-global-remaining-' "$MF_ADAPTER" ||
   grep -Fq 'continueFetchPullWithCompletion:' "$MF_ADAPTER" ||
   grep -Fq 'event=douyin-global-remote-page' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: disproved manager-owned partial inventory route remains active' >&2
    exit 1
fi
require "$MF_ADAPTER" 'MFObservedDouyinBaseDataControllerClass =' \
    'Douyin process-level base data-controller class is missing'
for base_contract in \
    'MFObservedDouyinBaseDataControllerSharedOffset = 523502468' \
    'MFObservedDouyinBaseCreateChildrenOffset = 523504180' \
    'MFObservedDouyinBaseSetupIMDataOffset = 523504856' \
    'MFObservedDouyinBaseHasMoreChatOffset = 523508256' \
    'MFObservedDouyinBaseLoadRemainingOffset = 523508328' \
    'MFObservedDouyinBaseChatArrayOffset = 523512756' \
    'MFObservedDouyinBaseChatDictionaryOffset = 523512828' \
    'MFObservedDouyinBaseFinishedFirstPageOffset = 523513008' \
    'MFObservedDouyinBaseChatDataControllerOffset = 523513056'; do
    require "$MF_ADAPTER" "$base_contract" \
        "Douyin process-level base data-controller ABI is missing: $base_contract"
done
require "$MF_ADAPTER" 'MFObservedDouyinRefactorDataControllerClass =' \
    'Douyin main refactor list data-controller class is missing'
for contract in \
    'MFObservedDouyinRefactorLoadOffset = 524492500' \
    'MFObservedDouyinRefactorHasMoreOffset = 524494032' \
    'MFObservedDouyinRefactorChatCountOffset = 524494160'; do
    require "$MF_ADAPTER" "$contract" \
        "Douyin refactor data-controller ABI is missing: $contract"
done
require "$MF_ADAPTER" 'MFObservedDouyinRefactorHasMoreRemoteOffset =' \
    'Douyin refactor remote-availability ABI is missing'
require "$MF_ADAPTER" '524494096;' \
    'Douyin refactor remote-availability offset is not pinned'
for pagination_guard in \
    'MFObservedDouyinBootstrapMaximumAttempts = 10' \
    'MFObservedDouyinFullInventoryMaximumPages = 16' \
    'MFObservedDouyinFullInventoryPageTimeout = 8.0' \
    'MFObservedDouyinFullInventoryTotalTimeout = 60.0'; do
    require "$MF_ADAPTER" "$pagination_guard" \
        "Douyin full inventory bound is missing: $pagination_guard"
done
if grep -Fq 'MFObservedDouyinBaseDiagnosticFallbackDelay' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: fixed 10-second Douyin diagnostic fallback remains active' >&2
    exit 1
fi
if grep -Eq '(^|[^0-9])161([^0-9]|$)' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: observed Douyin conversation count is hard-coded' >&2
    exit 1
fi
require "$MF_ADAPTER" 'event=douyin-full-inventory-load stage=preflight' \
    'Douyin full inventory preflight is not observable'
require "$MF_ADAPTER" 'event=douyin-full-inventory-load stage=page-completed' \
    'Douyin full inventory page result is not observable'
require "$MF_ADAPTER" 'event=douyin-full-inventory-load stage=terminal' \
    'Douyin full inventory terminal is not observable'
require "$MF_ADAPTER" 'void (^completion)(BOOL)' \
    'Douyin Base load completion ABI does not preserve App hasMore result'
require "$MF_ADAPTER" 'completionHasMore=%d progressed=%d' \
    'Douyin Base load completion result is not value-free observable'
require "$MF_ADAPTER" 'finish(@"no-progress", YES, hasMore)' \
    'Douyin Base pagination does not stop after a zero-progress completion'
require "$MF_ADAPTER" 'maximumPages=%lu' \
    'Douyin Base pagination does not report its page bound'
require "$MF_ADAPTER" 'oneInFlight=1 boundedPageLoop=1' \
    'Douyin Base pagination is not explicitly single-flight and bounded'
require "$MF_ADAPTER" 'createChildrenInvoked=0 setupInvoked=0 navigationInvoked=0 periodicTimer=0' \
    'Douyin full inventory load can construct, initialize, navigate, or poll'
require "$MF_ADAPTER" 'douyinFullInventoryLoadStarted' \
    'Douyin full inventory load is not process one-shot'
require "$MF_ADAPTER" 'event=douyin-full-inventory-commit ready=%d' \
    'Douyin full inventory has no atomic commit gate'
require "$MF_ADAPTER" 'eligibleCount == expectedConversationCount' \
    'Douyin full inventory does not require the Base-model projection to match global/refactor count'
require "$MF_ADAPTER" 'nativeOrderSource=base-array' \
    'Douyin homepage inventory does not preserve App-native Base array order'
require "$MF_ADAPTER" 'session.nativeAnchor = candidate[@"model"]' \
    'Douyin homepage records do not retain App-native route models'
require "$MF_ADAPTER" 'pageIndependent=1 atomic=1 storePublishRequested=%d' \
    'Douyin full inventory is not explicitly page-independent and atomic'
require "$MF_ADAPTER" 'publicationAtomic=1 currentPrefixPublished=%d finalPublicationDeferred=%d pageIndependent=1' \
    'Douyin bootstrap does not distinguish current-prefix from final publication'
require "$MF_ADAPTER" 'event=douyin-current-prefix-commit phase=current-prefix' \
    'Douyin does not publish the current-process first-page prefix'
require "$MF_ADAPTER" 'prefixPrunedMissingSessions=0' \
    'Douyin current-prefix publication can prune not-yet-loaded sessions'
require "$MF_ADAPTER" 'event=douyin-inventory-cleanup phase=final-full' \
    'Douyin final-full publication no longer owns stale-session cleanup'
require "$MF_ADAPTER" 'structureChanged || avatarChanged ||' \
    'Douyin native-list reorder does not republish the complete inventory'
require "$MF_ADAPTER" 'session.nativeOrder = (NSUInteger)indexPath.row;' \
    'Douyin visible native list cannot refresh the initial homepage order'
require "$MF_ADAPTER" 'event=douyin-visible-selection-reconciled' \
    'Douyin selected ring is not reconciled with the current visible surface'
require "$MF_ADAPTER" 'strongSelf.selectedIdentity = visibleIdentity;' \
    'Douyin selected ring cannot clear when the chat surface disappears'
require "$MF_ADAPTER" 'if (self.pendingActivationAck == nil &&' \
    'Douyin manual list selection is not separated from Dock activation accounting'
require "$MF_ADAPTER" '!self.douyinGlobalRouteInvocationInFlight' \
    'Douyin high-level Dock route can double-count a manual list selection'
require "$MF_ADAPTER" 'if (![self.selectedIdentity isEqualToString:identity] ||' \
    'Douyin conversation observation must compare the current selected identity'
require "$MF_ADAPTER" 'observedSession.unreadPublicationDirty)' \
    'Douyin selected conversation must also publish a newly observed read state'
# MFDouyinPublicationLifecycleTests executes the real observation/publish methods
# for unchanged selection and settled activation, proving no extra wire send.
if grep -Fq 'douyinResolveCurrentIndexForSession' "$MF_ADAPTER" ||
   grep -Fq 'event=douyin-list-route-admission' "$MF_ADAPTER" ||
   grep -Fq 'event=douyin-root-reset' "$MF_ADAPTER" ||
   grep -Fq 'route=list-selection' "$MF_ADAPTER" ||
   grep -Fq 'MFObservedOriginalDouyinSelect(listController' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: a second Douyin Dock route remains compiled' >&2
    exit 1
fi
if grep -F 'selectedCleared' "$MF_ADAPTER" | grep -Fq 'douyin'; then
    echo 'MFPlatform QuickReply production source test failed: Douyin blue ring is still cleared only by ChatList appearance' >&2
    exit 1
fi
if grep -Fq 'event=douyin-base-data-controller-diagnostic' "$MF_ADAPTER" ||
   grep -Fq 'event=douyin-base-load-diagnostic' "$MF_ADAPTER" ||
   grep -Fq 'event=douyin-base-pagination-diagnostic' "$MF_ADAPTER" ||
   grep -Fq 'diagnosticOnly=1' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: completed Douyin Base diagnostic remains active' >&2
    exit 1
fi
if grep -Fq 'event=douyin-list-data-controller-binding' "$MF_ADAPTER" ||
   grep -Fq 'event=douyin-list-data-controller-retention' "$MF_ADAPTER" ||
   grep -Fq '@"setChatListDataController:"' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: disproved Douyin ChatList property binding diagnostic remains active' >&2
    exit 1
fi
if grep -Fq 'valueForKey:' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: Douyin diagnostic may traverse an unknown wrapper with KVC' >&2
    exit 1
fi
require "$MF_ADAPTER" 'navigationInvoked=0 periodicTimer=0' \
    'Douyin full inventory load does not state its no-navigation and no-polling contract'
require "$MF_ADAPTER" 'MFObservedDouyinConversationUtilClass =' \
    'Douyin native Conversation-to-ChatModel converter class is missing'
require "$MF_ADAPTER" 'MFObservedDouyinConvertChatModelOffset = 521608152' \
    'Douyin native Conversation-to-ChatModel converter ABI is not pinned'
require "$MF_ADAPTER" '@"awe_convertToChatModel:"' \
    'Douyin global sessions cannot obtain an App-native route model'
require "$MF_ADAPTER" 'douyinRouteModelForSession:' \
    'Douyin high-level activation does not validate a converted route model'
require "$MF_ADAPTER" 'event=douyin-route-model-converted' \
    'Douyin route-model conversion is not value-free auditable'
if grep -Fq 'event=douyin-route-model-diagnostic' "$MF_ADAPTER" ||
   grep -Fq 'runDouyinRouteModelDiagnosticIfPossible' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: completed Douyin route-model diagnostic is still active' >&2
    exit 1
fi
require "$MF_ADAPTER" 'event=douyin-global-route-selected' \
    'Douyin Dock does not always enter the global route'
require "$MF_ADAPTER" 'MFObservedDouyinAvatarPlaceholderOffset = 521443972' \
    'Douyin App-native default avatar placeholder is not pinned'
require "$MF_ADAPTER" '@"defaultAvatarPlaceholder"' \
    'Douyin native avatar loader does not obtain the App placeholder'
require "$MF_ADAPTER" '[normalized isEqualToData:placeholderData]' \
    'Douyin staged placeholder can still be promoted as a real avatar'
if grep -Fq 'douyin-headless-pagination' "$MF_ADAPTER" ||
   grep -Fq 'runDouyinAvatarCompletionDiagnostic' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: superseded Douyin 93 diagnostic remains active' >&2
    exit 1
fi
require "$MF_ADAPTER" 'self.pendingAvatarData = MFObservedDouyinAvatarDataFromExactCell(cell);' \
    'manual Douyin list selection does not use the exact avatar container'
if grep -Fq 'MFObservedAvatarDataFromView(cell, @"douyin")' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: generic Douyin cell image scanning still precedes the native provider' >&2
    exit 1
fi
require "$MF_ADAPTER" 'observeQQCollectionSelection:collectionView' \
    'QQ manual-list avatar observation is no longer connected'
require "$MF_ADAPTER" 'observeDouyinSelectionWithController:controller' \
    'Douyin manual-list avatar/identity observer is no longer connected'
if grep -Fq '(void)platform;' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: avatar cell capture still ignores platform ownership' >&2
    exit 1
fi
PUBLISH_SOURCE=$(sed -n '/- (void)publishSessions/,/- (void)beginPendingActivation/p' \
    "$MF_ADAPTER")
if printf '%s\n' "$PUBLISH_SOURCE" | grep -Fq 'left.activationCount'; then
    echo 'MFPlatform QuickReply production source test failed: platform publication still sorts by activation count' >&2
    exit 1
fi
require "$MF_ADAPTER" 'event=activation-pending' \
    'activation still lacks an event-driven pending state'
require "$MF_ADAPTER" 'event=activation-deadline' \
    'event-driven activation lacks a bounded terminal deadline'
if grep -Fq '[navigation.viewControllers containsObject:listController]' \
        "$MF_ADAPTER" ||
   grep -Fq 'popToViewController:listController' "$MF_ADAPTER" ||
   grep -Fq 'object_getClass(root) == rootClass' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: invalid Douyin child-as-navigation-controller gate returned' >&2
    exit 1
fi
ACTIVATION_SOURCE=$(sed -n '/- (void)activateOpaqueHandle:/,/^@end$/p' \
    "$MF_ADAPTER")
if printf '%s\n' "$ACTIVATION_SOURCE" | \
        grep -Fq 'jumpToSpecifyRecentContactWithContact:'; then
    echo 'MFPlatform QuickReply production source test failed: obsolete QQ RecentContactService connector remains active' >&2
    exit 1
fi
if grep -Fq '(int64_t)(0.75 * NSEC_PER_SEC)' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: fixed one-shot settle timer returned' >&2
    exit 1
fi
require "$MF_ADAPTER" '@"loadSessions"' \
    'Douyin homepage has no one-shot App-native session load after 87 evidence'
if grep -Fq '@"forceDownloadAvatar' "$MF_ADAPTER"; then
    echo 'MFPlatform QuickReply production source test failed: diagnostic package may force QQ avatar downloads' >&2
    exit 1
fi
for obsolete in \
    MFObservedQQJumpOffset \
    MFObservedQQListOffset \
    MFObservedQQRecentPushOffset \
    MFObservedQQJumpHook \
    MFObservedQQListHook \
    MFObservedQQRecentPushHook \
    MFObservedQQServiceClass \
    MFObservedEmitQQListMetadata \
    MFObservedEmitDouyinModelMetadata \
    douyin-model-topology \
    douyin-conversation-topology; do
    if grep -Fq "$obsolete" "$MF_ADAPTER"; then
        echo "MFPlatform QuickReply production source test failed: obsolete QQ route returned: $obsolete" >&2
        exit 1
    fi
done
require "$MF_ADAPTER" 'matched=%d identityLogged=0' \
    'completion ACK does not log its value-free match result'

require "$MF_NOTIFICATION" 'platform-notification-identity event=resolved' \
    'QQ/Douyin notification resolver is not connected'
require "$MF_NOTIFICATION" 'event=challenge-registered platform=%@' \
    'QQ/WeChat notification must register a bounded object-graph challenge'
require "$MF_NOTIFICATION_LOOKUP" 'MFNotificationIdentityChallengeDiagnostic(' \
    'QQ/WeChat notification does not use the bounded value-free traversal'
require "$MF_NOTIFICATION" 'systemActionExecuted=0' \
    'notification path no longer declares the no-system-action contract'
if grep -Fq 'recordConversationDiagnosticNotificationThread' \
        "$MF_NOTIFICATION"; then
    echo 'MFPlatform QuickReply production source test failed: notification diagnostic path remains active' >&2
    exit 1
fi

# Function items (WeChat Scan and the rest of MFSmallWindowFunctionCatalog)
# remain a single typed URL dispatch, opened in a small window through the
# router's one-shot expectation. They must not carry a target-App
# version/build claim in their event metadata.
MF_WECHAT_SCAN_REGION=$(sed -n \
    '/- (void)commitFunctionIdentifier:/,/^}/p' "$MF_LAUNCHER")
for required in \
    'MFSmallWindowFunctionSpecForIdentifier(functionIdentifier)' \
    'expectFunctionOpenForTarget:spec.targetBundleIdentifier' \
    'launcher-function-committed' \
    'launcher-function-open-url-completed' \
    'accepted-does-not-prove-the-function-page-is-visible'
do
    if ! printf '%s\n' "$MF_WECHAT_SCAN_REGION" | grep -Fq -- "$required"; then
        echo "MFPlatform QuickReply production source test failed: WeChat Scan function lost required behavior: $required" >&2
        exit 1
    fi
done
if printf '%s\n' "$MF_WECHAT_SCAN_REGION" | \
        grep -Fq 'knownVerifiedVersion' ||
   printf '%s\n' "$MF_WECHAT_SCAN_REGION" | grep -Fq '8.0.75'; then
    echo 'MFPlatform QuickReply production source test failed: WeChat Scan event retains target-App version metadata' >&2
    exit 1
fi
scan_open_url_count=$(printf '%s\n' "$MF_WECHAT_SCAN_REGION" | \
    grep -Fc '[UIApplication.sharedApplication openURL:URL')
if [ "$scan_open_url_count" -ne 1 ]; then
    echo 'MFPlatform QuickReply production source test failed: WeChat Scan must retain exactly one original openURL dispatch' >&2
    exit 1
fi

echo 'MFPlatform QuickReply production source tests passed'
