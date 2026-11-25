#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/SpringBoard/MFQuickSessionDockCoordinator.m"
MF_PLATFORM_HEADER="$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyPlatform.h"
MF_AVATAR_HEADER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatAvatarProvider.h"
MF_AVATAR="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatAvatarProvider.m"
MF_NICKNAME_HEADER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatNicknameProvider.h"
MF_NICKNAME="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatNicknameProvider.m"
MF_PROBE="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatQuickReplyEntry.m"
MF_WECHAT_LIVE_PRODUCER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatLiveDisplayProducer.m"
MF_WECHAT_LIVE_BUILDER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatLiveDisplayItemBuilder.m"
MF_WECHAT_SOURCE_ROUTER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatSourceRelativeRouter.m"
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatSessionInventory.m"
MF_UNREAD="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatUnreadEvents.m"
MF_PLATFORM_CATALOG="$MF_PROJECT_DIR/QuickReply/App/MFPlatformObservedABIContracts.m"
MF_PLATFORM_DIAGNOSTIC="$MF_PROJECT_DIR/QuickReply/App/MFPlatformConversationABIDiagnosticProbe.m"
MF_SESSION_CONTEXT="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSessionContext.m"
MF_INTEGRATION_TEMP_DIR=$(mktemp -d /private/tmp/mf-quick-reply-integration-tests.XXXXXX)
trap 'rm -rf "$MF_INTEGRATION_TEMP_DIR"' EXIT HUP INT TERM
MF_SERVICE="$MF_INTEGRATION_TEMP_DIR/materialized-small-window-service.m"
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m" > "$MF_SERVICE"
MF_NOTIFICATION_CONTROLLER="$MF_PROJECT_DIR/Notification/MFNotificationSmallWindowController.m"
MF_NOTIFICATION_LOOKUP="$MF_PROJECT_DIR/Notification/MFNotificationConversationLookup.m"
# 2026-11-25 audit D24: the transport is a wire header, a server and a client unit.
MF_TRANSPORT="$MF_INTEGRATION_TEMP_DIR/transport-text.m"
sh "$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/materialize_transport_text.sh" > "$MF_TRANSPORT"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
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

for file in "$MF_COORDINATOR" "$MF_AVATAR" \
            "$MF_PROBE" "$MF_INVENTORY" \
            "$MF_SESSION_CONTEXT" "$MF_SERVICE" \
            "$MF_NOTIFICATION_CONTROLLER" \
            "$MF_TWEAK" "$MF_MAKEFILE"
do
    [ -f "$file" ] || fail "required production file is missing: $file"
done

# Transport is a dedicated, versioned, strictly-shaped channel. Snapshot
# values are only opaque handles, bounded avatar bytes, counters and selection.

# Hello binds the exact same six-key bundle/process schema on both sides,
# before generation/client nonce create the server nonce. Every later operation
# must match all three session values.

# New-message indication has two bounded authoritative sources: current native
# inventory state and a unique WeChat bulletin identity match. Bulletin
# observation cannot execute the notification action, change ordering, or
# expose identity/content. A successful exact activation clears by opaque
# handle; repeated stale selected snapshots cannot clear a notification mark.
assert_sequence "$MF_TWEAK" \
    '- (void)publishBulletin:' \
    '%orig;' \
    'observePublishedBulletin:bulletin' \
    '[MFBarrageSpringBoardPipeline handlePublishedBulletin:bulletin server:self destinations:destinations];' \
    "notification observation must remain after the original publish call"
contains "$MF_NOTIFICATION_LOOKUP" \
    'MFNotificationIdentityChallengeDiagnostic(' \
    "bulletin unread must reuse the bounded exact-identity probe"
contains "$MF_NOTIFICATION_CONTROLLER" \
    'enqueueNotificationUnreadForBundleIdentifier:bundle' \
    "a published bulletin must ask its App, by challenge, which conversation is unread"
contains "$MF_NOTIFICATION_CONTROLLER" \
    'systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 recordIDLogged=0' \
    "bulletin unread observation must remain action-free and content-free"
# Unread marks live only in SpringBoard memory as overrides on the live-v2
# snapshot (429: no persisted Store); a newer native inventory reconciles them.
contains "$MF_TRANSPORT" \
    '(!override.boolValue && [item[@"hasUnread"] boolValue])' \
    "a newer native unread must replace a stale read override"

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
    'avatarData == nil ||' \
    'avatarData.length > MFQuickReplyAvatarByteLimit' \
    '[seen containsObject:handle]' \
    "Coordinator must reject missing, oversized or duplicate values"
assert_sequence "$MF_COORDINATOR" \
    'if (avatarData.length == 0) {' \
    'MFQuickSessionDockPlaceholderAvatarImage(item[@"nickname"]);' \
    'image = [UIImage imageWithData:avatarData scale:1.0];' \
    'image == nil || image.CGImage == NULL' \
    "only explicit empty live assets get the remembered avatar or the placeholder; nonempty corrupt images fail"
assert_sequence "$MF_COORDINATOR" \
    'BOOL generationChanged =' \
    'self.processGeneration = generation;' \
    'BOOL hasCompletedObservationSnapshot = liveDisplayChannel &&' \
    'accepted.count == incomingItems.count;' \
    "a new client generation must reach a fully decoded live snapshot"
# Only live-v2 snapshots exist (429); a positive empty one is an
# authoritative clear.
assert_sequence "$MF_COORDINATOR" \
    'BOOL hasCompletedObservationSnapshot = liveDisplayChannel &&' \
    'pseudonymKeyIDValid && incomingRevision > 0 &&' \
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
contains "$MF_AVATAR" '#import "../Shared/MFQuickReplyPlatform.h"' \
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
    'object_getClass(conversationObject) != contactClass ||' \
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
# The image offset admission lives in the WeChat capability registry (the
# provider only accepts the implementation the resolver admitted).
contains "$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatDisplayCapabilityRegistry.m" \
    'MFABICapabilityImagePolicyExact, 13291472)' \
    "avatar getter IMP must retain the inspected image offset 0x00cacfd0 in the capability registry"
count_exactly "$MF_AVATAR" \
    '((MFWeChatAvatarGetterIMP)(void *)admittedImplementation)' 1 \
    "avatar provider must have one typed private call site"
assert_sequence_five "$MF_AVATAR" \
    'MFWeChatAvatarProviderReasonImplementationMismatch);' \
    'result.contractMatched = YES;' \
    'result.privateInvocationPerformed = YES;' \
    '((MFWeChatAvatarGetterIMP)(void *)admittedImplementation)' \
    '[value isKindOfClass:UIImage.class]' \
    "the sole private call must follow the full contract and return UIImage"
contains "$MF_AVATAR" 'MFWeChatAvatarEncodedSide = 96.0' \
    "avatar bytes must be normalized to a bounded square"
contains "$MF_AVATAR" 'MFQuickReplyAvatarByteLimit' \
    "avatar payload must remain capped at the shared 32 KiB limit"
contains "$MF_NICKNAME" '#import "../Shared/MFQuickReplyPlatform.h"' \
    "nickname provider must import centralized platform identity"
contains "$MF_NICKNAME" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "nickname provider must use centralized platform process identity"
for obsolete in MFWeChatNicknameBundleIdentifier MFWeChatNicknameVersion \
                MFWeChatNicknameBuild CFBundleShortVersionString \
                CFBundleVersion 8.0.75; do
    excludes "$MF_NICKNAME" "$obsolete" \
        "nickname provider must not retain version admission token $obsolete"
done
for header in "$MF_PLATFORM_HEADER" \
              "$MF_AVATAR_HEADER" "$MF_NICKNAME_HEADER"; do
    excludes "$header" '8.0.75' \
        "compiled header must not retain a hard-coded App version"
    excludes "$header" 'version-pinned' \
        "compiled header must not direct future App-version admission"
    excludes "$header" 'Version-pinned' \
        "compiled header must not direct future App-version admission"
done
excludes "$MF_NICKNAME_HEADER" 'Exact CBaseContact value getter proven on WeChat' \
    "nickname header must describe the capability contract, not an App build"
for forbidden in m_nsUsrName m_nsNickName displayName userName valueForKey \
                 object_getIvar sqlite WCDB FMDatabase messageText m_nsContent
do
    excludes "$MF_AVATAR" "$forbidden" \
        "avatar provider must not read identity, database or messages: $forbidden"
done

# Existing-surface activation keeps the proven list short call and reuses that
# exact proxy route only after an evidence-backed, animation-suppressed root
# reset for chat-to-chat replacement.

# WeChat adapter owns private anchors and avatar bytes; the shared transport
# sees only the immutable value snapshot and returns a bounded ACK reason.
contains "$MF_INVENTORY" '#import "../Shared/MFABIContractMetadata.h"' \
    "WeChat inventory must link the receiver-free ABI metadata boundary"
contains "$MF_INVENTORY" '#import "../Shared/MFABICapabilityResolver.h"' \
    "WeChat inventory must link the reviewed capability resolver"
contains "$MF_UNREAD" '#import "../Shared/MFABICapabilityResolver.h"' \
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
for behavior_owner in "$MF_COORDINATOR" \
                      "$MF_PROBE" \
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

# The libSandy profile loader must not hold the transport state lock while
# entering dyld or injected profile code; this is a watchdog/deadlock guard.

# SpringBoard owns the server/Core. Worker integration explicitly binds the
# supported platform Dock; Context assignment has no cross-feature lifecycle.
assert_sequence "$MF_TWEAK" \
    'if (![bundleIdentifier isEqualToString:@"com.apple.springboard"])' \
    'case MFQuickReplyPlatformWeChat:' \
    '[[MFWeChatQuickReplyEntry sharedProbe] start];' \
    '[MFPlatformQuickReplyTransport startSpringBoardServerState];' \
    "WeChat must start only its client while SpringBoard starts the server state"
# 2026-11-25 audit B39: no Dock coordinator starts with SpringBoard; each
# platform's coordinator starts when its first Dock host attaches, and a
# snapshot that arrives without a host is kept as received, not decoded.
if grep -Fq 'MFQuickSessionDockCoordinator' "$MF_TWEAK"; then
    fail "Tweak.xm must not start a Dock coordinator at SpringBoard launch"
fi
MF_DOCK_COORDINATOR="$MF_PROJECT_DIR/QuickReply/SpringBoard/MFQuickSessionDockCoordinator.m"
if grep -Fq 'sharedCoordinator' "$MF_DOCK_COORDINATOR"; then
    fail "the WeChat-only shared Dock coordinator accessor must stay removed"
fi
python3 - "$MF_DOCK_COORDINATOR" <<'PY' || fail "a snapshot without a Dock host must be deferred before any avatar is decoded"
import sys
text = open(sys.argv[1]).read()
start = text.index('- (void)consumeTransportSnapshot:')
gate = text.index('if (self.presenter == nil) {', start)
defer = text.index('self.deferredSnapshot = snapshot;', gate)
ret = text.index('return;', defer)
decode = text.index('[UIImage imageWithData:', start)
assert gate < defer < ret < decode
attach = text.index('- (void)attachPresenter:')
assert text.index('[self consumeTransportSnapshot:deferred];', attach) < text.index('- (void)detachPresenterIfCurrent:', attach)
PY
assert_sequence_five "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowWorkerExecution.m" \
    '- (BOOL)replacePresenter:' \
    'MFQuickReplyPlatformFromBundleIdentifier(' \
    'detachPresenterIfCurrent:previous' \
    'worker.presenter = presenter;' \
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
    QuickReply/Shared/MFPlatformQuickReplyTransport.m \
    QuickReply/Shared/MFPlatformQuickReplyTransportClient.m \
    QuickReply/SpringBoard/MFQuickSessionDockCoordinator.m \
    QuickReply/WeChat/MFWeChatAvatarProvider.m \
    QuickReply/WeChat/MFWeChatLiveDisplayProducer.m \
    QuickReply/WeChat/MFWeChatSourceRelativeRouter.m
do
    count_exactly "$MF_MAKEFILE" "$source" 1 \
        "Makefile must link exactly one $source"
done

echo "MFQuickReply integration source tests passed"
