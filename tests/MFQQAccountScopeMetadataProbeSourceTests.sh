#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFQQAccountScopeMetadataProbe.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQAccountScopeMetadataProbe.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_RUNNER="$MF_TEST_DIR/run.sh"
MF_PREPROCESSED=$(mktemp /private/tmp/mf-qq-account-abi-191.XXXXXX)
trap 'rm -f "$MF_PREPROCESSED"' EXIT HUP INT TERM

fail() {
    echo "MFQQ account metadata probe source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

reject() {
    if grep -Eq -- "$2" "$1"; then
        fail "$3"
    fi
}

count() {
    actual=$(grep -Fc -- "$2" "$1" || true)
    [ "$actual" -eq "$3" ] || fail "$4 (expected $3, found $actual)"
}

exact_schema() {
    line=$1
    expected=$2
    actual=$(printf '%s\n' "$line" | perl -ne 'while (/([A-Za-z][A-Za-z0-9]*)=/g) { print "$1\n"; }')
    [ "$actual" = "$(printf '%s\n' "$expected" | tr ' ' '\n')" ] ||
        fail "log schema key order/set differs for $3"
}

[ -f "$MF_HEADER" ] || fail 'QQ probe header is missing'
[ -f "$MF_SOURCE" ] || fail 'QQ probe source is missing'

xcrun --sdk iphoneos clang -E -P -fblocks -I"$MF_PROJECT_DIR" \
    "$MF_SOURCE" > "$MF_PREPROCESSED"
[ -s "$MF_PREPROCESSED" ] || fail 'QQ probe preprocessing produced no translation unit'

require "$MF_HEADER" '@interface MFQQAccountScopeMetadataProbe : NSObject' 'public QQ probe class is missing'
require "$MF_HEADER" '+ (instancetype)sharedProbe;' 'singleton API is missing'
require "$MF_HEADER" '- (void)start;' 'start API is missing'
require "$MF_HEADER" '- (void)observeVisibleControllerClassName:(NSString *)controllerClassName;' 'bounded class-name API is missing'
require "$MF_HEADER" 'MFQQAccountScope191Configuration(void);' 'QQ configuration API is missing'
reject "$MF_HEADER" 'UIViewController|\bid\b|\bClass\b' 'public QQ probe API must not admit native objects'

if ! perl -0777 - "$MF_SOURCE" <<'MF_QQ_CONFIGURATION_PERL'
use strict;
use warnings;

my $source = do { local $/; <> };
my $signature = 'MFAccountScopeMetadataScanConfiguration *MFQQAccountScope191Configuration(void)';
my $function_start = index($source, $signature);
die "missing exported QQ configuration function\n" if $function_start < 0;
my $body_open = index($source, '{', $function_start + length($signature));
die "missing QQ configuration function body\n" if $body_open < 0;
my $depth = 0;
my $body_close = -1;
for (my $index = $body_open; $index < length($source); $index++) {
    my $character = substr($source, $index, 1);
    $depth += 1 if $character eq '{';
    $depth -= 1 if $character eq '}';
    if ($depth == 0) {
        $body_close = $index;
        last;
    }
}
die "unterminated QQ configuration function body\n" if $body_close < 0;
my $body = substr($source, $body_open + 1, $body_close - $body_open - 1);
my @assigned = $body =~ /(configuration\s*=\s*\[\[MFAccountScopeMetadataScanConfiguration\s+alloc\]\s*initWithPlatformIdentifier:@"qq".*?\]\]\];)/sg;
die "QQ configuration function must assign exactly one QQ initializer\n"
    unless scalar(@assigned) == 1;
my $expression = $assigned[0];

my %expected = (
    ownerDiscoveryTokens => [qw(account profile passport login auth authentication authorization identity user manager service center context current active default)],
    strongAccountAnchorTokens => [qw(account profile passport login auth authentication authorization identity)],
    currentTokens => [qw(current active self local default)],
    loginTokens => [qw(login signin signon authorize authorization)],
    logoutTokens => [qw(logout signout logoff)],
    switchTokens => [qw(switch change changed update updated replace replaced)],
    conversationExclusionTokens => [qw(peer contact conversation chat message session)],
);

my @labels = $expression =~ /^\s*([A-Za-z][A-Za-z0-9]*):\[NSSet setWithArray:@\[/mg;
die "QQ configuration has unexpected named token-set arguments\n"
    unless join(q{ }, @labels) eq join(q{ }, qw(ownerDiscoveryTokens strongAccountAnchorTokens currentTokens loginTokens logoutTokens switchTokens conversationExclusionTokens));
die "QQ configuration must contain exactly seven token-set collections\n"
    unless scalar(() = $expression =~ /\[NSSet setWithArray:@\[/g) == 7;
die "QQ configuration must not contain hidden candidate arrays\n"
    unless scalar(() = $expression =~ /@\[/g) == 7;
die "QQ configuration must not contain selector/class/property candidate collections\n"
    if $expression =~ /selector|candidate|class|property/i;

for my $label (keys %expected) {
    my @sets = $expression =~ /\b\Q$label\E:\[NSSet setWithArray:@\[(.*?)\]\]/sg;
    die "QQ configuration must define $label exactly once\n" unless scalar(@sets) == 1;
    my @actual = sort $sets[0] =~ /@\"([^\"]+)\"/g;
    my @wanted = sort @{$expected{$label}};
    die "QQ configuration token set differs for $label\n"
        unless join(q{\0}, @actual) eq join(q{\0}, @wanted);
}
MF_QQ_CONFIGURATION_PERL
then
    fail 'QQ configuration must use exactly the seven closed token sets'
fi
reject "$MF_SOURCE" 'MF.*Douyin|Aweme|CFBundleShortVersionString|CFBundleVersion|bundleIdentifier|extensionProcess' 'QQ probe must not use unrelated platform or bundle/version admission'

for contract in \
    'MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformQQ)' \
    'if (!MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformQQ)) {' \
    'com.xcode.meiflow.account-abi-191.qq' \
    'MFQQAccountScope191MaximumSurfaceScans = 4' \
    'MFQQAccountScope191MaximumObservedControllerClasses = 24' \
    'processSequence = 1' \
    'MFAccountScopeMetadataScanRuntime(MFQQAccountScope191Configuration())' \
    'MFAccountScopeMetadataIdentifierLooksLikeAccountSurface' \
    'duplicate-surface' \
    'surface-not-relevant' \
    'observed-class-limit' \
    'surface-scan-limit' \
    'startup-background-queue' \
    'existing-platform-view-did-appear'; do
    require "$MF_SOURCE" "$contract" "QQ probe contract is missing: $contract"
done
count "$MF_SOURCE" 'dispatch_queue_create(' 1 'QQ probe must own one serial queue'
count "$MF_SOURCE" 'startupScanScheduled = YES;' 1 'startup must schedule exactly once'
reject "$MF_SOURCE" 'dispatch_after|NSTimer|timerWith|addObserver:|MSHookMessageEx|class_addMethod|method_setImplementation' 'QQ probe must not add timers, observers, or hooks'
reject "$MF_SOURCE" 'dispatch_get_main_queue' 'QQ scanner must not execute on the main queue'
reject "$MF_SOURCE" 'CCHmac|CFPreferences|publishSnapshot|publishClient|openDock|activateApplication|pushViewController|sendMessage' 'QQ probe must not cross behavior boundaries'
reject "$MF_SOURCE" 'objc_msgSend|NSInvocation|performSelector|valueForKey|object_getIvar|method_invoke' 'QQ probe must not invoke private values'
reject "$MF_SOURCE" 'UIViewController|\bClass\b|\bid\b' 'QQ queue path must not receive UIKit or native objects'

require "$MF_SOURCE" 'NSString *copiedClassName = [controllerClassName copy];' 'main boundary must copy class name only'
require "$MF_SOURCE" 'classNameData.length > MFAccountScopeMetadataMaximumIdentifierBytes' 'class name must be byte bounded before queueing'
require "$MF_SOURCE" 'dispatch_async(self.scanQueue' 'QQ probe must schedule work on its serial queue'
if ! perl -0777 - "$MF_SOURCE" <<'MF_QQ_HOST_GATE_PERL'
use strict;
use warnings;

my $source = do { local $/; <> };
sub require_match {
    my ($pattern, $label) = @_;
    $source =~ /$pattern/s or die "$label\n";
}

require_match(
    qr/- \(void\)start \{[\s\S]*?if \(!MFQuickReplyCurrentProcessMatchesPlatform\(MFQuickReplyPlatformQQ\)\) \{\s*return;\s*\}\s*dispatch_async\(self\.scanQueue[\s\S]*?if \(!MFQuickReplyCurrentProcessMatchesPlatform\(MFQuickReplyPlatformQQ\)\) \{\s*return;\s*\}[\s\S]*?self\.started = YES;/,
    'start must host-gate before queueing and state mutation'
);
require_match(
    qr/- \(void\)observeVisibleControllerClassName:[\s\S]*?if \(!MFQuickReplyCurrentProcessMatchesPlatform\(MFQuickReplyPlatformQQ\)\) \{\s*return;\s*\}[\s\S]*?dispatch_async\(self\.scanQueue[\s\S]*?if \(!MFQuickReplyCurrentProcessMatchesPlatform\(MFQuickReplyPlatformQQ\)\) \{\s*return;\s*\}[\s\S]*?\[self\.observedControllerClassNames addObject:/,
    'surface observation must host-gate before queueing and state mutation'
);
require_match(
    qr/- \(void\)executeScanForTrigger:[\s\S]*?if \(!MFQuickReplyCurrentProcessMatchesPlatform\(MFQuickReplyPlatformQQ\)\) \{\s*return;\s*\}[\s\S]*?self\.scanSequence \+= 1;[\s\S]*?MFAccountScopeMetadataScanRuntime/,
    'scan must host-gate before sequence mutation and runtime scan'
);
MF_QQ_HOST_GATE_PERL
then
    fail 'exact QQ host gate must precede every queue schedule, scan, and state mutation'
fi

require "$MF_SOURCE" 'event=candidate platform=qq processSequence=' 'candidate row schema is missing'
require "$MF_SOURCE" 'event=scan-summary platform=qq processSequence=' 'summary row schema is missing'
for field in \
    'accountValueLogged=0' 'uinRead=0' 'uinLogged=0' 'uidRead=0' 'uidLogged=0' \
    'nicknameRead=0' 'nicknameLogged=0' 'identityRead=0' 'identityLogged=0' \
    'hmacComputed=0' 'keyRead=0' 'secretCreated=0' 'scopeTokenComputed=0' \
    'scopeTokenLogged=0' 'opaqueHandleRead=0' 'opaqueHandleLogged=0' 'urlRead=0' \
    'urlLogged=0' 'pathRead=0' 'pathLogged=0' 'objectAddressLogged=0' \
    'impAddressLogged=0' 'contentCaptured=0' 'snapshotPublished=0' 'storeMutated=0' \
    'dockInteractionMutated=0' 'activationMutated=0' 'navigationMutated=0' \
    'transportMutated=0' 'newAccountScopeHookInstalled=0' 'hookInstallCountDelta=0' \
    'behaviorMutated=0' 'metadataOnly=1' 'privateInvocation=0' 'receiverRead=0' \
    'getterInvoked=0' 'impCalled=0' 'kvcRead=0' 'ivarRead=0' 'objectValueRead=0' \
    'accountValueRead=0'; do
    require "$MF_SOURCE" "$field" "exact privacy/mutation zero field is missing: $field"
done
require "$MF_SOURCE" 'offsetDiagnosticOnly=1' 'candidate offset diagnostic contract is missing'
require "$MF_SOURCE" 'mainThread=0' 'background-thread evidence field is missing'
require "$MF_SOURCE" 'existingHookReused:NO' 'startup hook-reuse field is missing'
require "$MF_SOURCE" 'existingHookReused:YES' 'surface hook-reuse field is missing'
reject "$MF_SOURCE" 'hookInstalled=' 'QQ probe must use the closed hook-reuse field'
require "$MF_SOURCE" 'mach_continuous_time' 'scan duration must use continuous time'
require "$MF_SOURCE" 'mach_timebase_info' 'scan duration needs timebase conversion'
require "$MF_SOURCE" 'result.truncated || result.unresolvedImageCount > 0' 'truncation and unresolved ownership must be evidence-incomplete'
require "$MF_SOURCE" 'if (![reason isEqualToString:@"no-candidate"]) {' 'valid scanner terminal reasons must be preserved'
if ! perl -0777 - "$MF_SOURCE" <<'MF_QQ_TERMINAL_REASON_PERL'
use strict;
use warnings;

my $source = do { local $/; <> };
my ($method) = $source =~ /(static NSString \*MFQQAccountScope191TerminalReason\(.*?^})/ms;
die "missing terminal-reason helper\n" unless defined $method;
die "terminal-reason helper must preserve non-no-candidate scanner tokens\n"
    unless $method =~ /if \(!\[reason isEqualToString:@\"no-candidate\"\]\) \{\s*return reason;\s*\}/s;

sub normalized_reason {
    my ($reason, $truncated, $unresolved) = @_;
    return $reason if $reason ne 'no-candidate';
    return 'image-ownership-unresolved' if $unresolved;
    return 'result-limit' if $truncated;
    return $reason;
}
for my $limit (qw(runtime-class-limit owner-class-limit method-limit property-limit result-limit)) {
    die "terminal limit normalized incorrectly: $limit\n"
        unless normalized_reason($limit, 1, 0) eq $limit &&
            normalized_reason($limit, 1, 1) eq $limit;
}
MF_QQ_TERMINAL_REASON_PERL
then
    fail 'valid scanner terminal-limit tokens must be preserved without cross-normalization'
fi

candidate_line=$(grep -F 'event=candidate platform=qq processSequence=' "$MF_SOURCE")
summary_line=$(grep -F 'event=scan-summary platform=qq processSequence=' "$MF_SOURCE")
exact_schema "$candidate_line" 'event platform processSequence scan trigger triggerSource existingHookReused category memberKind ruleVersion class member directOwner ownerIdentityMatchesScannedClass types arguments propertyAttributes ownerImage implementationImage ownerImageOrigin implementationImageOrigin offsetKnown offset offsetDiagnosticOnly strongAccountAnchorMatched memberStrongAccountAnchorMatched derivedCurrentUserSubjectMatched genericContainerOnly conversationExcluded getterShapeMatched transitionNameMatched classificationRuleMatched metadataOnly mainThread privateInvocation receiverRead getterInvoked impCalled kvcRead ivarRead objectValueRead accountValueRead accountValueLogged uinRead uinLogged uidRead uidLogged nicknameRead nicknameLogged identityRead identityLogged hmacComputed keyRead secretCreated scopeTokenComputed scopeTokenLogged opaqueHandleRead opaqueHandleLogged urlRead urlLogged pathRead pathLogged objectAddressLogged impAddressLogged contentCaptured snapshotPublished storeMutated dockInteractionMutated activationMutated navigationMutated transportMutated newAccountScopeHookInstalled hookInstallCountDelta behaviorMutated' 'candidate'
exact_schema "$summary_line" 'event platform processSequence scan trigger triggerSource existingHookReused executed reason ruleVersion runtimeClasses ownerClasses scannedClasses methods properties candidates accountValue currentAccount login logout switch conversationExcluded appOwnedImages externalImages unresolvedImages truncated evidenceComplete durationMs mainThread runtimeClassLimit ownerClassLimit methodLimit propertyLimit resultLimit surfaceScanLimit observedClassLimit metadataOnly privateInvocation receiverRead getterInvoked impCalled kvcRead ivarRead objectValueRead accountValueRead accountValueLogged uinRead uinLogged uidRead uidLogged nicknameRead nicknameLogged identityRead identityLogged hmacComputed keyRead secretCreated scopeTokenComputed scopeTokenLogged opaqueHandleRead opaqueHandleLogged urlRead urlLogged pathRead pathLogged objectAddressLogged impAddressLogged contentCaptured snapshotPublished storeMutated dockInteractionMutated activationMutated navigationMutated transportMutated newAccountScopeHookInstalled hookInstallCountDelta behaviorMutated' 'scan-summary'

count "$MF_MAKEFILE" 'QuickReply/MFQQAccountScopeMetadataProbe.m' 1 'QQ probe Makefile membership must be exactly one'
count "$MF_RUNNER" 'MFQQAccountScopeMetadataProbeSourceTests.sh' 1 'QQ source test runner membership must be exactly one'

echo 'MFQQ account metadata probe source tests passed'
