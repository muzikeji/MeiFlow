#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/App/MFPlatformConversationABIDiagnosticProbe.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/App/MFPlatformConversationABIDiagnosticProbe.m"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"
MF_CATALOG="$MF_PROJECT_DIR/QuickReply/App/MFPlatformObservedABIContracts.m"
MF_NATIVE_ACCESS="$MF_PROJECT_DIR/QuickReply/App/MFPlatformNativeAccess.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_EXACT_TABLE=$(mktemp /private/tmp/mf-platform-abi-189-table.XXXXXX)
MF_EXACT_TABLE_COMPACT=$(mktemp /private/tmp/mf-platform-abi-189-table-compact.XXXXXX)
MF_PRODUCTION=$(mktemp /private/tmp/mf-platform-abi-189-production.XXXXXX)
MF_PRODUCTION_WITHOUT_TABLE=$(mktemp /private/tmp/mf-platform-abi-189-production-without-table.XXXXXX)
MF_PRODUCTION_DESCRIPTORS=$(mktemp /private/tmp/mf-platform-abi-189-production-descriptors.XXXXXX)
MF_CAPABILITY_SHADOW_SOURCE=$(mktemp /private/tmp/mf-platform-abi-capability-shadow.XXXXXX)
trap 'rm -f "$MF_EXACT_TABLE" "$MF_EXACT_TABLE_COMPACT" "$MF_PRODUCTION" "$MF_PRODUCTION_WITHOUT_TABLE" "$MF_PRODUCTION_DESCRIPTORS" "$MF_CAPABILITY_SHADOW_SOURCE"' EXIT HUP INT TERM

fail() {
    echo "MFPlatform conversation ABI diagnostic source test failed: $1" >&2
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

[ -f "$MF_HEADER" ] || fail "probe header is missing"
[ -f "$MF_SOURCE" ] || fail "probe source is missing"
[ -f "$MF_RUNTIME" ] || fail "platform runtime source is missing"

# This observer is compiled as a passive child of the centralized runtime;
# the historical getter diagnostic is deliberately absent from production.
contains "$MF_MAKEFILE" \
    'QuickReply/App/MFPlatformConversationABIDiagnosticProbe.m' \
    'passive ABI observer is not compiled'
[ "$(grep -Fc 'QuickReply/App/MFPlatformConversationABIDiagnosticProbe.m' "$MF_MAKEFILE")" -eq 1 ] ||
    fail 'passive ABI observer must be compiled exactly once'
reject "$MF_MAKEFILE" \
    'QuickReply/MFPlatformConversationGetterDiagnosticProbe.m' \
    'getter diagnostic remains compiled'
reject "$MF_TWEAK" \
    'MFPlatformConversationABIDiagnosticProbe' \
    'passive ABI observer must not start from Tweak'
contains "$MF_HEADER" '- (void)startPassiveForPlatform:(MFQuickReplyPlatform)platform;' \
    'passive start API is missing from the public header'
contains "$MF_HEADER" '- (void)observeViewControllerDidAppear:(UIViewController *)controller;' \
    'passive observation API is missing from the public header'

for contract in \
    'MFQuickReplyCurrentProcessMatchesPlatform(platform)' \
    'platform != MFQuickReplyPlatformQQ &&' \
    'platform != MFQuickReplyPlatformDouyin' \
    'MFPlatformProbeMaximumObservedPages = 24' \
    'MFPlatformProbeMaximumListSnapshots = 8' \
    'MFPlatformProbeMaximumViewNodes = 128' \
    'MFPlatformProbeMaximumViewDepth = 6' \
    'MFPlatformProbeMaximumNavigationDepth = 12' \
    'MFPlatformProbeMaximumTopologyClasses = 4' \
    'MFPlatformProbeMaximumMethodsPerClass = 24' \
    'MFPlatformProbeMaximumPropertiesPerClass = 24' \
    'MFPlatformProbeMaximumClassChainDepth = 8' \
    'startup-600ms' \
    'startup-4000ms' \
    'if (self.candidateScanSequence >= 2)' \
    'if (!exactCandidate &&' \
    'unavailableExactCandidateClassNames'
do
    contains "$MF_SOURCE" "$contract" \
        "passive observer contract is missing: $contract"
done

for topology_field in \
    'navigationChain=%@' \
    'tabChain=%@' \
    'windowClass=%@' \
    'windowChain=%@' \
    'sceneChain=%@' \
    '@"viewClass"' \
    '@"visibleCellClasses"' \
    '@"dataSourceClass"' \
    '@"delegateClass"'; do
    contains "$MF_SOURCE" "$topology_field" \
        "bounded public topology is missing: $topology_field"
done

# Exact rows share the unchanged production constants in the independent
# catalog and are consumed by the passive metadata observer. The
# table builder owns no receiver and the helper is the only exact extractor.
contains "$MF_SOURCE" '#import "../Shared/MFABIContractMetadata.h"' \
    'exact ABI observer does not consume the receiver-free metadata helper'
contains "$MF_SOURCE" 'MFPlatformABI189ExpectedContracts(' \
    'exact ABI observer does not consume the production-bound table'
contains "$MF_SOURCE" 'MFABIContractMetadataSnapshot(' \
    'exact ABI rows do not use the sole receiver-free extractor'
contains "$MF_SOURCE" 'emitABI189Expectations' \
    'exact ABI row emitter is missing'
count_exactly "$MF_SOURCE" '[self emitABI189Expectations];' 1 \
    'exact ABI expectations must be emitted once from passive start'
contains "$MF_SOURCE" \
    'abi-189 event=contract platform=%@ phase=%@ gate=%@' \
    'exact ABI rows need stable phase and gate names'
contains "$MF_SOURCE" \
    'abi-189 event=class-chain platform=%@ phase=%@ gate=%@' \
    'class-only exact ABI rows need stable phase and gate names'
contains "$MF_SOURCE" \
    'metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 kvcRead=0 objectValueRead=0 ivarValueRead=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nameValueRead=0 nameLogged=0 nicknameValueRead=0 nicknameLogged=0 avatarValueRead=0 avatarBytesLogged=0 URLValueRead=0 URLLogged=0 pathValueRead=0 pathLogged=0 fullPathLogged=0 contentCaptured=0 snapshotPublished=0 navigationMutated=0 storeMutated=0 dockInteractionMutated=0 transportMutated=0 retryChanged=0' \
    'exact ABI rows do not publish the complete privacy and mutation boundary'

sed -n '/^NSArray<NSDictionary<NSString \*, id> \*> \*$/,/^}/p' \
    "$MF_CATALOG" > "$MF_EXACT_TABLE"
[ -s "$MF_EXACT_TABLE" ] || fail 'production-bound exact ABI table is missing'
reject "$MF_EXACT_TABLE" '@"collectionView:didSelectItemAtIndexPath:"' \
    'exact table binds the Douyin selection offset to the stale collection selector'
tr -d '[:space:]' < "$MF_EXACT_TABLE" > "$MF_EXACT_TABLE_COMPACT"
cat "$MF_NATIVE_ACCESS" \
    "$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyHookCoordinator.m" "$MF_PROJECT_DIR/Runtime/MFPrivateABI.m" \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyPlatform.m" \
    > "$MF_PRODUCTION"
# Audit D6: the adapters, the runtime and its private header as one text.
sh "$MF_TEST_DIR/materialize_runtime_text.sh" \
    >> "$MF_PRODUCTION"
sed '/^NSArray<NSDictionary<NSString \*, id> \*> \*$/,/^}/d' \
    "$MF_PRODUCTION" > "$MF_PRODUCTION_WITHOUT_TABLE"

# Extract complete balanced production calls and reduce each to one immutable
# semantic descriptor.  Class and selector aliases are resolved only inside
# the same top-level function/method scope that owns the call.  Identical
# repeated production call sites collapse to one schema; neighboring calls can
# never contribute tokens to one another.
perl -0777 - "$MF_PRODUCTION_WITHOUT_TABLE" \
    > "$MF_PRODUCTION_DESCRIPTORS" <<'MF_ABI189_PERL'
use strict;
use warnings;

my $source = do { local $/; <> };

sub blank_line_aligned {
    my ($value) = @_;
    $value =~ s/[^\n]/ /g;
    return $value;
}

sub inactive_frame_present {
    my ($frames) = @_;
    for my $frame (@$frames) {
        return 1 if !$frame->{current_active};
    }
    return 0;
}

sub literal_condition_value {
    my ($value) = @_;
    $value =~ s{/\*.*?\*/}{}g;
    $value =~ s{//.*$}{};
    $value =~ s/^\s+|\s+$//g;
    $value =~ s/^\(\s*([01])\s*\)$/$1/;
    return 0 if $value eq q{0};
    return 1 if $value eq q{1};
    return;
}

sub mask_deterministic_inactive_branches {
    my ($text) = @_;
    my $masked = $text;
    my @frames;
    my $position = 0;
    my $length = length($text);
    while ($position < $length) {
        my $newline = index($text, qq{\n}, $position);
        my $end = $newline >= 0 ? $newline + 1 : $length;
        my $line = substr($text, $position, $end - $position);
        my $parent_active = !inactive_frame_present(\@frames);
        if ($line =~ /^\s*#\s*(if|ifdef|ifndef|elif|else|endif)\b(.*)$/) {
            my ($directive, $remainder) = ($1, $2);
            substr($masked, $position, length($line),
                blank_line_aligned($line));
            if ($directive eq q{if}) {
                my $literal = literal_condition_value($remainder);
                my $known = defined($literal);
                my $current_active = $parent_active &&
                    (!$known || $literal == 1);
                push @frames, {
                    parent_active => $parent_active ? 1 : 0,
                    chain_guaranteed_taken =>
                        $parent_active && $known && $literal == 1 ? 1 : 0,
                    current_active => $current_active ? 1 : 0
                };
            } elsif ($directive eq q{ifdef} ||
                     $directive eq q{ifndef}) {
                push @frames, {
                    parent_active => $parent_active ? 1 : 0,
                    chain_guaranteed_taken => 0,
                    current_active => $parent_active ? 1 : 0
                };
            } elsif ($directive eq q{else} && @frames) {
                my $frame = $frames[-1];
                $frame->{current_active} =
                    $frame->{parent_active} &&
                        !$frame->{chain_guaranteed_taken} ? 1 : 0;
                $frame->{chain_guaranteed_taken} =
                    $frame->{parent_active} ? 1 : 0;
            } elsif ($directive eq q{elif} && @frames) {
                my $frame = $frames[-1];
                my $literal = literal_condition_value($remainder);
                my $known = defined($literal);
                if (!$frame->{parent_active} ||
                    $frame->{chain_guaranteed_taken}) {
                    $frame->{current_active} = 0;
                } else {
                    $frame->{current_active} =
                        !$known || $literal == 1 ? 1 : 0;
                    $frame->{chain_guaranteed_taken} = 1
                        if $known && $literal == 1;
                }
            } elsif ($directive eq q{endif} && @frames) {
                pop @frames;
            }
        } elsif ($line =~ /^\s*#/) {
            substr($masked, $position, length($line),
                blank_line_aligned($line));
        } elsif (!$parent_active) {
            substr($masked, $position, length($line),
                blank_line_aligned($line));
        }
        $position = $end;
    }
    return $masked;
}

sub code_mask {
    my ($text) = @_;
    my $mask = $text;
    my $length = length($text);
    my $index = 0;
    while ($index < $length) {
        my $character = substr($text, $index, 1);
        my $next = $index + 1 < $length ? substr($text, $index + 1, 1) : q{};
        if ($character eq q{"} || $character eq q{'}) {
            my $quote = $character;
            substr($mask, $index, 1, q{ });
            $index += 1;
            while ($index < $length) {
                my $quoted = substr($text, $index, 1);
                substr($mask, $index, 1, q{ });
                if ($quoted eq chr(92)) {
                    $index += 1;
                    substr($mask, $index, 1, q{ }) if $index < $length;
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
            while ($index < $length && substr($text, $index, 1) ne qq{\n}) {
                substr($mask, $index, 1, q{ });
                $index += 1;
            }
            next;
        }
        if ($character eq q{/} && $next eq q{*}) {
            substr($mask, $index, 2, q{  });
            $index += 2;
            while ($index + 1 < $length) {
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
    my ($text, $open, $left, $right) = @_;
    my $length = length($text);
    my $depth = 0;
    my $quote = q{};
    my $line_comment = 0;
    my $block_comment = 0;
    for (my $index = $open; $index < $length; $index += 1) {
        my $character = substr($text, $index, 1);
        my $next = $index + 1 < $length ? substr($text, $index + 1, 1) : q{};
        if ($line_comment) {
            $line_comment = 0 if $character eq qq{\n};
            next;
        }
        if ($block_comment) {
            if ($character eq q{*} && $next eq q{/}) {
                $block_comment = 0;
                $index += 1;
            }
            next;
        }
        if ($quote ne q{}) {
            if ($character eq chr(92)) {
                $index += 1;
            } elsif ($character eq $quote) {
                $quote = q{};
            }
            next;
        }
        if ($character eq q{/} && $next eq q{/}) {
            $line_comment = 1;
            $index += 1;
            next;
        }
        if ($character eq q{/} && $next eq q{*}) {
            $block_comment = 1;
            $index += 1;
            next;
        }
        if ($character eq q{"} || $character eq q{'}) {
            $quote = $character;
            next;
        }
        $depth += 1 if $character eq $left;
        if ($character eq $right) {
            $depth -= 1;
            return $index if $depth == 0;
        }
    }
    return -1;
}

sub split_arguments {
    my ($text) = @_;
    my @arguments;
    my $start = 0;
    my ($parentheses, $brackets, $braces) = (0, 0, 0);
    my $quote = q{};
    my $length = length($text);
    for (my $index = 0; $index < $length; $index += 1) {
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
        $parentheses += 1 if $character eq q{(};
        $parentheses -= 1 if $character eq q{)};
        $brackets += 1 if $character eq q{[};
        $brackets -= 1 if $character eq q{]};
        $braces += 1 if $character eq "{";
        $braces -= 1 if $character eq "}";
        if ($character eq q{,} && $parentheses == 0 &&
            $brackets == 0 && $braces == 0) {
            push @arguments, substr($text, $start, $index - $start);
            $start = $index + 1;
        }
    }
    push @arguments, substr($text, $start);
    return @arguments;
}

sub compact {
    my ($value) = @_;
    $value =~ s{\s+}{}g;
    return $value;
}

sub top_scope_start {
    my ($mask, $position) = @_;
    my $depth = 0;
    my $start = 0;
    for (my $index = 0; $index < $position; $index += 1) {
        my $character = substr($mask, $index, 1);
        if ($character eq "{") {
            $start = $index if $depth == 0;
            $depth += 1;
        } elsif ($character eq "}") {
            $depth -= 1 if $depth > 0;
        }
    }
    return $start;
}

sub active_scope_prefixes {
    my ($text, $mask, $start, $position) = @_;
    my @raw_scope_text = (q{});
    my @masked_scope_text = (q{});
    for (my $index = $start + 1; $index < $position; $index += 1) {
        my $masked = substr($mask, $index, 1);
        if ($masked eq "{") {
            push @raw_scope_text, q{};
            push @masked_scope_text, q{};
            next;
        }
        if ($masked eq "}") {
            pop @raw_scope_text if @raw_scope_text > 1;
            pop @masked_scope_text if @masked_scope_text > 1;
            next;
        }
        $raw_scope_text[-1] .= substr($text, $index, 1);
        $masked_scope_text[-1] .= $masked;
    }
    return (join(q{}, @raw_scope_text), join(q{}, @masked_scope_text));
}

sub scope_aliases {
    my ($raw_prefix, $masked_prefix) = @_;
    my (%classes, %selectors);
    while ($masked_prefix =~ /\bClass\s+([A-Za-z_]\w*)\s*=\s*([^;]+);/g) {
        $classes{$1} = compact($2);
    }
    while ($masked_prefix =~
            /\bSEL\s+([A-Za-z_]\w*)\s*=\s*NSSelectorFromString\s*\(/g) {
        my $name = $1;
        my $open = index($masked_prefix, q{(}, $-[0]);
        my $close = balanced_close(
            $raw_prefix, $open, q{(}, q{)});
        next if $open < 0 || $close < 0;
        my @arguments = split_arguments(
            substr($raw_prefix, $open + 1, $close - $open - 1));
        next if @arguments != 1;
        my $selector = string_literal($arguments[0]);
        $selectors{$name} = $selector if defined($selector);
    }
    return (\%classes, \%selectors);
}

sub resolve_class {
    my ($expression, $classes, $seen) = @_;
    $expression = compact($expression);
    return if $expression eq q{};
    $seen ||= {};
    return if $seen->{$expression}++;
    if ($expression =~ /^(MFObserved[A-Za-z0-9_]+)$/) {
        return ($1, 0);
    }
    if ($expression =~ /^NSClassFromString\((MFObserved[A-Za-z0-9_]+)\)$/) {
        return ($1, 0);
    }
    if ($expression =~ /^object_getClass\((.+)\)$/) {
        my ($class_name) = resolve_class($1, $classes, $seen);
        return defined($class_name) ? ($class_name, 1) : ();
    }
    if (exists $classes->{$expression}) {
        return resolve_class($classes->{$expression}, $classes, $seen);
    }
    return;
}

sub resolve_selector {
    my ($expression, $selectors) = @_;
    $expression = compact($expression);
    return $1 if $expression =~ /^@"([^"]+)"$/;
    return $1 if $expression =~ /^NSSelectorFromString\(@"([^"]+)"\)$/;
    return $selectors->{$expression} if exists $selectors->{$expression};
    return;
}

sub string_literal {
    my ($expression) = @_;
    $expression = compact($expression);
    return $1 if $expression =~ /^@?"([^"]+)"$/;
    return;
}

sub type_argument_count {
    my ($encoding) = @_;
    my $remaining = $encoding;
    if ($remaining =~ s/^(?:\@\?|[v\@QqiIBd])\d+//) {
        my $count = 0;
        while (length($remaining) > 0) {
            if ($remaining =~ s/^(?:\@\?|[\@QqiIB#:d])\d*//) {
                $count += 1;
                next;
            }
            return;
        }
        return $count;
    }
    return;
}

my $source_mask = code_mask(
    mask_deterministic_inactive_branches($source));
my @call_names = qw(
    MFObservedInvokeObjectGetter
    MFObservedInvokeClassObjectGetter
    MFObservedInvokeBlockGetter
    MFObservedInvokeSignedIntegerGetter
    MFObservedInvokeUnsignedIntegerGetter
    MFObservedInvokeUnsignedIntegerGetterWithTypes
    MFObservedInvokeBoolGetter
    MFObservedMethodContract
    MFObservedCollectDynamicMethodEvidence
);
my $call_pattern = join q{|}, @call_names;
my %descriptors;

while ($source_mask =~ /\b($call_pattern)\s*\(/g) {
    my $call_name = $1;
    my $call_start = $-[0];
    my $open = index($source_mask, q{(}, $call_start);
    my $close = balanced_close($source, $open, q{(}, q{)});
    next if $close < 0;
    my @arguments = split_arguments(
        substr($source, $open + 1, $close - $open - 1));
    @arguments = map { compact($_) } @arguments;

    my $scope_start = top_scope_start($source_mask, $call_start);
    my ($raw_prefix, $masked_prefix) = active_scope_prefixes(
        $source, $source_mask, $scope_start, $call_start);
    my ($classes, $selectors) = scope_aliases(
        $raw_prefix, $masked_prefix);

    my ($owner_expression, $selector_expression, $types, $image, $offset,
        $class_method, $explicit_argument_count);
    if ($call_name eq q{MFObservedInvokeObjectGetter} && @arguments == 5) {
        ($owner_expression, $selector_expression, $image, $offset) =
            @arguments[1, 2, 3, 4];
        $types = q{@16@0:8};
        $class_method = 0;
    } elsif ($call_name eq q{MFObservedInvokeClassObjectGetter} &&
             @arguments == 4) {
        ($owner_expression, $selector_expression, $image, $offset) =
            @arguments[0, 1, 2, 3];
        $types = q{@16@0:8};
        $class_method = 1;
    } elsif ($call_name eq q{MFObservedInvokeBlockGetter} &&
             @arguments == 5) {
        ($owner_expression, $selector_expression, $image, $offset) =
            @arguments[1, 2, 3, 4];
        $types = q{@?16@0:8};
        $class_method = 0;
    } elsif ($call_name eq q{MFObservedInvokeSignedIntegerGetter} &&
             @arguments == 7) {
        ($owner_expression, $selector_expression, $types, $image, $offset) =
            @arguments[1, 2, 3, 4, 5];
        $types = string_literal($types);
        $class_method = 0;
    } elsif ($call_name eq q{MFObservedInvokeUnsignedIntegerGetter} &&
             @arguments == 6) {
        ($owner_expression, $selector_expression, $image, $offset) =
            @arguments[1, 2, 3, 4];
        $types = q{Q16@0:8};
        $class_method = 0;
    } elsif ($call_name eq
             q{MFObservedInvokeUnsignedIntegerGetterWithTypes} &&
             @arguments == 7) {
        ($owner_expression, $selector_expression, $types, $image, $offset) =
            @arguments[1, 2, 3, 4, 5];
        $types = string_literal($types);
        $class_method = 0;
    } elsif ($call_name eq q{MFObservedInvokeBoolGetter} &&
             @arguments == 6) {
        ($owner_expression, $selector_expression, $image, $offset) =
            @arguments[1, 2, 3, 4];
        $types = q{B16@0:8};
        $class_method = 0;
    } elsif ($call_name eq q{MFObservedMethodContract} && @arguments == 6) {
        ($owner_expression, $selector_expression, $types, $image, $offset) =
            @arguments[0, 1, 2, 3, 4];
        $types = string_literal($types);
    } elsif ($call_name eq q{MFObservedCollectDynamicMethodEvidence} &&
             @arguments == 5) {
        ($owner_expression, $selector_expression, $types,
            $explicit_argument_count, $image) = @arguments;
        $types = string_literal($types);
        $offset = q{dynamic};
    } else {
        next;
    }

    my ($class_name, $resolved_class_method) =
        resolve_class($owner_expression, $classes);
    next if !defined($class_name);
    $class_method = $resolved_class_method
        if $call_name eq q{MFObservedMethodContract} ||
           $call_name eq q{MFObservedCollectDynamicMethodEvidence};
    my $selector = resolve_selector($selector_expression, $selectors);
    $image = string_literal($image);
    $offset = compact($offset // q{});
    next if !defined($selector) || !defined($types) ||
        !defined($image) ||
        ($offset ne q{dynamic} &&
         $offset !~ /^MFObserved[A-Za-z0-9_]+Offset$/);
    my $argument_count = type_argument_count($types);
    my $selector_argument_count = 2 + ($selector =~ tr/:/:/);
    next if !defined($argument_count) ||
        $argument_count != $selector_argument_count;
    next if defined($explicit_argument_count) &&
        ($explicit_argument_count !~ /^\d+$/ ||
         $explicit_argument_count != $argument_count);
    my $descriptor = join qq{\t},
        $class_name, $class_name, $selector, $class_method, $types,
        $argument_count, $image, $offset;
    $descriptors{$descriptor} = 1;
}

print qq{$_\n} for sort keys %descriptors;
MF_ABI189_PERL

assert_production_grounding() {
    gate=$1
    class_name=$2
    selector_name=$3
    class_method=$4
    owner_name=$5
    types=$6
    arguments=$7
    image=$8
    offset=$9
    case "$gate" in
        qq-aio-context|qq-aio-chat-type|qq-aio-peer-uid|qq-aio-peer-uin)
            # Current QQ AIO admission checks direct owner/type/arity/image.
            # The catalog's observed offset is diagnostic-only.
            offset=dynamic
            ;;
    esac
    class_method_value=0
    [ "$class_method" = YES ] && class_method_value=1
    expected_descriptor=$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s' \
        "$class_name" "$owner_name" "$selector_name" \
        "$class_method_value" "$types" "$arguments" "$image" "$offset")
    descriptor_count=$(awk -v expected="$expected_descriptor" '
        $0 == expected { count += 1 }
        END { print count + 0 }
    ' "$MF_PRODUCTION_DESCRIPTORS")
    [ "$descriptor_count" -eq 1 ] ||
        fail "diagnostic expectation is not grounded in exactly one production call schema: $gate (expected 1, found $descriptor_count)"
}

assert_exact_row() {
    phase=$1
    gate=$2
    class_name=$3
    selector_name=$4
    class_method=$5
    owner_name=$6
    types=$7
    arguments=$8
    image=$9
    shift 9
    offset=$1
    needle="MFPlatformABI189AddContractRow(rows,@\"$phase\",@\"$gate\",$class_name,@\"$selector_name\",$class_method,$owner_name,@\"$types\",$arguments,@\"$image\",@($offset));"
    count_exactly "$MF_EXACT_TABLE_COMPACT" "$needle" 1 \
        "exact ABI table row is missing or duplicated: $gate"
}

# The versionless QQ registry is executable production admission metadata.
# Compare every registry descriptor with its diagnostic row before allowing
# migrated calls to bypass the historical fixed-offset-call parser below.
sh "$MF_TEST_DIR/MFPlatformABIRegistryBindingTests.sh"

while IFS='|' read -r phase gate class_name selector_name class_method \
        owner_name types arguments image offset; do
    [ -n "$phase" ] || continue
    assert_exact_row "$phase" "$gate" "$class_name" "$selector_name" \
        "$class_method" "$owner_name" "$types" "$arguments" "$image" \
        "$offset"
    case "$gate" in
        qq-current-wrapper-session|qq-recent-contact-service|\
        qq-recent-add-listener|qq-avatar-list-bind|\
        qq-avatar-view-load|qq-avatar-shown-image|qq-avatar-memory|\
        qq-avatar-async-load|qq-avatar-path)
            # The executed catalog/registry parity check above verifies class,
            # selector, owner, type, arity, image and diagnostic-only offset.
            ;;
        *)
            assert_production_grounding "$gate" "$class_name" \
                "$selector_name" "$class_method" "$owner_name" "$types" \
                "$arguments" "$image" "$offset"
            ;;
    esac
done <<'MF_ABI189_ROWS'
qq-list|qq-list-part|MFObservedQQRecentControllerClass|msgListViewPart|NO|MFObservedQQRecentControllerClass|@16@0:8|2|QQ|MFObservedQQListPartOffset
qq-list|qq-list-part-view|MFObservedQQListPartClass|view|NO|MFObservedQQListPartClass|@16@0:8|2|QQ|MFObservedQQListPartViewOffset
qq-list|qq-list-raw-data|MFObservedQQListPartClass|sessionRawData|NO|MFObservedQQListPartClass|@16@0:8|2|QQ|MFObservedQQSessionRawDataOffset
qq-list|qq-list-index-map|MFObservedQQListPartClass|sessionIndexMap|NO|MFObservedQQListPartClass|@16@0:8|2|QQ|MFObservedQQSessionIndexMapOffset
qq-contact|qq-contact-id|MFObservedQQCurrentContactClass|id|NO|MFObservedQQCurrentContactClass|@16@0:8|2|QQ|MFObservedQQCurrentIDOffset
qq-contact|qq-contact-contact-id|MFObservedQQCurrentContactClass|contactId|NO|MFObservedQQCurrentContactClass|Q16@0:8|2|QQ|MFObservedQQCurrentContactIDOffset
qq-contact|qq-contact-diff-identifier|MFObservedQQCurrentContactClass|diffIdentifier|NO|MFObservedQQCurrentContactClass|@16@0:8|2|QQ|MFObservedQQCurrentDiffIdentifierOffset
qq-contact|qq-contact-chat-type|MFObservedQQCurrentContactClass|chatType|NO|MFObservedQQCurrentContactClass|i16@0:8|2|QQ|MFObservedQQCurrentChatTypeOffset
qq-contact|qq-contact-session-type|MFObservedQQCurrentContactClass|sessionType|NO|MFObservedQQCurrentContactClass|I16@0:8|2|QQ|MFObservedQQCurrentSessionTypeOffset
qq-contact|qq-contact-peer-uid|MFObservedQQCurrentContactClass|peerUid|NO|MFObservedQQCurrentContactClass|@16@0:8|2|QQ|MFObservedQQCurrentPeerUIDOffset
qq-contact|qq-contact-peer-uin-signed|MFObservedQQCurrentContactClass|peerUin|NO|MFObservedQQCurrentContactClass|q16@0:8|2|QQ|MFObservedQQCurrentPeerUINOffset
qq-contact|qq-contact-peer-uin-unsigned|MFObservedQQCurrentContactClass|peerUin|NO|MFObservedQQCurrentContactClass|Q16@0:8|2|QQ|MFObservedQQCurrentPeerUINOffset
qq-contact|qq-contact-peer-name|MFObservedQQCurrentContactClass|peerName|NO|MFObservedQQCurrentContactClass|@16@0:8|2|QQ|MFObservedQQCurrentPeerNameOffset
qq-contact|qq-contact-avatar-url|MFObservedQQCurrentContactClass|avatarUrl|NO|MFObservedQQCurrentContactClass|@16@0:8|2|QQ|MFObservedQQCurrentAvatarURLOffset
qq-contact|qq-contact-avatar-path|MFObservedQQCurrentContactClass|avatarPath|NO|MFObservedQQCurrentContactClass|@16@0:8|2|QQ|MFObservedQQCurrentAvatarPathOffset
qq-contact|qq-contact-unread-count|MFObservedQQCurrentContactClass|unreadCnt|NO|MFObservedQQCurrentContactClass|q16@0:8|2|QQ|MFObservedQQUnreadCountOffset
qq-recent-service|qq-current-wrapper-session|MFObservedQQKernelWrapperClass|currentActiveWrapperSession|YES|MFObservedQQKernelWrapperClass|@16@0:8|2|QQ|MFObservedQQCurrentWrapperSessionOffset
qq-recent-service|qq-recent-contact-service|MFObservedQQWrapperSessionClass|getRecentContactService|NO|MFObservedQQWrapperSessionClass|@16@0:8|2|QQ|MFObservedQQRecentServiceOffset
qq-recent-service|qq-recent-add-listener|MFObservedQQRecentServiceClass|addKernelRecentContactListener:|NO|MFObservedQQRecentServiceClass|Q24@0:8@16|3|QQ|MFObservedQQRecentAddListenerOffset
qq-avatar|qq-avatar-list-bind|MFObservedQQProAvatarViewClass|msgListCellSetDataWithPeerUin:chatType:|NO|MFObservedQQProAvatarViewClass|v28@0:8@16i24|4|QQ|MFObservedQQProAvatarListBindOffset
qq-avatar|qq-avatar-view-load|MFObservedQQProAvatarViewClass|loadAvatarWithIdentity:type:sceneId:size:shape:param:|NO|MFObservedQQProAvatarViewClass|v64@0:8@16q24q32q40q48@56|8|QQ|MFObservedQQProAvatarLoadOffset
qq-avatar|qq-avatar-shown-image|MFObservedQQProAvatarViewClass|getShowedImage|NO|MFObservedQQProAvatarViewClass|@16@0:8|2|QQ|MFObservedQQProAvatarGetImageOffset
qq-avatar|qq-avatar-memory|MFObservedQQProAvatarServiceClass|loadAvatarImageInMemoryWithIdentity:type:size:shape:|YES|MFObservedQQProAvatarServiceClass|@48@0:8@16q24q32q40|6|QQ|MFObservedQQProAvatarMemoryOffset
qq-avatar|qq-avatar-async-load|MFObservedQQProAvatarServiceClass|loadAvatarImageWithIdentity:type:size:shape:completeBlock:|YES|MFObservedQQProAvatarServiceClass|@56@0:8@16q24q32q40@?48|7|QQ|MFObservedQQProAvatarAsyncLoadOffset
qq-avatar|qq-avatar-path|MFObservedQQProAvatarServiceClass|getAvatarPathWithIdentity:type:size:shape:|YES|MFObservedQQProAvatarServiceClass|@48@0:8@16q24q32q40|6|QQ|MFObservedQQProAvatarPathOffset
qq-aio|qq-aio-context|MFObservedQQControllerOwner|getAIOChatContext|NO|MFObservedQQControllerOwner|@16@0:8|2|QQ|MFObservedQQContextOffset
qq-aio|qq-aio-chat-type|MFObservedQQContextClass|chatType|NO|MFObservedQQContextClass|i16@0:8|2|QQ|MFObservedQQChatTypeOffset
qq-aio|qq-aio-peer-uid|MFObservedQQContextClass|peerUid|NO|MFObservedQQContextClass|@16@0:8|2|QQ|MFObservedQQPeerUIDOffset
qq-aio|qq-aio-peer-uin|MFObservedQQContextClass|peerUin|NO|MFObservedQQContextClass|@16@0:8|2|QQ|MFObservedQQPeerUINOffset
douyin-hooks|douyin-select-hook|MFObservedDouyinListController|adapter_tableView:didSelectRowAtIndexPath:isFromAvatar:|NO|MFObservedDouyinListController|v36@0:8@16@24B32|5|AwemeCore|MFObservedDouyinSelectOffset
douyin-hooks|douyin-set-chat-list-hook|MFObservedDouyinListController|setChatList:|NO|MFObservedDouyinListController|v24@0:8@16|3|AwemeCore|MFObservedDouyinListSetChatListOffset
douyin-hooks|douyin-chats-updated-legacy-hook|MFObservedDouyinGlobalChatManagerClass|p_notifyChatsUpdated:|NO|MFObservedDouyinGlobalChatManagerClass|v24@0:8@16|3|AwemeCore|MFObservedDouyinChatsUpdatedLegacyOffset
douyin-hooks|douyin-chats-updated-hook|MFObservedDouyinGlobalChatManagerClass|p_notifyChatsUpdated_new:|NO|MFObservedDouyinGlobalChatManagerClass|v24@0:8@16|3|AwemeCore|MFObservedDouyinChatsUpdatedOffset
douyin-hooks|douyin-did-load-all-hook|MFObservedDouyinGlobalChatManagerClass|conversationDataSource:didLoadAllConversations:|NO|MFObservedDouyinGlobalChatManagerClass|v32@0:8@16@24|4|AwemeCore|MFObservedDouyinDidLoadAllOffset
douyin-bootstrap|douyin-core-factory|MFObservedDouyinCoreFactoryClass|sharedInstance|YES|MFObservedDouyinCoreFactoryClass|@16@0:8|2|AwemeCore|MFObservedDouyinCoreFactorySharedOffset
douyin-bootstrap|douyin-global-manager|MFObservedDouyinCoreFactoryClass|chatDataManager|NO|MFObservedDouyinCoreFactoryClass|@16@0:8|2|AwemeCore|MFObservedDouyinGlobalChatManagerOffset
douyin-bootstrap|douyin-global-chat-dictionary|MFObservedDouyinGlobalChatManagerClass|chatDict|NO|MFObservedDouyinGlobalChatManagerClass|@16@0:8|2|AwemeCore|MFObservedDouyinGlobalChatDictionaryOffset
douyin-bootstrap|douyin-load-sessions|MFObservedDouyinGlobalChatManagerClass|loadSessions|NO|MFObservedDouyinGlobalChatManagerClass|v16@0:8|2|AwemeCore|MFObservedDouyinLoadSessionsOffset
douyin-inventory|douyin-chat-list|MFObservedDouyinListController|chatList|NO|MFObservedDouyinListController|@16@0:8|2|AwemeCore|MFObservedDouyinChatListOffset
douyin-inventory|douyin-model-conversation|MFObservedDouyinChatModelClass|conversation|NO|MFObservedDouyinChatModelClass|@16@0:8|2|AwemeCore|MFObservedDouyinConversationOffset
douyin-inventory|douyin-model-session-id|MFObservedDouyinChatModelClass|sessionId|NO|MFObservedDouyinChatModelClass|@16@0:8|2|AwemeCore|MFObservedDouyinSessionIDOffset
douyin-inventory|douyin-model-type|MFObservedDouyinChatModelClass|type|NO|MFObservedDouyinChatModelClass|q16@0:8|2|AwemeCore|MFObservedDouyinModelTypeOffset
douyin-inventory|douyin-model-service-type|MFObservedDouyinChatModelClass|serviceType|NO|MFObservedDouyinChatModelClass|q16@0:8|2|AwemeCore|MFObservedDouyinServiceTypeOffset
douyin-inventory|douyin-model-from-im|MFObservedDouyinChatModelClass|isFromIMSDK|NO|MFObservedDouyinChatModelClass|B16@0:8|2|AwemeCore|MFObservedDouyinIsFromIMSDKOffset
douyin-inventory|douyin-model-ds-avatar-image|MFObservedDouyinChatModelClass|dsAvatarImage|NO|MFObservedDouyinChatModelClass|@16@0:8|2|AwemeCore|MFObservedDouyinDSAvatarImageOffset
douyin-inventory|douyin-model-avatar-image|MFObservedDouyinChatModelClass|avatarImage|NO|MFObservedDouyinChatModelClass|@16@0:8|2|AwemeCore|MFObservedDouyinAvatarImageOffset
douyin-inventory|douyin-model-avatar|MFObservedDouyinChatModelClass|avatar|NO|MFObservedDouyinChatModelClass|@16@0:8|2|AwemeCore|MFObservedDouyinAvatarOffset
douyin-inventory|douyin-model-avatar-for-kvo|MFObservedDouyinChatModelClass|avatarForKVO|NO|MFObservedDouyinChatModelClass|@16@0:8|2|AwemeCore|MFObservedDouyinAvatarForKVOOffset
douyin-inventory|douyin-model-avatar-url-model|MFObservedDouyinChatModelClass|avatarURLModel|NO|MFObservedDouyinChatModelClass|@16@0:8|2|AwemeCore|MFObservedDouyinAvatarURLModelOffset
douyin-inventory|douyin-model-secondary-avatar-url-model|MFObservedDouyinChatModelClass|secondaryAvatarURLModel|NO|MFObservedDouyinChatModelClass|@16@0:8|2|AwemeCore|MFObservedDouyinSecondaryAvatarURLModelOffset
douyin-inventory|douyin-model-avatar-icon-url-model|MFObservedDouyinChatModelClass|avatarIconURLModel|NO|MFObservedDouyinChatModelClass|@16@0:8|2|AwemeCore|MFObservedDouyinAvatarIconURLModelOffset
douyin-inventory|douyin-model-customized-avatar-block|MFObservedDouyinChatModelClass|customizedAvatarGettingBlock|NO|MFObservedDouyinChatModelClass|@?16@0:8|2|AwemeCore|MFObservedDouyinCustomizedAvatarBlockOffset
douyin-inventory|douyin-model-unread-count|MFObservedDouyinChatModelClass|unreadCount|NO|MFObservedDouyinChatModelClass|q16@0:8|2|AwemeCore|MFObservedDouyinUnreadCountOffset
douyin-inventory|douyin-conversation-identifier|MFObservedDouyinConversationClass|identifier|NO|MFObservedDouyinConversationClass|@16@0:8|2|AwemeCore|MFObservedDouyinConversationIdentifierOffset
douyin-inventory|douyin-conversation-short-id|MFObservedDouyinConversationClass|shortID|NO|MFObservedDouyinConversationClass|@16@0:8|2|AwemeCore|MFObservedDouyinConversationShortIDOffset
douyin-inventory|douyin-conversation-type|MFObservedDouyinConversationClass|type|NO|MFObservedDouyinConversationClass|Q16@0:8|2|AwemeCore|MFObservedDouyinConversationTypeOffset
douyin-inventory|douyin-conversation-sort-order|MFObservedDouyinConversationClass|sortOrder|NO|MFObservedDouyinConversationClass|q16@0:8|2|AwemeCore|MFObservedDouyinConversationSortOrderOffset
douyin-inventory|douyin-conversation-name|MFObservedDouyinConversationClass|name|NO|MFObservedDouyinConversationClass|@16@0:8|2|AwemeCore|MFObservedDouyinConversationNameOffset
douyin-inventory|douyin-conversation-icon|MFObservedDouyinConversationClass|icon|NO|MFObservedDouyinConversationClass|@16@0:8|2|AwemeCore|MFObservedDouyinConversationIconOffset
douyin-base|douyin-base-shared|MFObservedDouyinBaseDataControllerClass|sharedInstance|YES|MFObservedDouyinBaseDataControllerClass|@16@0:8|2|AwemeCore|MFObservedDouyinBaseDataControllerSharedOffset
douyin-base|douyin-base-create-children|MFObservedDouyinBaseDataControllerClass|createChildDataControllersIfNeeded|NO|MFObservedDouyinBaseDataControllerClass|v16@0:8|2|AwemeCore|MFObservedDouyinBaseCreateChildrenOffset
douyin-base|douyin-base-setup|MFObservedDouyinBaseDataControllerClass|setupIMDataWithContext:|NO|MFObservedDouyinBaseDataControllerClass|v24@0:8@16|3|AwemeCore|MFObservedDouyinBaseSetupIMDataOffset
douyin-base|douyin-base-has-more|MFObservedDouyinBaseDataControllerClass|hasMoreChat|NO|MFObservedDouyinBaseDataControllerClass|B16@0:8|2|AwemeCore|MFObservedDouyinBaseHasMoreChatOffset
douyin-base|douyin-base-load-remaining|MFObservedDouyinBaseDataControllerClass|loadRemainingChatListWithCompletion:|NO|MFObservedDouyinBaseDataControllerClass|v24@0:8@?16|3|AwemeCore|MFObservedDouyinBaseLoadRemainingOffset
douyin-base|douyin-base-chat-array|MFObservedDouyinBaseDataControllerClass|chatArray|NO|MFObservedDouyinBaseDataControllerClass|@16@0:8|2|AwemeCore|MFObservedDouyinBaseChatArrayOffset
douyin-base|douyin-base-chat-dictionary|MFObservedDouyinBaseDataControllerClass|chatDict|NO|MFObservedDouyinBaseDataControllerClass|@16@0:8|2|AwemeCore|MFObservedDouyinBaseChatDictionaryOffset
douyin-base|douyin-base-finished-first-page|MFObservedDouyinBaseDataControllerClass|isFinishedLoadFirstPageData|NO|MFObservedDouyinBaseDataControllerClass|B16@0:8|2|AwemeCore|MFObservedDouyinBaseFinishedFirstPageOffset
douyin-base|douyin-base-chat-data-controller|MFObservedDouyinBaseDataControllerClass|chatDataController|NO|MFObservedDouyinBaseDataControllerClass|@16@0:8|2|AwemeCore|MFObservedDouyinBaseChatDataControllerOffset
douyin-refactor|douyin-refactor-load-remaining|MFObservedDouyinRefactorDataControllerClass|loadRemainingChatListWithCompletion:|NO|MFObservedDouyinRefactorDataControllerClass|v24@0:8@?16|3|AwemeCore|MFObservedDouyinRefactorLoadOffset
douyin-refactor|douyin-refactor-has-more|MFObservedDouyinRefactorDataControllerClass|hasMore|NO|MFObservedDouyinRefactorDataControllerClass|B16@0:8|2|AwemeCore|MFObservedDouyinRefactorHasMoreOffset
douyin-refactor|douyin-refactor-has-more-remote|MFObservedDouyinRefactorDataControllerClass|hasMoreRemoteChat|NO|MFObservedDouyinRefactorDataControllerClass|B16@0:8|2|AwemeCore|MFObservedDouyinRefactorHasMoreRemoteOffset
douyin-refactor|douyin-refactor-chat-count|MFObservedDouyinRefactorDataControllerClass|chatCount|NO|MFObservedDouyinRefactorDataControllerClass|q16@0:8|2|AwemeCore|MFObservedDouyinRefactorChatCountOffset
douyin-refactor|douyin-refactor-chat-data-manager|MFObservedDouyinRefactorDataControllerClass|chatDataManager|NO|MFObservedDouyinRefactorDataControllerClass|@16@0:8|2|AwemeCore|MFObservedDouyinRefactorChatDataManagerOffset
douyin-refactor|douyin-refactor-config|MFObservedDouyinRefactorDataControllerClass|config|NO|MFObservedDouyinRefactorDataControllerClass|@16@0:8|2|AwemeCore|MFObservedDouyinRefactorConfigOffset
douyin-route|douyin-convert-chat-model|MFObservedDouyinConversationUtilClass|awe_convertToChatModel:|YES|MFObservedDouyinConversationUtilClass|@24@0:8@16|3|AwemeCore|MFObservedDouyinConvertChatModelOffset
douyin-route|douyin-high-level-transfer|MFObservedDouyinHighLevelTransferClass|transferToMessageVCWithConversationID:conversationType:fromVC:extension:completion:|YES|MFObservedDouyinHighLevelTransferClass|v56@0:8@16Q24@32@40@?48|7|AwemeCore|MFObservedDouyinHighLevelTransferOffset
douyin-settled|douyin-message-conversation-id|MFObservedDouyinMessageController|msg_conversationID|NO|MFObservedDouyinMessageController|@16@0:8|2|AwemeCore|MFObservedDouyinConversationIDOffset
douyin-settled|douyin-message-conversation-short-id|MFObservedDouyinMessageController|msg_conversationShortID|NO|MFObservedDouyinMessageController|@16@0:8|2|AwemeCore|MFObservedDouyinShortIDOffset
MF_ABI189_ROWS

expected_contract_rows=78
actual_contract_rows=$(awk '
    {
        line = $0
        needle = "MFPlatformABI189AddContractRow(rows,"
        while ((position = index(line, needle)) > 0) {
            count += 1
            line = substr(line, position + length(needle))
        }
    }
    END { print count + 0 }
' "$MF_EXACT_TABLE_COMPACT")
[ "$actual_contract_rows" -eq "$expected_contract_rows" ] ||
    fail "exact ABI table must contain $expected_contract_rows rows (found $actual_contract_rows)"

for class_row in \
    'MFPlatformABI189AddClassRow(rows,@"douyin-settled",@"douyin-message-base-class",MFObservedDouyinChatController);' \
    'MFPlatformABI189AddClassRow(rows,@"douyin-settled",@"douyin-message-list-class",MFObservedDouyinMessageController);'
do
    count_exactly "$MF_EXACT_TABLE_COMPACT" "$class_row" 1 \
        "exact ABI class-only row is missing or duplicated: $class_row"
done
count_exactly "$MF_EXACT_TABLE_COMPACT" \
    'MFPlatformABI189AddClassRow(rows,' 2 \
    'exact ABI table must contain exactly two class-only rows'

# Capability 190 shadows the exact method descriptors without repeating their
# constants.  Parse active Objective-C structure, rather than relying on token
# order: the resolver and shadow log must both be in the actual descriptor
# loop and the class-only continuation must dominate them.
perl -0777 - "$MF_SOURCE" > "$MF_CAPABILITY_SHADOW_SOURCE" <<'MF_CAPABILITY_SHADOW_PERL'
use strict;
use warnings;

my $source = do { local $/; <> };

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
            } elsif (($directive eq q{ifdef} || $directive eq q{ifndef})) {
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
        my $next = $index + 1 < length($text) ? substr($text, $index + 1, 1) : q{};
        if ($character eq q{"} || $character eq q{'}) {
            my $quote = $character;
            substr($mask, $index, 1, q{ });
            $index += 1;
            while ($index < length($text)) {
                my $quoted = substr($text, $index, 1);
                substr($mask, $index, 1, q{ }) if $quoted ne qq{\n};
                if ($quoted eq chr(92)) {
                    $index += 1;
                    substr($mask, $index, 1, q{ }) if $index < length($text);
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
            while ($index < length($text) && substr($text, $index, 1) ne qq{\n}) {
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
                substr($mask, $index, 1, q{ }) if substr($text, $index, 1) ne qq{\n};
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

sub compact { my ($value) = @_; $value =~ s/\s+//g; return $value; }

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
        if ($character eq q{"} || $character eq q{'}) { $quote = $character; next; }
        $depth += 1 if $character =~ /[\(\[\{]/;
        $depth -= 1 if $character =~ /[\)\]\}]/;
        if ($character eq q{,} && $depth == 0) {
            push @arguments, substr($text, $start, $index - $start);
            $start = $index + 1;
        }
    }
    push @arguments, substr($text, $start);
    return map { compact($_) } @arguments;
}

my $active = mask_inactive_preprocessor($source);
my $mask = structural_mask($active);
my $method_start = index($active, '- (void)emitABI189Expectations');
my $method_end = index($active, '- (void)emitPropertiesForLookupClass:', $method_start);
die "capability shadow emitter method is missing\n" if $method_start < 0 || $method_end < 0;
my $method = substr($active, $method_start, $method_end - $method_start);
my $method_mask = substr($mask, $method_start, $method_end - $method_start);

$method_mask =~ /\bfor\s*\(\s*NSDictionary<NSString\s*\*,\s*id>\s*\*row\s+in\b/g ||
    die "descriptor loop is missing\n";
my $loop_start = $-[0];
my $loop_open = index($method_mask, q{(}, $loop_start);
my $loop_close = balanced_close($method_mask, $loop_open, q{(}, q{)});
my $loop_body_open = index($method_mask, "{", $loop_close);
my $loop_body_close = balanced_close($method_mask, $loop_body_open, "{", "}");
die "descriptor loop body is unbalanced\n" if $loop_close < 0 || $loop_body_open < 0 || $loop_body_close < 0;
my $loop_body = substr($method, $loop_body_open + 1, $loop_body_close - $loop_body_open - 1);
my $loop_mask = substr($method_mask, $loop_body_open + 1, $loop_body_close - $loop_body_open - 1);

$loop_body =~ /if\s*\(\s*\[\s*row\s*\[\s*\@"classOnly"\s*\]\s+boolValue\s*\]\s*\)/g ||
    die "class-only branch is missing from descriptor loop\n";
my $class_start = $-[0];
my $class_open = index($loop_mask, "{", $class_start);
my $class_close = balanced_close($loop_mask, $class_open, "{", "}");
die "class-only branch is unbalanced\n" if $class_open < 0 || $class_close < 0;
my $class_body = substr($loop_body, $class_open + 1, $class_close - $class_open - 1);
my $class_mask = substr($loop_mask, $class_open + 1, $class_close - $class_open - 1);
sub top_level_semicolon_statements {
    my ($mask) = @_;
    my @statements;
    my $brace_depth = 0;
    my $start = 0;
    for (my $index = 0; $index < length($mask); $index += 1) {
        my $character = substr($mask, $index, 1);
        $brace_depth += 1 if $character eq "{";
        $brace_depth -= 1 if $character eq "}";
        if ($character eq q{;} && $brace_depth == 0) {
            my $statement = substr($mask, $start, $index - $start + 1);
            $statement =~ s/^\s+|\s+$//g;
            push @statements, $statement if $statement ne q{};
            $start = $index + 1;
        }
    }
    return @statements;
}
my @class_top_level = top_level_semicolon_statements($class_mask);
die "class-only branch must end in an unconditional top-level continue\n"
    unless @class_top_level && $class_top_level[-1] =~ /^continue\s*;$/;
die "class-only branch must have no structured statement after top-level continue\n"
    unless $class_mask =~ /continue\s*;\s*\z/;

my @resolver_starts;
while ($method_mask =~ /\bMFABICapabilityResolve\s*\(/g) { push @resolver_starts, $-[0]; }
die "expected one executable capability resolver call, found " . scalar(@resolver_starts) . "\n"
    unless @resolver_starts == 1;
my $resolver_start = $resolver_starts[0];
die "resolver must be inside descriptor loop after class-only continuation\n"
    unless $resolver_start > $loop_body_open && $resolver_start < $loop_body_close &&
           $resolver_start > $loop_body_open + $class_close;
my $resolver_open = index($method_mask, q{(}, $resolver_start);
my $resolver_close = balanced_close($method_mask, $resolver_open, q{(}, q{)});
my @resolver_arguments = split_arguments(substr($method, $resolver_open + 1,
    $resolver_close - $resolver_open - 1));
my @expected_resolver = qw(className selectorName classMethod ownerName types arguments imageName MFABICapabilityImagePolicyExact offset NULL);
die "capability resolver arguments are not exact\n"
    unless "@resolver_arguments" eq "@expected_resolver";

my (@shadow_logs, @shadow_log_ranges);
while ($method_mask =~ /\bNSLog\s*\(/g) {
    my $start = $-[0];
    my $open = index($method_mask, q{(}, $start);
    my $close = balanced_close($method_mask, $open, q{(}, q{)});
    next if $close < 0;
    my $raw = substr($method, $start, $close - $start + 1);
    if ($raw =~ /abi-capability-190\s+event=shadow/) {
        push @shadow_logs, $raw;
        push @shadow_log_ranges, [$start, $close];
    }
}
die "expected one executable capability shadow log call, found " . scalar(@shadow_logs) . "\n"
    unless @shadow_logs == 1;
my ($shadow_start, $shadow_close) = @{$shadow_log_ranges[0]};
die "shadow log must be inside descriptor loop after class-only continuation\n"
    unless $shadow_start > $loop_body_open && $shadow_start < $loop_body_close &&
           $shadow_start > $loop_body_open + $class_close;
my $shadow_open = index($method_mask, q{(}, $shadow_start);
my @shadow_arguments = split_arguments(substr($method, $shadow_open + 1,
    $shadow_close - $shadow_open - 1));
my $shadow_format = shift @shadow_arguments;
die "shadow log must use the capability-190 shadow schema\n"
    unless $shadow_format =~ /abi-capability-190event=shadow/;
my @schema_keys = qw(class selector classMethod expectedOwner directOwner ownerNameMatches ownerIdentityMatches expectedTypes types typesMatch expectedArguments arguments argumentsMatch expectedImage image imagePolicy imageResolved imageMatches directImplementationPresent dispatchImplementationPresent directDispatchMatches diagnosticExpectedOffsetPresent diagnosticExpectedOffset offsetKnown offset offsetMatches admitted reason);
my @expected_shadow = ('self.platformIdentifier', 'phase', 'gate', map { 'capability[@"' . $_ . '"]' } @schema_keys);
die "shadow log context and resolver-owned field mapping are not exact\n"
    unless @shadow_arguments == @expected_shadow && "@shadow_arguments" eq "@expected_shadow";
for my $field (qw(offsetDiagnosticOnly=1 metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 resultConsumedByProduction=0 behaviorMutated=0)) {
    die "capability shadow log schema lacks $field\n" unless index($shadow_logs[0], $field) >= 0;
}
for my $forbidden (qw(identity= nickname= URL= content= avatarValue=)) {
    die "capability shadow log leaks forbidden value field $forbidden\n" if index($shadow_logs[0], $forbidden) >= 0;
}
while ($method =~ /\bcapability\s*\[\s*\@"[^"]+"\s*\]/g) {
    die "capability dictionary may only feed the single shadow log\n"
        unless $-[0] > $shadow_start && $-[0] < $shadow_close;
}
die "capability assignment must resolve directly, without admitted/result staging\n"
    unless $method =~ /NSDictionary<NSString\s*\*,\s*id>\s*\*capability\s*=\s*MFABICapabilityResolve\s*\(/s;

# The emitter is metadata/log-only independently of capability dataflow.
# Work from the active structural mask, enumerate every Objective-C message
# expression, and allow only the existing metadata/container reads.
for (my $index = 0; $index < length($method_mask); $index += 1) {
    next unless substr($method_mask, $index, 1) eq q{[};
    next if $index > 0 && substr($method_mask, $index - 1, 1) =~ /[A-Za-z0-9_]/;
    my $close = balanced_close($method_mask, $index, q{[}, q{]});
    next if $close < 0;
    my $expression = compact(substr($method, $index, $close - $index + 1));
    next if $expression =~ /^\[self\.platformIdentifierisEqualToString:\@"qq"\]$/;
    next if $expression =~ /^\[row\[\@"classOnly"\]boolValue\]$/;
    next if $expression =~ /^\[row\[\@"classMethod"\]boolValue\]$/;
    next if $expression =~ /^\[row\[\@"arguments"\]unsignedIntegerValue\]$/;
    next if $expression =~ /^\[snapshot\[\@"(?:classAvailable|methodAvailable|ownerMatches|typesMatch|argumentsMatch|imageMatches|offsetKnown|offsetRequired|offsetMatches|contract)"\]boolValue\]$/;
    next if $expression =~ /^\[snapshot\[\@"(?:arguments|offset)"\]unsignedLongLongValue\]$/;
    next if $expression =~ /^\[snapshot\[\@"arguments"\]unsignedIntegerValue\]$/;
    die "metadata-only capability emitter contains non-allowlisted message expression: $expression\n";
}

print "resolverCalls=1 shadowLogs=1 loopContained=1 classOnlyDominates=1\n";
MF_CAPABILITY_SHADOW_PERL

if ! grep -Fxq 'resolverCalls=1 shadowLogs=1 loopContained=1 classOnlyDominates=1' "$MF_CAPABILITY_SHADOW_SOURCE"; then
    fail 'capability shadow emitter must have one active, loop-contained resolver/log pair dominated by class-only continuation'
fi

qq_shadow_rows=$(awk '/MFPlatformABI189AddContractRow\(rows,/ && /@"QQ"/ { count += 1 } END { print count + 0 }' \
    "$MF_EXACT_TABLE")
douyin_shadow_rows=$(awk '/MFPlatformABI189AddContractRow\(rows,/ && /@"AwemeCore"/ { count += 1 } END { print count + 0 }' \
    "$MF_EXACT_TABLE")
[ "$qq_shadow_rows" -eq 29 ] ||
    fail "materialized production descriptors must expose 29 QQ method rows (found $qq_shadow_rows)"
[ "$douyin_shadow_rows" -eq 49 ] ||
    fail "materialized production descriptors must expose 49 Douyin method rows (found $douyin_shadow_rows)"

# The brief used stale readable labels.  Candidate 189 must follow the
# executable production contracts and never bind their offsets to these names.
for stale in \
    '@"currentSession"' \
    '@"collectionView:didSelectItemAtIndexPath:"' \
    '@"chatsDidUpdate:"' \
    '@"chatsDidUpdate:inserted:"' \
    '@"didLoadAll"'
do
    reject "$MF_EXACT_TABLE" "$stale" \
        "exact table binds an offset to stale selector: $stale"
done
reject "$MF_EXACT_TABLE" '@"AWEIMChatListDataControllerManager"' \
    'exact table binds manager offsets to a stale owner'

for forbidden in objc_msgSend method_invoke performSelector NSInvocation \
                 valueForKey object_getIvar class_getInstanceVariable; do
    reject "$MF_EXACT_TABLE" "$forbidden" \
        "production-bound exact table invokes or reads a receiver: $forbidden"
done

# Runtime observation is limited to public UIKit page/list state and Objective-C
# metadata. It owns no hook and reads no App version/build metadata.
for contract in \
    'UITableView.class' \
    'UICollectionView.class' \
    'tableView.visibleCells' \
    'collectionView.visibleCells' \
    'method_getTypeEncoding' \
    'method_getNumberOfArguments' \
    'method_getImplementation' \
    'dladdr' \
    'class_copyPropertyList' \
    'metadataOnly=1 privateInvocation=0 identityRead=0'
do
    contains "$MF_SOURCE" "$contract" \
        "bounded public metadata contract is missing: $contract"
done

for candidate in \
    'AIOBaseChatViewController' \
    'AIOC2CChatViewController' \
    'NTKernelAdapter.RecentContactService' \
    'AIOChatServiceModule.AIOChatService' \
    'AWEIMMessageTabViewController' \
    'AWEIMChatListViewController' \
    'AWEIMConversationViewController' \
    'AWEIMMessageListEnterChatInterface' \
    'AWEIMAvatarCacheManager'
do
    contains "$MF_SOURCE" "$candidate" \
        "measured static candidate is missing: $candidate"
done

# No App-private getter, identity/content read, transport, Dock mutation, or
# navigation action is legal in this first diagnostic package.
for forbidden in \
    objc_msgSend \
    performSelector \
    NSInvocation \
    valueForKey \
    object_getIvar \
    class_getInstanceVariable \
    internalUsername \
    messageContent \
    contentText \
    MFQuickReplyTransport \
    MFQuickReplySpringBoardStore \
    MFQuickSessionDockCoordinator \
    pushViewController \
    popViewController \
    presentViewController \
    dismissViewController \
    openURL \
    writeToFile
do
    reject "$MF_SOURCE" "$forbidden" \
        "metadata-only App probe contains forbidden behavior: $forbidden"
done

for forbidden in \
    'MFPlatformProbeOriginalViewDidAppear' \
    'MFPlatformProbeViewDidAppearHook' \
    'MFPlatformProbeViewDidAppearContract' \
    'method_setImplementation' \
    'MSHookMessageEx' \
    '@selector(viewDidAppear:)' \
    'CFBundleShortVersionString' \
    'CFBundleVersion' \
    'infoDictionary' \
    'version=' \
    'build='
do
    reject "$MF_SOURCE" "$forbidden" \
        "passive observer retains forbidden hook or version/build path: $forbidden"
done

contains "$MF_SOURCE" \
    'identityLogged=0 nicknameLogged=0 avatarBytesLogged=0 contentCaptured=0 navigationMutated=0' \
    "startup log must publish the full privacy and behavior boundary"
reject "$MF_SOURCE" '%p' \
    "probe must not log raw object addresses"

echo "MFPlatform conversation ABI diagnostic source tests passed"
