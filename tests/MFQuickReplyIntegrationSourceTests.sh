#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TRANSPORT="$MF_PROJECT_DIR/QuickReply/MFQuickReplyTransport.m"
MF_TRANSPORT_HEADER="$MF_PROJECT_DIR/QuickReply/MFQuickReplyTransport.h"
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockCoordinator.m"
MF_PLATFORM_HEADER="$MF_PROJECT_DIR/QuickReply/MFQuickReplyPlatform.h"
MF_REGISTRY_HEADER="$MF_PROJECT_DIR/QuickReply/MFInProcessConversationRegistry.h"
MF_REGISTRY_SOURCE="$MF_PROJECT_DIR/QuickReply/MFInProcessConversationRegistry.m"
MF_AVATAR_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatAvatarProvider.h"
MF_AVATAR="$MF_PROJECT_DIR/QuickReply/MFWeChatAvatarProvider.m"
MF_NICKNAME_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatNicknameProvider.h"
MF_NICKNAME="$MF_PROJECT_DIR/QuickReply/MFWeChatNicknameProvider.m"
MF_CONNECTOR_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatExistingSurfaceConnector.h"
MF_CONNECTOR="$MF_PROJECT_DIR/QuickReply/MFWeChatExistingSurfaceConnector.m"
MF_ADAPTER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"
MF_PROBE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyProbe.m"
MF_WECHAT_LIVE_PRODUCER="$MF_PROJECT_DIR/QuickReply/MFWeChatLiveDisplayProducer.m"
MF_WECHAT_LIVE_BUILDER="$MF_PROJECT_DIR/QuickReply/MFWeChatLiveDisplayItemBuilder.m"
MF_WECHAT_SOURCE_ROUTER="$MF_PROJECT_DIR/QuickReply/MFWeChatSourceRelativeRouter.m"
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/MFWeChatSessionInventoryProbe.m"
MF_UNREAD="$MF_PROJECT_DIR/QuickReply/MFWeChatUnreadEventProbe.m"
MF_PASSIVE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.m"
MF_PLATFORM_CATALOG="$MF_PROJECT_DIR/QuickReply/MFPlatformObservedABIContracts.m"
MF_PLATFORM_DIAGNOSTIC="$MF_PROJECT_DIR/QuickReply/MFPlatformConversationABIDiagnosticProbe.m"
MF_SESSION_CONTEXT="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSessionContext.m"
MF_INTEGRATION_TEMP_DIR=$(mktemp -d /private/tmp/mf-quick-reply-integration-tests.XXXXXX)
trap 'rm -rf "$MF_INTEGRATION_TEMP_DIR"' EXIT HUP INT TERM
MF_SERVICE="$MF_INTEGRATION_TEMP_DIR/materialized-small-window-service.m"
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m" > "$MF_SERVICE"
MF_NOTIFICATION_CONTROLLER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationSmallWindowController.m"
MF_SPRINGBOARD_STORE="$MF_PROJECT_DIR/QuickReply/MFQuickReplySpringBoardStore.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_PROFILE="$MF_PROJECT_DIR/layout/Library/libSandy/MeiFlowQuickReply.plist"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFQuickReply integration source test failed: $1" >&2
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

count_active_calls_in_function() {
    file=$1
    signature=$2
    needle=$3
    translation_input=$(mktemp "$MF_INTEGRATION_TEMP_DIR/active-function-translation-input.XXXXXX")
    preprocessed_source=$(mktemp "$MF_INTEGRATION_TEMP_DIR/active-function-preprocessed.XXXXXX")
    active_count_file=$(mktemp "$MF_INTEGRATION_TEMP_DIR/active-function-count.XXXXXX")
    if ! materialize_direct_quoted_headers_and_source "$file" \
        > "$translation_input"
    then
        rm -f "$translation_input" "$preprocessed_source" \
            "$active_count_file"
        return 1
    fi
    if ! cc -E -P -x objective-c "$translation_input" \
        > "$preprocessed_source"
    then
        rm -f "$translation_input" "$preprocessed_source" \
            "$active_count_file"
        return 1
    fi
    if ! perl -0777 - "$preprocessed_source" "$signature" "$needle" \
        > "$active_count_file" <<'MF_ACTIVE_FUNCTION_PERL'
use strict;
use warnings;

my ($path, $signature, $needle) = @ARGV;
open my $handle, '<', $path or die "cannot read $path: $!\n";
local $/;
my $source = <$handle>;
close $handle;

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

my $mask = structural_mask($source);
my $function_start = index($mask, $signature);
die "active function signature is missing: $signature\n"
    if $function_start < 0;
my $body_open = index($mask, "{", $function_start);
my $body_close = balanced_close($mask, $body_open, "{", "}");
die "active function body is unbalanced: $signature\n"
    if $body_open < 0 || $body_close < 0;
my $function_mask = substr($mask, $function_start,
    $body_close - $function_start + 1);
my $count = () = $function_mask =~ /\b\Q$needle\E\s*\(/g;
print "$count\n";
MF_ACTIVE_FUNCTION_PERL
    then
        rm -f "$translation_input" "$preprocessed_source" \
            "$active_count_file"
        return 1
    fi
    active_count=$(cat "$active_count_file")
    rm -f "$translation_input" "$preprocessed_source" "$active_count_file"
    printf '%s\n' "$active_count"
}

assert_abi189_exact_counts() {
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
            if (depth == 0) exit
        }
    ' "$1" |
    cc -E -P -x objective-c - |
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
        /^static void MFInventoryEmitABI189Metadata\(void\) \{/ {
            inside = 1
            found = 1
        }
        inside {
            callLine = $0
            callNeedle = "MFInventoryEmitABI189Contract("
            while ((callPosition = index(callLine, callNeedle)) > 0) {
                contractCalls += 1
                callLine = substr(callLine,
                    callPosition + length(callNeedle))
            }
            if (/NSArray<NSString \*> \*classNames = @\[/) {
                inArray = 1
                next
            }
            if (inArray && /\];/) {
                inArray = 0
                arrayEnded = 1
            }
            if (inArray) {
                line = $0
                while (match(line, /@"[^"]+"/)) {
                    token = substr(line, RSTART + 2, RLENGTH - 3)
                    seen[token] += 1
                    classEntries += 1
                    line = substr(line, RSTART + RLENGTH)
                }
            }
            opens = $0
            closes = $0
            openCount = gsub(/\{/, "{", opens)
            closeCount = gsub(/\}/, "}", closes)
            depth += openCount - closeCount
            if (depth == 0) {
                inside = 0
                ended = 1
            }
        }
        END {
            if (!found || !ended || !arrayEnded || contractCalls != 18 ||
                classEntries != 7) exit 1
            for (token in expected) {
                if (seen[token] != 1) exit 1
            }
            for (token in seen) {
                if (!(token in expected)) exit 1
            }
        }
    ' || fail "candidate-189 must emit exactly 18 executable contracts and the exact seven class entries"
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

assert_sequence_five() {
    file=$1
    first=$2
    second=$3
    third=$4
    fourth=$5
    fifth=$6
    label=$7
    awk -v first="$first" -v second="$second" -v third="$third" \
        -v fourth="$fourth" -v fifth="$fifth" '
        stage == 0 && index($0, first) > 0 { stage = 1; next }
        stage == 1 && index($0, second) > 0 { stage = 2; next }
        stage == 2 && index($0, third) > 0 { stage = 3; next }
        stage == 3 && index($0, fourth) > 0 { stage = 4; next }
        stage == 4 && index($0, fifth) > 0 { stage = 5 }
        END { if (stage != 5) exit 1 }
    ' "$file" || fail "$label"
}

assert_exact_hello_server_schema() {
    file=$1
    awk '
        function add(key) {
            keyCount += 1
            seen[key] += 1
        }
        BEGIN {
            expected["protocolVersion"] = 1
            expected["operation"] = 1
            expected["bundleIdentifier"] = 1
            expected["processName"] = 1
            expected["processGeneration"] = 1
            expected["clientNonce"] = 1
        }
        /^static CFDataRef MFQuickReplyHandleHello\(/ {
            inFunction = 1
            foundFunction = 1
            next
        }
        inFunction && /^static CFDataRef MFQuickReplyHandleSnapshot\(/ {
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
            residue = $0
            gsub(/@"[^"]+"/, "", residue)
            gsub(/[[:space:],]/, "", residue)
            if (residue != "") {
                malformedArray = 1
            }
            next
        }
        inFunction && foundArrayEnd &&
            /MFQuickReplyDictionaryHasExactlyKeys\(request,[[:space:]]*keys\)/ {
            usesExactKeys = 1
        }
        END {
            if (!foundFunction || !foundFunctionEnd || !foundArrayStart ||
                !foundArrayEnd || !usesExactKeys || malformedArray ||
                keyCount != 6) {
                exit 1
            }
            for (key in expected) {
                if (seen[key] != 1) {
                    exit 1
                }
            }
            for (key in seen) {
                if (!(key in expected)) {
                    exit 1
                }
            }
        }
    ' "$file" || fail "server hello must use exactly the versionless six-key schema"
}

assert_exact_hello_client_schema() {
    file=$1
    awk '
        function add(key) {
            keyCount += 1
            seen[key] += 1
        }
        BEGIN {
            expected["protocolVersion"] = 1
            expected["operation"] = 1
            expected["bundleIdentifier"] = 1
            expected["processName"] = 1
            expected["processGeneration"] = 1
            expected["clientNonce"] = 1
        }
        /^static BOOL MFQuickReplyClientEnsureHandshake\(void\)/ {
            inFunction = 1
            foundFunction = 1
            next
        }
        inFunction && /^static void MFQuickReplyClientInvalidateHandshake\(void\)/ {
            foundFunctionEnd = 1
            exit
        }
        inFunction && !inDictionary &&
            /NSDictionary<NSString[[:space:]]*\*,[[:space:]]*id>[[:space:]]*\*request[[:space:]]*=[[:space:]]*@\{/ {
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
            residue = $0
            gsub(/@"[^"]+"[[:space:]]*:/, "", residue)
            gsub(/\?:/, "", residue)
            if (residue ~ /:/) {
                malformedDictionary = 1
            }
            next
        }
        inFunction && foundDictionaryEnd &&
            /MFQuickReplyClientSendRequest\(/ {
            sendsHello = 1
        }
        END {
            if (!foundFunction || !foundFunctionEnd ||
                !foundDictionaryStart || !foundDictionaryEnd ||
                !sendsHello || malformedDictionary || keyCount != 6) {
                exit 1
            }
            for (key in expected) {
                if (seen[key] != 1) {
                    exit 1
                }
            }
            for (key in seen) {
                if (!(key in expected)) {
                    exit 1
                }
            }
        }
    ' "$file" || fail "client hello must use exactly the matching versionless six-key schema"
}

assert_wechat_hello_uses_safe_request_strings() {
    file=$1
    awk '
        /^static CFDataRef MFQuickReplyHandleHello\(/ {
            inFunction = 1
            next
        }
        inFunction && /^static CFDataRef MFQuickReplyHandleSnapshot\(/ {
            exit
        }
        inFunction {
            source = source $0 "\n"
        }
        END {
            bundleSafe = match(source,
                /MFQuickReplyIsBoundedText\([[:space:]]*request\[@"bundleIdentifier"\], NO, 256, 512[[:space:]]*\)/)
            processSafe = match(source,
                /MFQuickReplyIsBoundedText\([[:space:]]*request\[@"processName"\], NO, 256, 512[[:space:]]*\)/)
            bundleTrusted = match(source,
                /!\[MFQuickReplyPlatformBundleIdentifier\([[:space:]]*MFQuickReplyPlatformWeChat[[:space:]]*\) isEqualToString:request\[@"bundleIdentifier"\]\]/)
            processTrusted = match(source,
                /!\[MFQuickReplyPlatformProcessName\([[:space:]]*MFQuickReplyPlatformWeChat[[:space:]]*\) isEqualToString:request\[@"processName"\]\]/)
            bundleUnsafe = match(source,
                /!\[request\[@"bundleIdentifier"\][[:space:]]*isEqualToString:/)
            processUnsafe = match(source,
                /!\[request\[@"processName"\][[:space:]]*isEqualToString:/)
            if (!bundleSafe || !processSafe || !bundleTrusted ||
                !processTrusted || bundleSafe > bundleTrusted ||
                processSafe > processTrusted || bundleUnsafe || processUnsafe) {
                exit 1
            }
        }
    ' "$file" || fail "WeChat hello must bound request strings and compare from trusted canonical receivers"
}

for file in "$MF_TRANSPORT" "$MF_TRANSPORT_HEADER" \
            "$MF_COORDINATOR" "$MF_AVATAR" \
            "$MF_CONNECTOR" "$MF_ADAPTER" "$MF_PROBE" "$MF_INVENTORY" "$MF_PASSIVE" \
            "$MF_SESSION_CONTEXT" "$MF_SERVICE" \
            "$MF_NOTIFICATION_CONTROLLER" "$MF_SPRINGBOARD_STORE" \
            "$MF_TWEAK" \
            "$MF_PROFILE" "$MF_MAKEFILE"
do
    [ -f "$file" ] || fail "required production file is missing: $file"
done

# Transport is a dedicated, versioned, strictly-shaped channel. Snapshot
# values are only opaque handles, bounded avatar bytes, counters and selection.
contains "$MF_TRANSPORT" 'CFSTR("com.xcode.meiflow.quickreply.ipc")' \
    "QuickReply must own a dedicated CFMessagePort"
contains "$MF_PROFILE" '<string>com.tencent.xin</string>' \
    "sandbox extension must be limited to the WeChat signing identifier"
excludes "$MF_PROFILE" '<string>com.tencent.mqq</string>' \
    "WeChat sandbox extension must not grant QQ access"
excludes "$MF_PROFILE" '<string>com.ss.iphone.ugc.Aweme</string>' \
    "WeChat sandbox extension must not grant Douyin access"
excludes "$MF_PROFILE" '<string>WeChat</string>' \
    "sandbox extension must not confuse the process name with the signing identifier"
contains "$MF_PROFILE" '<string>com.xcode.meiflow.quickreply.ipc</string>' \
    "sandbox extension must expose only the QuickReply port"
excludes "$MF_TRANSPORT" 'handleSpringBoardMessageID:messageID' \
    "WeChat callback must not forward platform messages"
contains "$MF_TRANSPORT" 'MFQuickReplyProtocolVersion = 1' \
    "transport protocol must remain explicitly versioned"
excludes "$MF_TRANSPORT" 'MFQuickReplyWeChatVersion' \
    "production transport must not pin the WeChat App version"
excludes "$MF_TRANSPORT" 'MFQuickReplyWeChatBuild' \
    "production transport must not pin the WeChat App build"
excludes "$MF_TRANSPORT" 'CFBundleShortVersionString' \
    "production transport must not read the WeChat App version"
excludes "$MF_TRANSPORT" 'CFBundleVersion' \
    "production transport must not read the WeChat App build"
excludes "$MF_TRANSPORT" '@"bundleVersion"' \
    "hello must not transmit the App version"
excludes "$MF_TRANSPORT" '@"bundleBuild"' \
    "hello must not transmit the App build"
contains "$MF_TRANSPORT" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "client startup must use centralized process identity"
contains "$MF_TRANSPORT" 'MFQuickReplySessionCountSafetyLimit' \
    "transport item validation must not retain the old 32-session cap"
contains "$MF_TRANSPORT" 'MFQuickReplyAggregateAvatarByteLimit' \
    "complete-session transport must retain an aggregate avatar byte ceiling"
contains "$MF_TRANSPORT" '@"persistedInventoryComplete": @YES' \
    "complete persisted inventories must be distinguishable from hello reset"
contains "$MF_TRANSPORT" 'mappings.count == normalized.count' \
    "nonempty complete inventory rebind must map every submitted record"
contains "$MF_TRANSPORT" \
    'static NSDictionary<NSString *, id> *MFQuickReplyClientSendRequestWithLimits(' \
    "transport must distinguish request and reply wire limits"
contains "$MF_TRANSPORT" \
    'MFQuickReplyDecodePropertyList(' \
    "transport replies must remain property-list decoded"
contains "$MF_TRANSPORT" \
    'maximumReplyBytes' \
    "transport reply decoding must use the operation-specific limit"
count_exactly "$MF_TRANSPORT" \
    'MFQuickReplyClientSendRequestWithLimits(' 4 \
    "only the helper, default wrapper and two rebind paths may use explicit reply limits"
count_exactly "$MF_TRANSPORT" \
    'MFQuickReplyMaximumWireBytes,' 2 \
    "only rebind request and retry may pair the large request and reply limits"
contains "$MF_TRANSPORT" \
    'static CFDataRef MFQuickReplyCreateReplyWithLimit(' \
    "server replies must distinguish control and operation-specific limits"
count_exactly "$MF_TRANSPORT" \
    'MFQuickReplyCreateReplyWithLimit(' 3 \
    "only the helper, control wrapper and successful rebind response may set reply limits"
assert_sequence_five "$MF_TRANSPORT" \
    'event=rebind-accepted requested=%lu mapped=%lu persisted=%lu' \
    'return MFQuickReplyCreateReplyWithLimit(' \
    'MFQuickReplyAuthenticatedResponse(@"ok", @{' \
    '@"mappings": [mappings copy]' \
    'MFQuickReplyMaximumWireBytes' \
    "successful rebind mappings must use the authenticated large reply limit"
contains "$MF_TRANSPORT" '[(NSArray *)candidate count] == 0' \
    "empty rebind must fail closed before it can erase the persisted inventory"
assert_sequence_five "$MF_TRANSPORT" \
    'MFQuickReplyDictionaryHasExactlyKeys(item, @[' \
    '@"opaqueHandle", @"avatarData", @"activationCount",' \
    '@"firstObservedSequence", @"selected"' \
    '[handles containsObject:handle]' \
    'selectedCount > 1' \
    "snapshot validation must enforce its exact five-field, deduplicated, single-selected schema"
contains "$MF_TRANSPORT" \
    'avatarData.length > MFQuickReplyMaximumAvatarBytes' \
    "each avatar payload must be bounded"
contains "$MF_TRANSPORT" \
    'MFQuickReplyMaximumSnapshotAvatarBytes - totalAvatarBytes' \
    "aggregate avatar bytes must be bounded before addition"
contains "$MF_TRANSPORT" 'rebindComplete' \
    "snapshot protocol must carry an explicit rebind completion marker"
assert_sequence_five "$MF_TRANSPORT" \
    'id rebindComplete = request[@"rebindComplete"];' \
    'BOOL rebindCompleteValid =' \
    'MFQuickReplyIsBoolean(rebindComplete)' \
    'acceptedSnapshot = @{' \
    '@"rebindComplete": rebindComplete' \
    "server must validate and copy the rebind completion marker"
assert_sequence_five "$MF_TRANSPORT" \
    'acceptedSnapshot = @{' \
    '@"rebindComplete": rebindComplete' \
    '@"items": serverItems' \
    'MFQuickReplyServerLatestRevision = revision;' \
    'MFQuickReplyServerLatestSnapshot = acceptedSnapshot;' \
    "server must retain the validated marker in the accepted snapshot"
assert_sequence_five "$MF_TRANSPORT" \
    'MFQuickReplyDictionaryHasExactlyKeys(record, @[' \
    '@"clientRecordID", @"internalUsername", @"nickname",' \
    '@"avatarData", @"activationCount"' \
    'MFQuickReplyServerValidateAuthenticatedEnvelope(' \
    '@"rebind"' \
    "identity values must exist only in the exact authenticated rebind schema"
contains "$MF_TRANSPORT" \
    '@"hasUnread",' \
    "authenticated rebind records must carry value-only unread state"
contains "$MF_TRANSPORT" \
    '@"unreadStateKnown"' \
    "authenticated rebind must distinguish unread false from unknown"
for forbidden in displayName userName messageContent messageText \
                 m_nsUsrName databasePath publicAlias wechatAlias
do
    excludes "$MF_TRANSPORT" "$forbidden" \
        "transport must not contain public-alias or message field: $forbidden"
done

# Hello binds the exact same six-key bundle/process schema on both sides,
# before generation/client nonce create the server nonce. Every later operation
# must match all three session values.
assert_exact_hello_server_schema "$MF_TRANSPORT"
assert_exact_hello_client_schema "$MF_TRANSPORT"
assert_wechat_hello_uses_safe_request_strings "$MF_TRANSPORT"
assert_sequence "$MF_TRANSPORT" \
    'MFQuickReplyServerAuthenticationMatches(' \
    'request[@"processGeneration"]' \
    'request[@"clientNonce"]' \
    'request[@"serverNonce"]' \
    "all authenticated operations must match generation and both nonces"
assert_sequence_five "$MF_TRANSPORT" \
    'MFQuickReplyServerPendingRequestIdentifier.length > 0' \
    'if (!found || selected)' \
    'MFQuickReplyServerPendingRequestIdentifier = requestIdentifier;' \
    'MFQuickReplyServerPendingExpiration = expiration;' \
    'MFQuickReplyServerPendingCompletion = [completion copy];' \
    "SpringBoard activation must be single-flight, present in snapshot and not already selected"
contains "$MF_TRANSPORT" \
    'timeToLive < MFQuickReplyMinimumActivationTTL' \
    "activation TTL must reject values below the supported range"
contains "$MF_TRANSPORT" \
    'timeToLive > MFQuickReplyMaximumActivationTTL' \
    "activation TTL must reject values above the supported range"
assert_sequence_five "$MF_TRANSPORT" \
    'NSObject *acknowledgementLock = [NSObject new];' \
    '__block BOOL acknowledgementConsumed = NO;' \
    'if (acknowledgementConsumed)' \
    'acknowledgementConsumed = YES;' \
    'MFQuickReplyClientTerminalRequestIdentifier =' \
    "client acknowledgement must be consumed at most once"
assert_sequence_five "$MF_TRANSPORT" \
    'BOOL duplicateTerminalAcknowledgement = NO;' \
    'MFQuickReplyServerTerminalRequestIdentifier' \
    'success == MFQuickReplyServerTerminalSuccess' \
    'MFQuickReplyServerTerminalReasonCode' \
    'if (duplicateTerminalAcknowledgement)' \
    "server must recognize only an exact cached terminal ACK replay"
assert_sequence_five "$MF_TRANSPORT" \
    'NSDate *terminalExpiration =' \
    'dateByAddingTimeInterval:1.0' \
    'MFQuickReplyServerTerminalRequestIdentifier =' \
    'MFQuickReplyServerPendingCompletion = nil;' \
    'MFQuickReplyDeliverServerCompletion(' \
    "the first ACK must cache terminal identity before consuming completion"
assert_sequence_five "$MF_TRANSPORT" \
    'static void MFQuickReplyClientAttemptTerminalAcknowledgement(' \
    'MFQuickReplyClientSendAcknowledgement(requestIdentifier,' \
    'MFQuickReplyClientActiveRequestIdentifier = nil;' \
    'if (attempt >= 3)' \
    'NSTimeInterval delay = attempt == 1 ? 0.20 : 0.60;' \
    "client must clear active only after accepted ACK and retry at most three times"
assert_sequence_five "$MF_TRANSPORT" \
    'BOOL terminalReplay = NO;' \
    'MFQuickReplyClientTerminalRequestIdentifier' \
    'if (terminalReplay)' \
    'MFQuickReplyClientAttemptTerminalAcknowledgement(requestIdentifier, 1);' \
    'return;' \
    "a duplicate fetch must replay the cached ACK without re-entering the native handler"
count_exactly "$MF_TRANSPORT" 'handler(opaqueHandle,' 1 \
    "one fetched request may enter the native handler at only one call site"
assert_sequence_five "$MF_TRANSPORT" \
    'MFQuickReplyClientTerminalRequestIdentifier =' \
    'MFQuickReplyClientTerminalSuccess = success;' \
    'MFQuickReplyClientTerminalReasonCode =' \
    'MFQuickReplyClientTerminalExpiration = expiresAt;' \
    'MFQuickReplyClientAttemptTerminalAcknowledgement(' \
    "native completion must cache terminal ACK state before the first send"

# New-message indication has two bounded authoritative sources: current native
# inventory state and a unique WeChat bulletin identity match. Bulletin
# observation cannot execute the notification action, change ordering, or
# expose identity/content. A successful exact activation clears by opaque
# handle; repeated stale selected snapshots cannot clear a notification mark.
assert_sequence "$MF_TWEAK" \
    '- (void)publishBulletin:' \
    '%orig;' \
    'observePublishedBulletin:bulletin' \
    'MFLogBulletin(bulletin, destinations);' \
    "notification observation must remain after the original publish call"
contains "$MF_NOTIFICATION_CONTROLLER" \
    'MFWeChatNotificationIdentityDiagnostic(' \
    "bulletin unread must reuse the bounded exact-identity probe"
contains "$MF_NOTIFICATION_CONTROLLER" \
    'setSpringBoardUnreadState:YES' \
    "a uniquely matched WeChat bulletin must mark its opaque session unread"
contains "$MF_NOTIFICATION_CONTROLLER" \
    'systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 nicknameLogged=0 bodyLogged=0' \
    "bulletin unread observation must remain action-free and content-free"
contains "$MF_SPRINGBOARD_STORE" \
    'BOOL hasUnread = unreadStateKnown ?' \
    "authoritative native unread must replace persisted state"
contains "$MF_SPRINGBOARD_STORE" \
    '[value[@"hasUnread"] boolValue] : existing.hasUnread;' \
    "unknown native unread must preserve a notification fast-path mark"
contains "$MF_TRANSPORT" \
    'selectedHandleChanged = selectedHandle.length > 0 &&' \
    "only a genuine selected-session transition may clear unread from snapshots"
contains "$MF_TRANSPORT" \
    'setSpringBoardUnreadState:NO' \
    "a successful exact session activation must clear unread by opaque handle"
contains "$MF_TRANSPORT" \
    'MFQuickReplySnapshotItemsOverlayingStoredUnread' \
    "server-owned unread state must overlay untrusted client snapshots"
assert_sequence "$MF_TRANSPORT" \
    'BOOL hasUnread = record != nil && record.hasUnread;' \
    'value[@"hasUnread"] = @(hasUnread);' \
    '[values addObject:[value copy]];' \
    'return [values copy];' \
    "unread overlay must box an explicit BOOL so Coordinator receives CFBoolean"
excludes "$MF_TRANSPORT" \
    'value[@"hasUnread"] = @(record != nil && record.hasUnread);' \
    "C logical-int results must never be boxed directly into authenticated snapshots"
contains "$MF_TRANSPORT" \
    'MFQuickReplyNormalizedUnreadStateChanges' \
    "foreground unread deltas must use a dedicated strict value schema"
assert_sequence_five "$MF_TRANSPORT" \
    '@"opaqueHandle", @"hasUnread"' \
    '!MFQuickReplyIsUUIDString(handle)' \
    '[handles containsObject:handle]' \
    '!MFQuickReplyIsBoolean(unreadValue)' \
    '@"hasUnread": @(hasUnread)' \
    "unread deltas must contain unique UUID handles and exact CFBooleans"
assert_sequence_five "$MF_TRANSPORT" \
    'MFQuickReplyHandleUnreadStateUpdate(' \
    '@"unread-update"' \
    '[current[@"rebindComplete"] boolValue]' \
    '[currentHandles containsObject:handle]' \
    'setUnreadStatesByOpaqueHandle:unreadStates' \
    "SpringBoard must authenticate and fully validate unread deltas"
assert_sequence "$MF_TRANSPORT" \
    'MFQuickReplySnapshotItemsOverlayingStoredUnread(items, store)' \
    'MFQuickReplyServerLatestSnapshot = updatedSnapshot;' \
    'MFQuickReplyPostSnapshot(updatedSnapshot);' \
    'event=accepted requested=%lu snapshotRepublished=1' \
    "an accepted unread batch must republish one overlaid snapshot"
contains "$MF_TRANSPORT_HEADER" \
    'publishClientUnreadStateChanges:' \
    "the exact WeChat client must expose the handle-only unread delta API"
contains "$MF_ADAPTER" \
    'MFWeChatUnreadEventDebounceInterval = 0.18' \
    "foreground unread refresh must debounce verified WeChat events"
assert_sequence_five "$MF_ADAPTER" \
    'self.unreadRefreshGeneration != generation' \
    'UIApplicationStateActive' \
    'MFWeChatAdapterUnreadManagerContract(sessionManager)' \
    'getUnreadCountInSession:' \
    '((MFWeChatUnreadCountIMP)(void *)objc_msgSend)' \
    "unread reads must run only after an active current-generation event and proven manager"
assert_sequence_five "$MF_ADAPTER" \
    'NSNumber *previous = self.unreadStateByKey[key];' \
    'previous.boolValue == current.boolValue' \
    '@"opaqueHandle": handle' \
    '@"hasUnread": @(hasUnread)' \
    'publishClientUnreadStateChanges:changes' \
    "the client must transmit only changed handle and boolean pairs"
assert_sequence "$MF_ADAPTER" \
    'self.unreadUpdateInFlight = YES;' \
    'completion:^(BOOL accepted)' \
    'strongSelf.unreadUpdateInFlight = NO;' \
    'if (accepted)' \
    "only one unread delta may be in flight and only ACKed values advance the baseline"
contains "$MF_ADAPTER" \
    'identityLogged=0 unreadCountsLogged=0 contentCaptured=0' \
    "foreground unread diagnostics must not expose identity, counts or content"

# Coordinator is platform-neutral value/UI glue: weak Presenter, no native
# contact object, no names, bounded avatar decode, and ACK-driven selection.
contains "$MF_COORDINATOR" \
    '@property (nonatomic, weak, nullable) id<MFQuickSessionDockHosting> presenter;' \
    "Coordinator must not retain the Presenter"
excludes "$MF_COORDINATOR" \
    'SmallWindow/Presentation/MFSmallWindowShellPresenter.h' \
    "QuickReply coordinator must depend on its host protocol, not SmallWindow"
assert_sequence "$MF_COORDINATOR" \
    'handle.length == 0 || handle.length > 128' \
    'avatarData == nil || (!liveDisplayChannel && avatarData.length == 0)' \
    'avatarData.length > MFQuickReplyAvatarByteLimit' \
    '[seen containsObject:handle]' \
    "Coordinator must reject missing, oversized or duplicate values"
assert_sequence "$MF_COORDINATOR" \
    'if (liveDisplayChannel && avatarData.length == 0)' \
    'metadataOnlyCount += 1;' \
    'UIImage *image = [UIImage imageWithData:avatarData scale:1.0];' \
    'image == nil || image.CGImage == NULL' \
    "only explicit empty live assets bypass image decoding; nonempty corrupt images fail"
assert_sequence "$MF_COORDINATOR" \
    'BOOL generationChanged =' \
    'self.processGeneration = generation;' \
    'BOOL hasCompletedObservationSnapshot = incomingRevision > 0 &&' \
    'accepted.count + metadataOnlyCount == incomingItems.count &&' \
    "a new client generation must reach a fully decoded live snapshot"
contains "$MF_COORDINATOR" \
    '(liveDisplayChannel || incomingItems.count > 0) &&' \
    "legacy projection must remain nonempty while live display accepts an authoritative clear"
assert_sequence "$MF_COORDINATOR" \
    'BOOL hasCompletedObservationSnapshot = incomingRevision > 0 &&' \
    '(liveDisplayChannel || incomingItems.count > 0) &&' \
    'self.rawItems = [accepted copy];' \
    'self.rebindingGeneration = NO;' \
    "only a fully decoded authoritative snapshot may replace Dock visuals"
assert_sequence_five "$MF_COORDINATOR" \
    '} else {' \
    'self.rawItems = @[];' \
    'self.rebindingGeneration = YES;' \
    'self.pendingHandle = nil;' \
    'self.pendingRequestIdentifier = nil;' \
    "incomplete and persisted snapshots must expose an empty noninteractive Dock"
excludes "$MF_COORDINATOR" 'shouldApplyPersistedVisuals' \
    "SpringBoard Store values must never impersonate a current-process Dock projection"
assert_sequence_five "$MF_COORDINATOR" \
    'NSString *remoteSelected = hasCompletedObservationSnapshot' \
    'MFQuickSessionDockShouldApplyConfirmedPendingSelection(' \
    'self.latestRemoteSelectedHandle = remoteSelected;' \
    'self.pendingHandle.length == 0 || confirmedPendingSelection' \
    'self.selectedHandle = remoteSelected;' \
    "only an exact authoritative pending target may bypass the ACK selection gate"
assert_sequence_five "$MF_COORDINATOR" \
    'self.pendingHandle.length > 0 ||' \
    '[handle isEqualToString:self.selectedHandle]' \
    'self.pendingHandle = handle;' \
    'enqueueActivationForBundleIdentifier:self.bundleIdentifier' \
    'timeToLive:MFQuickSessionActivationTimeToLive' \
    "current selection and a pending request must no-op before one bounded command"
assert_sequence_five "$MF_COORDINATOR" \
    '![strongSelf.pendingRequestIdentifier' \
    'isEqualToString:completedRequestID]' \
    'strongSelf.pendingHandle = nil;' \
    'MFQuickSessionDockSelectionAfterCompletion(' \
    'strongSelf.remoteSelectionObservedWhilePending = NO;' \
    "only the exact completed request may reconcile the selected ring"
assert_sequence_five "$MF_COORDINATOR" \
    'MFQuickSessionDockSelectionAfterCompletion(' \
    'acknowledged,' \
    'success,' \
    'strongSelf.latestRemoteSelectedHandle,' \
    '[strongSelf publishPresentationAnimated:YES];' \
    "completion must prefer an authoritative live selection observed while pending"
for forbidden in CContact MMMsgLogicManager displayName userName username \
                 messageContent messageText
do
    excludes "$MF_COORDINATOR" "$forbidden" \
        "shared Coordinator must not contain platform-private or text field: $forbidden"
done
assert_sequence_five "$MF_COORDINATOR" \
    '- (void)detachPresenterIfCurrent:' \
    'self.presenter != presenter' \
    'presenter.quickSessionSelectionRequestHandler = nil;' \
    'presenter.quickSessionPinRequestHandler = nil;' \
    'self.presenter = nil;' \
    "detach must clear handlers only for the currently owned Presenter"

# Avatar provider is the only avatar getter path and fails closed on exact
# process identity, direct owner, ABI, image and offset before its sole typed
# invocation.
contains "$MF_AVATAR" '#import "MFQuickReplyPlatform.h"' \
    "avatar provider must import centralized platform identity"
contains "$MF_AVATAR" \
    'MFWeChatAvatarContactClassName = @"CContact"' \
    "avatar receiver class must remain exact"
contains "$MF_AVATAR" \
    'MFWeChatAvatarBaseContactClassName = @"CBaseContact"' \
    "avatar direct-method owner class must remain exact"
assert_sequence "$MF_AVATAR" \
    'MFQuickReplyCurrentProcessMatchesPlatform(' \
    'Class contactClass = NSClassFromString(MFWeChatAvatarContactClassName);' \
    'Class baseClass = NSClassFromString(MFWeChatAvatarBaseContactClassName);' \
    'MFWeChatAvatarUniqueDirectMethod(baseClass, selector)' \
    "avatar getter must gate exact process identity and class ownership"
for obsolete in MFWeChatAvatarBundleIdentifier MFWeChatAvatarVersion \
                MFWeChatAvatarBuild CFBundleShortVersionString \
                CFBundleVersion 8.0.75; do
    excludes "$MF_AVATAR" "$obsolete" \
        "avatar provider must not retain version admission token $obsolete"
done
contains "$MF_AVATAR" \
    'MFWeChatAvatarSelectorName = @"getContactHeadImage"' \
    "avatar provider must use only the inspected avatar getter"
contains "$MF_AVATAR" 'MFWeChatAvatarExpectedTypes = "@16@0:8"' \
    "avatar getter ABI must remain exact"
contains "$MF_AVATAR" \
    'MFWeChatAvatarExpectedImageOffset = 0x00cacfd0' \
    "avatar getter IMP must retain the inspected image offset"
count_exactly "$MF_AVATAR" \
    '((MFWeChatAvatarGetterIMP)(void *)dispatchImplementation)' 1 \
    "avatar provider must have one typed private call site"
assert_sequence_five "$MF_AVATAR" \
    'implementationReason != MFWeChatAvatarProviderReasonNone' \
    'result.contractMatched = YES;' \
    'result.privateInvocationPerformed = YES;' \
    '((MFWeChatAvatarGetterIMP)(void *)dispatchImplementation)' \
    '[value isKindOfClass:UIImage.class]' \
    "the sole private call must follow the full contract and return UIImage"
contains "$MF_AVATAR" 'MFWeChatAvatarEncodedSide = 96.0' \
    "avatar bytes must be normalized to a bounded square"
contains "$MF_AVATAR" 'MFQuickReplyAvatarByteLimit' \
    "avatar payload must remain capped at the shared 32 KiB limit"
contains "$MF_NICKNAME" '#import "MFQuickReplyPlatform.h"' \
    "nickname provider must import centralized platform identity"
contains "$MF_NICKNAME" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "nickname provider must use centralized platform process identity"
for obsolete in MFWeChatNicknameBundleIdentifier MFWeChatNicknameVersion \
                MFWeChatNicknameBuild CFBundleShortVersionString \
                CFBundleVersion 8.0.75; do
    excludes "$MF_NICKNAME" "$obsolete" \
        "nickname provider must not retain version admission token $obsolete"
done
for obsolete in MFQRConnectorBundleIdentifier MFQRConnectorVersion \
                MFQRConnectorBuild 8.0.75; do
    excludes "$MF_CONNECTOR" "$obsolete" \
        "surface connector must not retain version admission token $obsolete"
done
for obsolete in MFWeChatExpectedVersion MFWeChatExpectedBuild \
                8.0.75 version-pinned; do
    excludes "$MF_ADAPTER" "$obsolete" \
        "conversation adapter must not retain version admission token $obsolete"
done
for source in "$MF_CONNECTOR" "$MF_ADAPTER"; do
    contains "$source" '#import "MFQuickReplyPlatform.h"' \
        "compiled WeChat component must import centralized platform identity"
    contains "$source" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
        "compiled WeChat component must use centralized platform process identity"
    excludes "$source" 'CFBundleShortVersionString' \
        "compiled WeChat component must not read App version"
    excludes "$source" 'CFBundleVersion' \
        "compiled WeChat component must not read App build"
done
for header in "$MF_PLATFORM_HEADER" "$MF_REGISTRY_HEADER" \
              "$MF_AVATAR_HEADER" "$MF_NICKNAME_HEADER" \
              "$MF_CONNECTOR_HEADER"; do
    excludes "$header" '8.0.75' \
        "compiled header must not retain a hard-coded App version"
    excludes "$header" 'version-pinned' \
        "compiled header must not direct future App-version admission"
    excludes "$header" 'Version-pinned' \
        "compiled header must not direct future App-version admission"
done
excludes "$MF_NICKNAME_HEADER" 'Exact CBaseContact value getter proven on WeChat' \
    "nickname header must describe the capability contract, not an App build"
excludes "$MF_CONNECTOR_HEADER" 'exact-build' \
    "connector header must describe identity matching as a capability contract"
excludes "$MF_REGISTRY_SOURCE" 'version-pinned' \
    "registry restore path must not direct future App-version admission"
for forbidden in m_nsUsrName m_nsNickName displayName userName valueForKey \
                 object_getIvar sqlite WCDB FMDatabase messageText m_nsContent
do
    excludes "$MF_AVATAR" "$forbidden" \
        "avatar provider must not read identity, database or messages: $forbidden"
done

# Existing-surface activation keeps the proven list short call and reuses that
# exact proxy route only after an evidence-backed, animation-suppressed root
# reset for chat-to-chat replacement.
contains "$MF_CONNECTOR" 'MFQRConnectorShortTypes = "v44@0:8@16@24B32@36"' \
    "connector short selector ABI must remain exact"
contains "$MF_CONNECTOR" \
    '"v56@0:8@16@24B32@36B44@48"' \
    "connector full selector ABI must remain exact verification evidence"
contains "$MF_CONNECTOR" 'MFQRConnectorShortOffset = 0x3d68c58' \
    "connector short IMP offset must remain pinned"
contains "$MF_CONNECTOR" 'MFQRConnectorSixOffset = 0x3d69744' \
    "connector full IMP offset must remain pinned"
count_exactly "$MF_CONNECTOR" '((MFQRConnectorShortIMP)(void *)' 3 \
    "direct list, proxy list and chat replacement must have bounded short calls"
count_exactly "$MF_CONNECTOR" \
    '((MFQRConnectorShortIMP)(void *)objc_msgSend)(' 2 \
    "list and chat replacement may each enter the proven proxy once"
count_exactly "$MF_CONNECTOR" \
    '((MFQRConnectorShortIMP)(void *)shortImplementation)(' 1 \
    "the existing direct list route must retain one short call"
assert_sequence_five "$MF_CONNECTOR" \
    'BOOL fullHookMatches =' \
    'isD1FullNavigationHookCurrentlyAdmitted' \
    'BOOL preflightAccepted = sourceMode != MFQRConnectorSourceModeInvalid &&' \
    'if (!preflightAccepted)' \
    'atomic_store_explicit(&MFQRConnectorInvocationInProgress,' \
    "full-hook and exact method evidence must gate the invocation"
contains "$MF_CONNECTOR" 'MFQRConnectorListStackCount = 1' \
    "list-to-chat activation must require the verified list stack depth"
contains "$MF_CONNECTOR" 'MFQRConnectorChatStackCount = 2' \
    "chat replacement must retain the verified chat stack depth"
contains "$MF_CONNECTOR" \
    'MFQRConnectorTopContactSelectorName = @"GetContact"' \
    "B-005 must pin the current chat contact getter"
contains "$MF_CONNECTOR" 'MFQRConnectorTopContactOffset = 0x30f4d8' \
    "B-005 getter IMP offset must remain pinned to 0.8.8-27 evidence"
contains "$MF_CONNECTOR" \
    '"v52@0:8@16@24B32@36@?44"' \
    "B-005 OpenMsgWindow ABI must remain exact"
contains "$MF_CONNECTOR" 'MFQRConnectorOpenOffset = 0x3d6a308' \
    "B-005 OpenMsgWindow IMP offset must remain pinned"
assert_sequence_five "$MF_CONNECTOR" \
    'if (sourceMode == MFQRConnectorSourceModeChatPush)' \
    'topContactContract = MFQRConnectorTopContactMethodMatches(' \
    'currentTopContactRead = YES;' \
    'currentTopContactMatches =' \
    'currentTopContactEquivalent = currentTopContactMatches ||' \
    'event=top-contact-contract' \
    "B-005 must verify the current chat by pointer or exact stable identity"
count_exactly "$MF_CONNECTOR" \
    '((MFQRConnectorTopContactIMP)(void *)' 2 \
    "B-005 may read only the current and settled exact chat contact"
assert_sequence_five "$MF_CONNECTOR" \
    'BOOL settledTopContactContract = sourceMode ==' \
    'settledTopContactRead = YES;' \
    'settledTopContactMatches = settledContact == weakTarget;' \
    'settledTopContactEquivalent = settledTopContactMatches ||' \
    'BOOL modePostcondition = sourceMode ==' \
    'settledTopContactEquivalent && !settledTopContactException' \
    "B-005 success must require pointer or exact stable target identity"
assert_sequence_five "$MF_CONNECTOR" \
    'BOOL listPushMatches = commonIdentityMatches &&' \
    '(directManagerIdentity || proxyManagerIdentity) &&' \
    'MFQRConnectorSourceModeListPush :' \
    'if (!preflightAccepted)' \
    'if (managerRoute == MFQRConnectorManagerRouteProxy)' \
    "list mode must prove the real list root/top before choosing a manager route"
assert_sequence_five "$MF_CONNECTOR" \
    'BOOL proxyListRouteContract = sourceMode ==' \
    'MFQRConnectorSourceModeListPush && managerRoute ==' \
    'proxyShortSignatureMatches && proxyFullSignatureMatches;' \
    'if (!preflightAccepted)' \
    '((MFQRConnectorShortIMP)(void *)objc_msgSend)(' \
    "only list mode with both proxy signatures may use normal forwarding"
contains "$MF_CONNECTOR" \
    'MFQRConnectorMethodSignatureOffset = 0x15910728' \
    "proxy signature lookup must remain pinned to the proven wrapper IMP"
assert_sequence_five "$MF_CONNECTOR" \
    'BOOL chatPushMatches = commonIdentityMatches &&' \
    'stackCount == MFQRConnectorChatStackCount && root != top &&' \
    'topIsChat && currentContact != nil &&' \
    'object_getClass(currentContact) == contactClass &&' \
    'currentContact != targetContact;' \
    "chat mode must require the existing chat surface and distinct native contacts"
assert_sequence "$MF_CONNECTOR" \
    'uint64_t beforeSequence = passiveProbe.latestFullNavigationSequence;' \
    'BOOL currentContactObserved = currentContact == nil ||' \
    'BOOL preflightAccepted = sourceMode != MFQRConnectorSourceModeInvalid &&' \
    'currentObservationAffectsAdmission=0' \
    "released historical passive contact pointers must remain diagnostic-only"
assert_sequence_five "$MF_CONNECTOR" \
    'uint64_t expectedSequence = beforeSequence + 1;' \
    'BOOL returnedTargetObserved =' \
    'isContact:targetContact' \
    'returnedTargetObserved' \
    'targetObserved' \
    "returned and settled boundaries must prove the requested target contact"
contains "$MF_CONNECTOR" \
    'rootResetAttempted=%d rootResetMatched=%d chatProxyCallAttempted=%d returned=%d threwException=%d beforeSequence=%llu expectedSequence=%llu returnedSequence=%llu sequenceMatched=%d targetObserved=%d' \
    "failed replacement diagnostics must distinguish reset, call and navigation observation"
contains "$MF_CONNECTOR" 'exceptionDetailsLogged=0 contentCaptured=0 identityLogged=0' \
    "failed replacement diagnostics must not log exception text, contact identity or content"
count_exactly "$MF_CONNECTOR" \
    '[navigation popToRootViewControllerAnimated:NO];' 1 \
    "chat replacement must perform one evidence-backed root reset"
count_exactly "$MF_CONNECTOR" '[UIView performWithoutAnimation:^{' 1 \
    "the root reset and target Push must share one suppressed-animation block"
assert_sequence_five "$MF_CONNECTOR" \
    'rootResetAttempted = YES;' \
    '[UIView performWithoutAnimation:^{' \
    '[navigation popToRootViewControllerAnimated:NO];' \
    'if (rootResetMatched)' \
    'listManagerProxy, shortSelector, targetContact,' \
    "chat replacement must reset to the proven list root before proxy Push"
count_exactly "$MF_CONNECTOR" \
    'manager, shortSelector, targetContact, navigation, YES, nil);' 2 \
    "both existing list manager routes must keep the short call"
excludes "$MF_CONNECTOR" '((MFQRConnectorOpenIMP)(void *)' \
    "the rejected OpenMsgWindow route must never be invoked"
assert_sequence_five "$MF_CONNECTOR" \
    'if (sourceMode == MFQRConnectorSourceModeChatPush)' \
    '[navigation popToRootViewControllerAnimated:NO];' \
    'listManagerProxy, shortSelector, targetContact,' \
    '} else if (managerRoute == MFQRConnectorManagerRouteProxy)' \
    'manager, shortSelector, targetContact, navigation, YES, nil);' \
    "chat replacement must remain isolated from both existing list routes"
assert_sequence_five "$MF_CONNECTOR" \
    'uint64_t expectedSequence = beforeSequence + 1;' \
    'returnedSequence != expectedSequence' \
    'settledWindow == weakWindow' \
    'settledScene == weakScene' \
    'latestFullNavigationSequence == expectedSequence' \
    "returned and settled validation must preserve surface identity and exactly one Push"
excludes "$MF_CONNECTOR" 'MFQRConnectorRestoreControllers' \
    "production connector must not claim UIKit-only rollback restores native session state"
contains "$MF_PASSIVE" \
    '[MFWeChatExistingSurfaceConnector isInvocationInProgress]' \
    "passive navigation must tag connector-originated Pushes"
contains "$MF_PASSIVE" \
    'noteFullNavigationContact:contact' \
    "passive navigation must retain only the exact sequence contact anchor"
contains "$MF_PASSIVE" '!settledExistingSurfaceActivation' \
    "connector-originated Pushes must not recursively become D1 candidates"
contains "$MF_ADAPTER" 'MFWeChatListVisibilityObservationInterval = 0.50' \
    "list visibility observation must remain low-frequency and bounded to the active surface"
assert_sequence_five "$MF_ADAPTER" \
    'BOOL listVisible = sameSurface && rootVisible && listClass != Nil &&' \
    'stack.count == 1 && currentRoot == currentTop &&' \
    '[currentRoot isKindOfClass:listClass];' \
    'strongSelf.publishedActiveKey = nil;' \
    '[strongSelf publishQuickReplySnapshotIfConfigured];' \
    "returning to the real list root must clear stale selected state and republish"
excludes "$MF_ADAPTER" 'if (targetKey == nil || currentKey == nil)' \
    "list mode must not require a stale current conversation key"
assert_sequence_five "$MF_ADAPTER" \
    'if (targetKey == nil)' \
    'MFQuickReplySessionRecord *currentRecord = currentKey == nil ? nil :' \
    'id currentContact = currentKey == nil ? nil :' \
    'BOOL currentAnchorVerified = currentKey == nil ||' \
    'activateTargetContact:targetContact' \
    "adapter must allow target-only list activation while preserving chat current-anchor checks"
for forbidden in openURL requestSceneSessionActivation UIWindow.alloc \
                 pushViewController UIViewController.alloc \
                 messageText m_nsContent sqlite WCDB FMDatabase
do
    excludes "$MF_CONNECTOR" "$forbidden" \
        "connector must not mutate external scene/navigation/message surface: $forbidden"
done

# WeChat adapter owns private anchors and avatar bytes; the shared transport
# sees only the immutable value snapshot and returns a bounded ACK reason.
contains "$MF_INVENTORY" '#import "MFABIContractMetadata.h"' \
    "WeChat inventory must link the receiver-free ABI metadata boundary"
contains "$MF_INVENTORY" '#import "MFABICapabilityResolver.h"' \
    "WeChat inventory must link the reviewed capability resolver"
contains "$MF_UNREAD" '#import "MFABICapabilityResolver.h"' \
    "WeChat unread observation must link the reviewed capability resolver"
assert_sequence_five "$MF_INVENTORY" \
    'BOOL lookupContract = [displayCapabilities implementationForCapability:' \
    'MFWeChatContextProviderResult *contextProvider = nil;' \
    'if (!self.abiMetadataEmitted)' \
    'MFInventoryEmitABI189Metadata();' \
    'if (!allContracts)' \
    "candidate-189 metadata must precede established inventory rejection without gating lookup"
contains "$MF_INVENTORY" \
    'BOOL allContracts = displayCapabilities.inventoryReady &&' \
    "inventory admission must require leaf contracts and a selected context provider"
count_fixed_occurrences "$MF_INVENTORY" 'MFInventoryEmitABI189Metadata();' 1 \
    "candidate-189 metadata must have one inventory call site"
count_fixed_occurrences "$MF_INVENTORY" 'self.abiMetadataEmitted = YES;' 1 \
    "candidate-189 one-shot state must have one YES write"
count_regex_occurrences "$MF_INVENTORY" \
    'self[.]abiMetadataEmitted[[:space:]]*=' 1 \
    "candidate-189 one-shot state must have no reset write"
count_fixed_occurrences "$MF_INVENTORY" 'abiMetadataEmitted' 3 \
    "candidate-189 one-shot state must have only property, guard, and YES write"
excludes "$MF_INVENTORY" 'self.abiMetadataEmitted = NO;' \
    "candidate-189 one-shot state must never reset to NO"
excludes "$MF_INVENTORY" 'setAbiMetadataEmitted:' \
    "candidate-189 one-shot state must not use a setter reset path"
excludes "$MF_INVENTORY" '_abiMetadataEmitted' \
    "candidate-189 one-shot state must not bypass its property"
assert_abi189_exact_counts "$MF_INVENTORY"
contains "$MF_INVENTORY" 'abi-189 event=contract platform=wechat' \
    "WeChat inventory must publish exact candidate-189 contract rows"
contains "$MF_INVENTORY" \
    '@"CContact", @"m_nsUsrName", NO, @"CBaseContact", @"@16@0:8", 2, @"WeChat", @(0x00cadd10), YES' \
    "candidate-189 must cover downstream stable identity ABI"
contains "$MF_INVENTORY" \
    '@"CContact", @"m_nsNickName", NO, @"CBaseContact", @"@16@0:8", 2, @"WeChat", @(0x00caa130), YES' \
    "candidate-189 must cover downstream nickname ABI"
contains "$MF_INVENTORY" \
    '@"CContact", @"getContactHeadImage", NO, @"CBaseContact", @"@16@0:8", 2, @"WeChat", @(0x00cacfd0), YES' \
    "candidate-189 must cover downstream avatar ABI"
contains "$MF_INVENTORY" \
    '@"CContact", @"isBrandContact", NO, @"CContact", @"B16@0:8", 2, @"WeChat", @(0x00cb5284), NO' \
    "candidate-189 must cover downstream Dock eligibility ABI"
contains "$MF_INVENTORY" \
    '@"CContact", @"isChatroom", NO, @"CBaseContact", @"B16@0:8", 2, @"WeChat", nil, YES' \
    "candidate-189 must cover downstream chatroom ABI"
contains "$MF_INVENTORY" \
    '@"CContact", @"isOpenIMChatroom", NO, @"CBaseContact", @"B16@0:8", 2, @"WeChat", nil, YES' \
    "candidate-189 must cover downstream OpenIM ABI"
contains "$MF_INVENTORY" \
    '@"MMKernelUtil", @"IsOpenIMChatRoom:", YES, @"MMKernelUtil", @"B24@0:8@16", 3, @"WeChat", nil, NO' \
    "candidate-189 must cover downstream MMKernelUtil ABI"
contains "$MF_INVENTORY" \
    'metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 kvcRead=0 objectValueRead=0 ivarValueRead=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nicknameValueRead=0 nicknameLogged=0 avatarValueRead=0 avatarLogged=0 eligibilityValueRead=0 eligibilityLogged=0 kindValueRead=0 kindLogged=0 contentCaptured=0 snapshotPublished=0 navigationMutated=0 storeMutated=0 dockInteractionMutated=0 transportMutated=0 retryChanged=0' \
    "candidate-189 must stay private-value-free and behavior-neutral"

# P1A emits 78 QQ/Douyin method shadows, 18 WeChat inventory/provider/kind
# shadows, and two WeChat unread-hook shadows. Each count is extracted from a
# balanced production function and preprocessed first, so inactive descriptors
# cannot satisfy the aggregate.
platform_capability_rows=$(count_active_calls_in_function \
    "$MF_PLATFORM_CATALOG" \
    'MFPlatformABI189ExpectedContracts(MFQuickReplyPlatform platform) {' \
    'MFPlatformABI189AddContractRow')
inventory_capability_rows=$(count_active_calls_in_function \
    "$MF_INVENTORY" \
    'static void MFInventoryEmitCapability190Metadata(void) {' \
    'MFInventoryEmitCapability190Contract')
unread_capability_rows=$(count_active_calls_in_function \
    "$MF_UNREAD" \
    '- (void)start {' \
    'MFUnreadEmitCapability190Shadow')
[ "$platform_capability_rows" -eq 78 ] ||
    fail "P1A must retain exactly 78 QQ/Douyin method descriptors"
[ "$inventory_capability_rows" -eq 18 ] ||
    fail "P1A must emit exactly 18 WeChat inventory capability rows"
[ "$unread_capability_rows" -eq 2 ] ||
    fail "P1A must emit exactly two WeChat unread capability rows"
[ $((platform_capability_rows + inventory_capability_rows +
      unread_capability_rows)) -eq 98 ] ||
    fail "P1A must expose exactly 98 method shadow rows"

count_fixed_occurrences "$MF_PLATFORM_DIAGNOSTIC" \
    'MFABICapabilityResolve(' 1 \
    "QQ/Douyin observer must retain one resolver call site"
count_fixed_occurrences "$MF_INVENTORY" 'MFABICapabilityResolve(' 1 \
    "WeChat inventory observer must have one resolver call site"
count_fixed_occurrences "$MF_UNREAD" 'MFABICapabilityResolve(' 1 \
    "WeChat unread observer must have one resolver call site"
count_fixed_occurrences "$MF_INVENTORY" \
    'resultConsumedByProduction=0' 1 \
    "WeChat inventory capability result must be log-only"
count_fixed_occurrences "$MF_UNREAD" \
    'resultConsumedByProduction=0' 1 \
    "WeChat unread capability result must be log-only"
for behavior_owner in "$MF_ADAPTER" "$MF_CONNECTOR" "$MF_COORDINATOR" \
                      "$MF_SPRINGBOARD_STORE" "$MF_PROBE" \
                      "$MF_WECHAT_SOURCE_ROUTER"
do
    excludes "$behavior_owner" 'MFABICapabilityResolve' \
        "capability telemetry must not enter publication or activation owners"
    excludes "$behavior_owner" 'abi-capability-190' \
        "capability shadow logging must stay in observer probes"
done
for forbidden in \
    publishClientSnapshotItems \
    publishQuickReplySnapshotIfConfigured \
    activateOpaqueSessionHandle \
    PushLogicControllerByContact \
    MSHookMessageEx \
    noteForegroundUnreadStateMayHaveChanged
do
    if sed -n \
        '/static void MFInventoryEmitCapability190Contract(/,/^static void MFInventoryEmitCapability190Metadata(void)/p' \
        "$MF_INVENTORY" | grep -Fq -- "$forbidden"; then
        fail "inventory capability helper changed behavior: $forbidden"
    fi
done
for forbidden in \
    MSHookMessageEx \
    MFUnreadMethodContract \
    installHooks \
    noteForegroundUnreadStateMayHaveChanged \
    publishClientSnapshotItems \
    activateOpaqueSessionHandle
do
    if sed -n \
        '/static void MFUnreadEmitCapability190Shadow(/,/^static void MFUnreadEmitEvent(/p' \
        "$MF_UNREAD" | grep -Fq -- "$forbidden"; then
        fail "unread capability helper changed hook or publication behavior: $forbidden"
    fi
done

contains "$MF_PROBE" \
    '[[MFWeChatLiveDisplayProducer sharedProducer] start];' \
    "WeChat probe must start the authoritative live-display producer"
contains "$MF_WECHAT_LIVE_PRODUCER" 'publishLiveDisplayItems:' \
    "WeChat producer must publish through the common platform transport"
contains "$MF_WECHAT_LIVE_BUILDER" \
    'candidate[@"activationAvailable"]' \
    "WeChat live builder must preserve capability-gated activation"
contains "$MF_WECHAT_LIVE_PRODUCER" \
    '@"activationAvailable": @(routeReady)' \
    "WeChat producer must expose only current route-ready items"
contains "$MF_WECHAT_SOURCE_ROUTER" \
    '@"PushOtherBaseMsgControllerByContact:navigationController:animated:"' \
    "WeChat must use the source-relative native conversation route"
contains "$MF_WECHAT_SOURCE_ROUTER" 'rootResetInvoked=0' \
    "source-relative routing must explicitly prohibit root reset"
contains "$MF_WECHAT_SOURCE_ROUTER" 'listSelectionInvoked=0' \
    "source-relative routing must explicitly prohibit list selection"
contains "$MF_WECHAT_LIVE_PRODUCER" \
    'publishLiveSelectionForClientRecordID:' \
    "visible WeChat conversations must publish a lightweight selection delta"
contains "$MF_PROBE" '@selector(viewDidAppear:)' \
    "WeChat selection and return state must follow settled visible controllers"
excludes "$MF_PROBE" 'startWeChatClientWithProcessGeneration:' \
    "WeChat probe must not start the retired Store-backed client"
contains "$MF_PROBE" '@{@"class": @"MMServiceCenter", @"selector": @"getService:"}' \
    "B-006 must inventory the exact service lookup ABI before private invocation"
contains "$MF_PROBE" '@{@"class": @"MMContext", @"selector": @"getService:"}' \
    "B-006 must inventory the proven defaultCenter receiver before invocation"
contains "$MF_PROBE" '@{@"class": @"MMServiceWrapper", @"selector": @"GetSessionCount"}' \
    "B-006 must inventory the proven service-wrapper count surface"
contains "$MF_PROBE" '@{@"class": @"MMServiceWrapper", @"selector": @"GetSessionAtIndex:"}' \
    "B-006 must inventory the proven service-wrapper index surface"
contains "$MF_PROBE" '@{@"class": @"MMServiceWrapper", @"selector": @"methodSignatureForSelector:"}' \
    "B-006 must inventory the wrapper method-signature forwarding surface"
contains "$MF_PROBE" '@{@"class": @"MMServiceWrapper", @"selector": @"forwardInvocation:"}' \
    "B-006 must inventory the wrapper invocation-forwarding surface"
contains "$MF_PROBE" '@{@"class": @"MMNewSessionMgr", @"selector": @"GetSessionCount"}' \
    "B-006 must inventory the exact bounded session-count ABI before enumeration"
contains "$MF_PROBE" 'implementationOffset' \
    "B-006 runtime contracts must include a current-image implementation offset"
contains "$MF_PROBE" 'observerOnly=1 privateInvocation=0 contentCaptured=0' \
    "B-006 ABI candidate must remain read-only and content-free"
contains "$MF_ADAPTER" \
    '@"rebindComplete": @(self.firstNativeObservationComplete ||' \
    "adapter must enable interaction only for a complete native or inventory context"
contains "$MF_ADAPTER" \
    '@property (nonatomic, weak, nullable) id enumeratedManagerProxy;' \
    "the inventory manager proxy must remain a weak generation-local anchor"
contains "$MF_ADAPTER" \
    '@property (nonatomic, weak, nullable) id enumeratedSessionManagerProxy;' \
    "the contact resolver must keep its distinct session-manager proxy weak"
contains "$MF_ADAPTER" \
    '*enumeratedNavigationContext;' \
    "the inventory navigation must remain a weak generation-local anchor"
contains "$MF_ADAPTER" 'BOOL completePrimaryListProjection = YES;' \
    "complete primary-list inventory must not commit an indeterminate projection"
contains "$MF_ADAPTER" 'candidates.count == 0 ||' \
    "adapter must reject an unexpectedly empty complete inventory"
contains "$MF_ADAPTER" 'event=projection-incomplete' \
    "invalid identity or placeholder generation must preserve the old set"
contains "$MF_ADAPTER" 'placeholderAvatars=%lu placeholderFailures=%lu nicknameUnavailable=%lu' \
    "full-set projection must report bounded optional-field and placeholder counts"
contains "$MF_ADAPTER" 'MFWeChatDefaultConversationAvatarData' \
    "unavailable source avatars must use one bounded visual placeholder"
contains "$MF_ADAPTER" 'NSString *nickname = nicknameUnavailable ? @"" :' \
    "unavailable undisplayed nicknames must not reject the complete set"
contains "$MF_ADAPTER" 'primaryListStructuralAdmission=1 kindAdmission=0 brandAdmission=0' \
    "enumerated Dock admission must follow only the primary-list structure contract"
if sed -n '/- (void)rebindEnumeratedConversationCandidates:/,/- (void)ingestNativeConversationObject:/p' \
        "$MF_ADAPTER" | grep -Eq 'MFWeChatProbeConversationKind|MFWeChatProbeDockEligibility'; then
    fail "enumerated primary-list projection must not apply kind or brand admission"
fi
contains "$MF_ADAPTER" \
    'record.capabilities & MFQuickReplySessionCapabilityEnumerated' \
    "value-only enumerated visuals must survive unavailable native anchors"
contains "$MF_ADAPTER" 'contactResolutionResultApplied=0' \
    "candidate 32 contact resolution evidence must not mutate native anchors"
excludes "$MF_ADAPTER" 'self.rebindComplete = YES;' \
    "wire rebind marker must not be backed by an ambiguously named full-enumeration state"
contains "$MF_ADAPTER" 'self.firstNativeObservationComplete = YES;' \
    "adapter must use the first-native-observation completion state"
contains "$MF_ADAPTER" \
    'It never means that all WeChat conversations were enumerated.' \
    "adapter comments must keep rebind semantics narrower than full enumeration"
assert_sequence_five "$MF_ADAPTER" \
    'BOOL observationChecksCompleted = result != nil && finalRecord != nil &&' \
    'finalRecord.dockEligibilityEvidenceState !=' \
    'MFQuickReplyEvidenceStateUnknown;' \
    'BOOL rebindCompletedNow = observationChecksCompleted &&' \
    'if (observationChecksCompleted)' \
    "adapter must not complete rebind on capacity failure or unknown evidence"
assert_sequence "$MF_ADAPTER" \
    'self.snapshotUpdateHandlerBlock = [handler copy];' \
    'dispatch_async(dispatch_get_main_queue(), ^{' \
    'strongSelf.snapshotUpdateHandlerBlock != nil' \
    '[strongSelf publishQuickReplySnapshotIfConfigured];' \
    "initial snapshot publication must be deferred outside startup call stack"
assert_sequence_five "$MF_ADAPTER" \
    'BOOL activationContextComplete = activationContextInputMatches &&' \
    'mappings.count == wireRecords.count &&' \
    'reboundCount == wireRecords.count &&' \
    'targetContactAnchorCount == wireRecords.count &&' \
    'MFWeChatAdapterListSurfaceMatches(strongEnumeratedNavigation)' \
    "inventory context must complete only after every mapping and native contact anchor"
assert_sequence_five "$MF_ADAPTER" \
    '[self.keyToNavigationContext objectForKey:targetKey];' \
    'self.enumeratedNavigationContext;' \
    '[self.keyToManager objectForKey:targetKey];' \
    'self.enumeratedManagerProxy;' \
    'BOOL targetAnchorsMatch = targetRecordEligible &&' \
    "manual chat anchors must remain preferred before inventory-level fallback"

# The libSandy profile loader must not hold the transport state lock while
# entering dyld or injected profile code; this is a watchdog/deadlock guard.
assert_sequence_five "$MF_TRANSPORT" \
    'MFQuickReplyClientProfileApplying' \
    'MFQuickReplyClientProfileApplying = YES;' \
    'dlopen(' \
    'applyProfile("MeiFlowQuickReply")' \
    'MFQuickReplyClientProfileApplying = NO;' \
    "profile loading must be serialized without running dlopen/apply under the transport lock"
excludes "$MF_TRANSPORT" \
    '@synchronized (MFQuickReplyTransport.class) {\n        if (MFQuickReplyClientProfileApplied' \
    "profile loader must not keep the transport lock around dynamic loading"
contains "$MF_ADAPTER" 'MFWeChatAvatarMaximumAttemptCount = 3' \
    "avatar capture must stop after three bounded attempts"
assert_sequence_five "$MF_ADAPTER" \
    '- (BOOL)avatarFailureCanRetry:' \
    'result.contractMatched && result.privateInvocationPerformed' \
    'MFWeChatAvatarProviderReasonResultMismatch' \
    'MFWeChatAvatarProviderReasonEncodingFailed' \
    '- (void)attemptAvatarForKey:' \
    "only transient admitted result/encoding failures may retry"
assert_sequence_five "$MF_ADAPTER" \
    'priorAttempts >= MFWeChatAvatarMaximumAttemptCount' \
    'self.avatarAttemptCountByKey[key] = @(attempt);' \
    'MFWeChatCopyConversationAvatar(conversationObject)' \
    'result.avatarAccepted && result.avatarData.length > 0' \
    'self.avatarDataByKey[key] = result.avatarData;' \
    "each admitted attempt must count before one avatar call and cache only accepted bytes"
assert_sequence_five "$MF_ADAPTER" \
    '[self avatarFailureCanRetry:result]' \
    'attempt >= MFWeChatAvatarMaximumAttemptCount' \
    '[self.avatarRetryPendingKeys containsObject:key]' \
    'NSTimeInterval delay = attempt == 1 ? 0.8 : 2.0;' \
    '__weak id weakConversationObject = conversationObject;' \
    "retry scheduling must be bounded, single-pending and weakly anchored"
assert_sequence_five "$MF_ADAPTER" \
    '[strongSelf.keyToObject objectForKey:key] !=' \
    'record.dockEligibilityEvidenceState !=' \
    'MFQuickReplyEvidenceStateVerified' \
    'MFQuickReplyDockEligibilityEligible' \
    'publishOnSuccess:YES' \
    "a delayed retry must revalidate the same weak anchor and current eligibility"
assert_sequence_five "$MF_ADAPTER" \
    'BOOL finalRecordEligible =' \
    'MFQuickReplyEvidenceStateVerified' \
    'MFQuickReplyDockEligibilityEligible' \
    'self.avatarDataByKey[key].length == 0' \
    '[self attemptAvatarForKey:key' \
    "only a final Verified+Eligible record missing avatar data may begin capture"
assert_sequence_five "$MF_ADAPTER" \
    '- (NSSet<NSString *> *)projectedOpaqueHandles {' \
    'NSDictionary<NSString *, id> *snapshot = [self quickReplyTransportSnapshot];' \
    'NSArray<NSDictionary<NSString *, id> *> *items = snapshot[@"items"];' \
    'NSString *handle = [item[@"opaqueHandle"] isKindOfClass:NSString.class]' \
    'return [handles copy];' \
    "cleanup decisions must compare the exact externally projected handle set"
assert_sequence_five "$MF_ADAPTER" \
    'NSSet<NSString *> *projectedHandlesBeforeCleanup =' \
    '[self pruneUnavailableAnchors];' \
    'BOOL cleanupChanged = ![projectedHandlesBeforeCleanup' \
    '[self prepareRegistryCapacityForNewSession:&evicted]' \
    'if (evicted)' \
    "weak-anchor pruning and capacity eviction must share one projection delta"
assert_sequence_five "$MF_ADAPTER" \
    '- (BOOL)prepareRegistryCapacityForNewSession:(BOOL *)evicted {' \
    'MFQuickReplySessionKey *evictedKey =' \
    '[self removeAdapterAnchorForKey:evictedKey];' \
    '*evicted = YES;' \
    'return self.conversationRegistry.snapshot.records.count <' \
    "capacity preparation must report eviction without publishing an intermediate snapshot"
assert_sequence_five "$MF_ADAPTER" \
    '- (void)pruneUnavailableAnchors {' \
    '[self removeAdapterAnchorForKey:key];' \
    '[self.conversationRegistry invalidateSessionKey:key];' \
    'BOOL cleanupChanged = ![projectedHandlesBeforeCleanup' \
    'if (rebindCompletedNow || cleanupChanged ||' \
    '(finalRecordEligible && !deferSnapshotPublication))' \
    "weak-anchor pruning must withdraw stale handles through the unified final publish"
contains "$MF_ADAPTER" \
    'rebindCompletedNow || cleanupChanged ||' \
    "deferred target selection must not suppress a stale-handle withdrawal snapshot"
assert_sequence_five "$MF_ADAPTER" \
    'BOOL targetAnchorsMatch = targetRecordEligible &&' \
    'self.avatarDataByKey[targetKey].length > 0' \
    'targetContact != nil && navigationController != nil && manager != nil &&' \
    'BOOL currentAnchorVerified = currentKey == nil ||' \
    'if (!targetAnchorsMatch || !currentAnchorVerified)' \
    "activation must resolve verified weak target anchors and conditionally verify a chat current anchor"
assert_sequence_five "$MF_ADAPTER" \
    'id resolvedTargetContact = targetReresolution[@"resolvedContact"];' \
    'targetContact = resolvedTargetContact;' \
    'id resolvedCurrentContact = currentReresolution[@"resolvedContact"];' \
    'currentContact = resolvedCurrentContact;' \
    'BOOL targetAnchorsMatch = targetRecordEligible &&' \
    "exact target and current re-resolution must feed the same activation before admission"
assert_sequence_five "$MF_ADAPTER" \
    'id activationTargetContact = targetContact;' \
    'id activationCurrentContact = currentContact;' \
    'completion:^(BOOL accepted, NSString *reason)' \
    'activationTargetContact != nil,' \
    'currentKey == nil || activationCurrentContact != nil' \
    "ephemeral target and current contacts must remain locally retained through completion"
contains "$MF_ADAPTER" \
    'targetResultApplied=%d currentResultApplied=%d resultApplied=%d targetLocalRetention=%d currentLocalRetention=%d anchorMutated=0' \
    "symmetric re-resolution must disclose local application without persistent mutation"
excludes "$MF_ADAPTER" \
    '[self.keyToObject setObject:targetContact' \
    "activation re-resolution must not write the ephemeral target into the weak anchor map"
excludes "$MF_ADAPTER" \
    '[self.keyToObject setObject:currentContact' \
    "activation re-resolution must not write the ephemeral current into the weak anchor map"
contains "$MF_CONNECTOR" 'identityAffectsAcceptance=1' \
    "settled exact stable identity must be an acceptance fallback"
contains "$MF_CONNECTOR" 'identityAffectsAdmission=1' \
    "current exact stable identity must be an admission fallback"
contains "$MF_ADAPTER" 'self.enumeratedNavigationContext == navigationController &&' \
    "chat replacement must use the same navigation retained by the list proxy context"
contains "$MF_ADAPTER" 'listManagerProxy:listManagerProxy' \
    "adapter must pass the proven list proxy separately from current direct manager evidence"

# SpringBoard owns the server/Core. Worker integration explicitly binds the
# supported platform Dock; Context assignment has no cross-feature lifecycle.
assert_sequence_five "$MF_TWEAK" \
    'if (![bundleIdentifier isEqualToString:@"com.apple.springboard"])' \
    'case MFQuickReplyPlatformWeChat:' \
    '[[MFWeChatQuickReplyProbe sharedProbe] start];' \
    '[MFPlatformQuickReplyTransport startSpringBoardServerState];' \
    '[[MFQuickSessionDockCoordinator sharedCoordinator] start];' \
    "WeChat must start only its client while SpringBoard starts server and shared Core"
assert_sequence_five "$MF_SERVICE" \
    '- (void)replacePresenter:' \
    'MFQuickReplyPlatformFromBundleIdentifier(' \
    'detachPresenterIfCurrent:previous' \
    'context.presenter = presenter;' \
    'attachPresenter:presenter' \
    "worker hosting must detach the old exact host before attaching the new one"
contains "$MF_SESSION_CONTEXT" \
    '_presenter.quickSessionDockTransitionActive = _transitionInFlight;' \
    "new Presenter must inherit the current transition suppression state"
contains "$MF_SESSION_CONTEXT" \
    '_presenter.quickSessionDockTransitionActive = transitionInFlight;' \
    "every session transition must suppress Dock interaction"
excludes "$MF_SESSION_CONTEXT" 'MFQuickSessionDockCoordinator' \
    "Context assignment must not start or bind a cross-feature singleton"

# Current production components must be linked exactly once. Keep this final so a
# missing build-system wire cannot hide a more local contract regression.
for source in \
    QuickReply/MFPlatformQuickReplyTransport.m \
    QuickReply/MFQuickSessionDockCoordinator.m \
    QuickReply/MFWeChatAvatarProvider.m \
    QuickReply/MFWeChatLiveDisplayProducer.m \
    QuickReply/MFWeChatSourceRelativeRouter.m
do
    count_exactly "$MF_MAKEFILE" "$source" 1 \
        "Makefile must link exactly one $source"
done

echo "MFQuickReply integration source tests passed"
