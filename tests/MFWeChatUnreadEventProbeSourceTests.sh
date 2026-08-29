#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatUnreadEventProbe.m"
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatUnreadEventProbe.h"
MF_ADAPTER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"
MF_ADAPTER_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.h"
MF_PROBE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyProbe.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChat unread-event probe source test failed: $1" >&2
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

assert_sequence() {
    file=$1
    first=$2
    second=$3
    third=$4
    label=$5
    awk -v first="$first" -v second="$second" -v third="$third" '
        stage == 0 && index($0, first) > 0 { stage = 1; next }
        stage == 1 && index($0, second) > 0 { stage = 2; next }
        stage == 2 && index($0, third) > 0 { stage = 3 }
        END { if (stage != 3) exit 1 }
    ' "$file" || fail "$label"
}

for file in "$MF_SOURCE" "$MF_HEADER" "$MF_ADAPTER" \
            "$MF_ADAPTER_HEADER" "$MF_PROBE" "$MF_MAKEFILE"
do
    [ -f "$file" ] || fail "required file is missing: $file"
done

contains "$MF_MAKEFILE" 'QuickReply/MFWeChatUnreadEventProbe.m' \
    "production Makefile must link the unread-event probe"
contains "$MF_PROBE" '[[MFWeChatUnreadEventProbe sharedProbe] start];' \
    "the exact WeChat root probe must start the unread-event probe"
contains "$MF_SOURCE" '#import "MFQuickReplyPlatform.h"' \
    "event hooks must import centralized platform identity"
contains "$MF_SOURCE" '#import "MFABICapabilityResolver.h"' \
    "unread shadows must consume the reviewed receiver-free resolver"
contains "$MF_SOURCE" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "event hooks must use centralized platform process identity"
contains "$MF_SOURCE" 'MFQuickReplyPlatformWeChat' \
    "event hooks must request exact WeChat process identity"
for obsolete in MFUnreadEventBundleIdentifier MFUnreadEventVersion \
                MFUnreadEventBuild CFBundleShortVersionString \
                CFBundleVersion 8.0.75; do
    excludes "$MF_SOURCE" "$obsolete" \
        "event hooks must not retain version admission token $obsolete"
done
contains "$MF_SOURCE" 'MFUnreadNotifyNewMsgTypes =' \
    "new-message hook must own a fixed ABI"
contains "$MF_SOURCE" '"v32@0:8@16q24"' \
    "new-message hook must match the device-observed type encoding"
contains "$MF_SOURCE" 'MFUnreadNotifyNewMsgOffset = 64870864' \
    "new-message hook must match the device-observed implementation"
contains "$MF_SOURCE" 'MFUnreadCountChangeTypes =' \
    "unread-count hook must own a fixed ABI"
contains "$MF_SOURCE" '"v24@0:8@16"' \
    "unread-count hook must match the device-observed type encoding"
contains "$MF_SOURCE" 'MFUnreadCountChangeOffset = 64941972' \
    "unread-count hook must match the device-observed implementation"
contains "$MF_SOURCE" 'owner == cls' \
    "event hooks must require the direct MMNewSessionMgr owner"
contains "$MF_SOURCE" '[image isEqualToString:@"WeChat"]' \
    "event hooks must require the exact implementation image"
contains "$MF_SOURCE" 'MSHookMessageEx' \
    "event probe must install only contract-gated Objective-C hooks"
contains "$MF_SOURCE" 'MFUnreadNotifyAdmission' \
    "new-message event delivery must have a post-install admission gate"
contains "$MF_SOURCE" 'MFUnreadCountAdmission' \
    "unread-count event delivery must have a post-install admission gate"
contains "$MF_SOURCE" 'original == implementation' \
    "hook admission must require the returned predecessor to match"
assert_sequence "$MF_SOURCE" \
    'original(receiver, selector, messageObject, notifyFlag);' \
    'MFUnreadEmitEvent(@"notify-new-msg"' \
    'static void MFUnreadHookCountChange' \
    "new-message hook must call original before requesting a debounce"
assert_sequence "$MF_SOURCE" \
    'original(receiver, selector, changeObject);' \
    'MFUnreadEmitEvent(@"unread-count-change"' \
    '@implementation MFWeChatUnreadEventProbe' \
    "unread-count hook must call original before requesting a debounce"
assert_sequence "$MF_SOURCE" \
    'static void MFUnreadEmitEvent' \
    'quick-reply-unread-event event=observed' \
    'noteForegroundUnreadStateMayHaveChanged' \
    "the event edge must log only aggregate evidence before debouncing"
contains "$MF_SOURCE" \
    'argumentRead=0 identityLogged=0 unreadCountsLogged=0 contentCaptured=0' \
    "hook diagnostics must not inspect arguments, identities, counts or content"
excludes "$MF_SOURCE" 'valueForKey:' \
    "event hooks must not inspect private fields through KVC"
excludes "$MF_SOURCE" 'object_getIvar' \
    "event hooks must not inspect private ivars"

# Candidate 190 observes both unread-hook ABIs at the existing start boundary.
# It must remain one-shot, resolver-output-free, log-only, and strictly before
# the established delayed hook installation.
count_fixed_occurrences "$MF_SOURCE" 'self.started = YES;' 1 \
    "unread start one-shot must arm exactly once"
count_regex_occurrences "$MF_SOURCE" 'self[.]started[[:space:]]*=' 1 \
    "unread start one-shot must never reset"
count_fixed_occurrences "$MF_SOURCE" 'started' 3 \
    "unread start state must have only property, guard, and YES write"
excludes "$MF_SOURCE" 'self.started = NO;' \
    "unread start one-shot must never reset to NO"
excludes "$MF_SOURCE" 'setStarted:' \
    "unread start one-shot must not use a setter reset path"
excludes "$MF_SOURCE" '_started' \
    "unread start state must not bypass its property"

if ! perl -0777 - "$MF_SOURCE" <<'MF_WECHAT_UNREAD_CAPABILITY190_PERL'
use strict;
use warnings;

my $source = do { local $/; <> };

sub blank_line_aligned {
    my ($value) = @_;
    $value =~ s/[^\n]/ /g;
    return $value;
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
                $remainder =~ s{(?:/\*.*?\*/|//.*$)}{}g;
                $remainder =~ s/^\s+|\s+$//g;
                $remainder =~ s/^\(\s*([01])\s*\)$/$1/;
                my $known = $remainder eq q{0} || $remainder eq q{1};
                my $value = $remainder eq q{1};
                push @frames, {
                    parent => $parent_active,
                    current => $parent_active && (!$known || $value),
                    deterministic => $known,
                    taken => $known && $value ? 1 : 0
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
                $remainder =~ s/^\s+|\s+$//g;
                my $known = $remainder eq q{0} || $remainder eq q{1};
                my $value = $remainder eq q{1};
                if ($frame->{deterministic} && $frame->{taken}) {
                    $frame->{current} = 0;
                } elsif ($known) {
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
    my ($text) = @_;
    my @arguments;
    my $start = 0;
    my $quote = q{};
    my $depth = 0;
    for (my $index = 0; $index < length($text); $index += 1) {
        my $character = substr($text, $index, 1);
        if ($quote ne q{}) {
            if ($character eq chr(92)) { $index += 1; }
            elsif ($character eq $quote) { $quote = q{}; }
            next;
        }
        if ($character eq q{"} || $character eq q{'}) {
            $quote = $character;
            next;
        }
        $depth += 1 if $character =~ /[\(\[\{]/;
        $depth -= 1 if $character =~ /[\)\]\}]/;
        if ($character eq q{,} && $depth == 0) {
            push @arguments, compact(substr($text, $start,
                $index - $start));
            $start = $index + 1;
        }
    }
    push @arguments, compact(substr($text, $start));
    return @arguments;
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

sub reject_early_control_transfer {
    my ($mask, $start, $end, $label) = @_;
    die "invalid reachability interval for $label\n"
        if $start < 0 || $end < $start;
    my $interval = substr($mask, $start, $end - $start);
    if ($interval =~ /\b(return|goto|break|continue)\b|\@throw\b|
            \b(?:abort|exit|_Exit)\s*\(/x) {
        die "$label contains early control transfer: $&\n";
    }
}

my $active = mask_inactive_preprocessor($source);
my $mask = structural_mask($active);
my ($helper_start, $helper_open, $helper_close, $helper,
    $helper_mask) = function_range(
    $active, $mask, q{static void MFUnreadEmitCapability190Shadow(});

my @resolver_starts;
while ($helper_mask =~ /\bMFABICapabilityResolve\s*\(/g) {
    push @resolver_starts, $-[0];
}
die "expected one resolver call in unread shadow helper\n"
    unless @resolver_starts == 1;
my $resolver_open = index($helper_mask, q{(}, $resolver_starts[0]);
my $resolver_close = balanced_close($helper_mask, $resolver_open,
    q{(}, q{)});
my @resolver_arguments = split_arguments(substr($helper,
    $resolver_open + 1, $resolver_close - $resolver_open - 1));
my @expected_resolver = ('@"MMNewSessionMgr"', 'selectorName', 'NO',
    '@"MMNewSessionMgr"', 'expectedTypes', 'expectedArgumentCount',
    '@"WeChat"', 'MFABICapabilityImagePolicyExact',
    'diagnosticExpectedOffset', 'NULL');
die "unread shadow resolver arguments or NULL output are not exact\n"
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
die "expected one unread shadow log\n" unless @shadow_logs == 1;
my ($shadow_start, $shadow_close) = @{$shadow_ranges[0]};
my $shadow_open = index($helper_mask, q{(}, $shadow_start);
my @shadow_arguments = split_arguments(substr($helper,
    $shadow_open + 1, $shadow_close - $shadow_open - 1));
my $shadow_format = shift @shadow_arguments;
die "unread shadow schema is missing\n"
    unless $shadow_format =~ /abi-capability-190event=shadowplatform=wechatsurface=unread/;
my @schema_keys = qw(class selector classMethod expectedOwner directOwner
    ownerNameMatches ownerIdentityMatches expectedTypes types typesMatch
    expectedArguments arguments argumentsMatch expectedImage image imagePolicy
    imageResolved imageMatches directImplementationPresent
    dispatchImplementationPresent directDispatchMatches
    diagnosticExpectedOffsetPresent diagnosticExpectedOffset offsetKnown offset
    offsetMatches admitted reason);
my @expected_shadow = map { 'capability[@"' . $_ . '"]' } @schema_keys;
die "unread shadow field mapping is not resolver-owned and exact\n"
    unless "@shadow_arguments" eq "@expected_shadow";
my ($format_literal) = $shadow_logs[0] =~
    /NSLog\s*\(\s*\@"([^"]*)"/s;
die "unread shadow format must be one literal\n"
    unless defined($format_literal);
my @actual_format_tokens = grep { length($_) > 0 }
    split /\s+/, $format_literal;
my @schema_before_offset_diagnostic =
    @schema_keys[0 .. ($#schema_keys - 2)];
my @expected_format_tokens = (
    '[MeiFlow]', 'abi-capability-190', 'event=shadow',
    'platform=wechat', 'surface=unread',
    (map { $_ . '=%@' } @schema_before_offset_diagnostic),
    'offsetDiagnosticOnly=1', 'admitted=%@', 'reason=%@',
    'metadataOnly=1', 'privateInvocation=0', 'receiverRead=0',
    'getterInvoked=0', 'impCalled=0', 'resultConsumedByProduction=0',
    'behaviorMutated=0', 'hookInstalled=0', 'hookAdmissionMutated=0',
    'snapshotPublished=0', 'activationMutated=0',
    'navigationMutated=0', 'storeMutated=0',
    'dockInteractionMutated=0', 'transportMutated=0'
);
die "unread shadow format token sequence is not exact\n"
    unless join("\x1f", @actual_format_tokens) eq
           join("\x1f", @expected_format_tokens);
my @actual_dynamic_labels;
for my $token (@actual_format_tokens) {
    push @actual_dynamic_labels, $1
        if $token =~ /^([A-Za-z][A-Za-z0-9]*)=%\@$/;
}
die "unread shadow dynamic labels do not map one-to-one to arguments\n"
    unless "@actual_dynamic_labels" eq "@schema_keys" &&
           @actual_dynamic_labels == @shadow_arguments;
my $placeholder_count = () = $format_literal =~ /%@/g;
die "unread shadow placeholder count does not match arguments\n"
    unless $placeholder_count == @schema_keys &&
           $placeholder_count == @shadow_arguments;

my $helper_body_open = index($helper_mask, "{");
my $helper_body_close = balanced_close($helper_mask, $helper_body_open,
    "{", "}");
die "unread shadow helper body is unbalanced\n"
    if $helper_body_open < 0 || $helper_body_close < 0;
my $helper_body_mask = substr($helper_mask, $helper_body_open + 1,
    $helper_body_close - $helper_body_open - 1);
my %allowed_c_calls = (
    MFABICapabilityResolve => 1,
    NSLog => 1,
);
my %observed_c_calls;
while ($helper_body_mask =~ /\b([A-Za-z_][A-Za-z0-9_]*)\s*\(/g) {
    my $call = $1;
    die "unread shadow helper contains non-allowlisted C call: $call\n"
        unless $allowed_c_calls{$call};
    $observed_c_calls{$call} += 1;
}
die "unread shadow helper must call only one resolver and one log\n"
    unless ($observed_c_calls{MFABICapabilityResolve} // 0) == 1 &&
           ($observed_c_calls{NSLog} // 0) == 1;

$helper_mask =~
    /NSDictionary<NSString\s*\*,\s*id>\s*\*(capability)\s*=\s*MFABICapabilityResolve\s*\(/s
    or die "unread capability must be initialized directly by resolver\n";
my $capability_declaration = $-[1];
while ($helper_mask =~ /\bcapability\b/g) {
    my $use = $-[0];
    next if $use == $capability_declaration;
    next if $use > $shadow_start && $use < $shadow_close;
    die "unread whole capability result escapes declaration/log at offset $use\n";
}
while ($helper =~ /\bcapability\s*\[\s*\@"[^"]+"\s*\]/g) {
    die "unread capability result escapes its log\n"
        unless $-[0] > $shadow_start && $-[0] < $shadow_close;
}
die "unread helper branches on telemetry\n"
    if $helper_mask =~ /\b(?:if|switch|for|while)\s*\(/;
die "unread helper stages an implementation output\n"
    if $helper_mask =~ /\bIMP\b|admittedImplementation|implementationOut/;
for (my $index = 0; $index < length($helper_mask); $index += 1) {
    next unless substr($helper_mask, $index, 1) eq q{[};
    next if $index > 0 &&
        substr($helper_mask, $index - 1, 1) =~ /[A-Za-z0-9_]/;
    my $close = balanced_close($helper_mask, $index, q{[}, q{]});
    next if $close < 0;
    my $expression = compact(substr($helper, $index,
        $close - $index + 1));
    die "unread shadow helper contains behavior message: $expression\n";
}

my ($start_start, $start_open, $start_close, $start,
    $start_mask) = function_range(
    $active, $mask, q{- (void)start });
my @calls;
my @call_ranges;
while ($start_mask =~ /\bMFUnreadEmitCapability190Shadow\s*\(/g) {
    my $call_start = $-[0];
    my $open = index($start_mask, q{(}, $call_start);
    my $close = balanced_close($start_mask, $open, q{(}, q{)});
    die "unbalanced unread capability row\n" if $close < 0;
    push @calls, join(q{,}, split_arguments(substr($start,
        $open + 1, $close - $open - 1)));
    push @call_ranges, [$call_start, $close];
}
my @expected_calls = map { compact($_) } (
    q{@"p_notifyNewMsg:withNotifyFlag:",@"v32@0:8@16q24",4,@(MFUnreadNotifyNewMsgOffset)},
    q{@"OnUnReadCountChange:",@"v24@0:8@16",3,@(MFUnreadCountChangeOffset)}
);
die "expected two unread capability rows, found " . scalar(@calls) . "\n"
    unless @calls == 2;
die "unread capability rows are not the exact independent table\n"
    unless "@calls" eq "@expected_calls";
my $started_write = index($start_mask, q{self.started = YES;});
my $weak_capture = index($start_mask, q{__weak typeof(self) weakSelf});
my $delayed_install = index($start_mask, q{dispatch_after(});
die "existing unread start chronology is missing\n"
    if $started_write < 0 || $weak_capture < 0 || $delayed_install < 0;
die "unread shadow statement order is not exact\n"
    unless $started_write < $call_ranges[0][0] &&
           $call_ranges[0][1] < $call_ranges[1][0] &&
           $call_ranges[1][1] < $weak_capture &&
           $weak_capture < $delayed_install;
for my $statement_start ($started_write, $call_ranges[0][0],
        $call_ranges[1][0], $weak_capture, $delayed_install) {
    die "unread evidence chronology must stay at start-method top level\n"
        unless brace_depth_at($start_mask, $statement_start) == 1;
}
for my $range (@call_ranges) {
    die "unread shadows must be top-level after start admission and before delayed install\n"
        unless $range->[0] > $started_write && $range->[1] < $weak_capture &&
               $range->[1] < $delayed_install &&
               brace_depth_at($start_mask, $range->[0]) == 1;
}
reject_early_control_transfer($start_mask, $started_write,
    $call_ranges[0][0], 'unread-start-to-row-1 interval');
reject_early_control_transfer($start_mask, $call_ranges[0][0],
    $call_ranges[1][0], 'unread-row-1-to-row-2 interval');
reject_early_control_transfer($start_mask, $call_ranges[1][0],
    $delayed_install, 'unread-row-2-to-delayed-install interval');
die "capability resolver must remain isolated from hook installation\n"
    if substr($start, $call_ranges[0][0],
        $call_ranges[-1][1] - $call_ranges[0][0] + 1) =~
        /MSHookMessageEx|installHooks|MFUnreadMethodContract/;

print "unreadCapabilityRows=2 resolverOutput=NULL logOnly=1 beforeDelayedInstall=1 oneShot=1 reachable=1 schemaExact=1 cCallAllowlist=1 wholeResultContained=1\n";
MF_WECHAT_UNREAD_CAPABILITY190_PERL
then
    fail "capability-190 unread structure or exact table is invalid"
fi

contains "$MF_ADAPTER" 'MFWeChatUnreadEventDebounceInterval = 0.18' \
    "event bursts must use the confirmed short debounce"
contains "$MF_ADAPTER_HEADER" \
    '- (void)noteForegroundUnreadStateMayHaveChanged;' \
    "the event probe must have a narrow trigger-only adapter entry"
excludes "$MF_ADAPTER" 'MFWeChatUnreadRefreshInterval' \
    "the final event-driven implementation must remove periodic unread polling"
excludes "$MF_ADAPTER" 'scheduleForegroundUnreadRefreshForGeneration' \
    "the final event-driven implementation must not retain a periodic loop"

echo "MFWeChat unread-event probe source tests passed"
