#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_SCANNER_HEADER="$MF_PROJECT_DIR/QuickReply/MFAccountScopeMetadataScanner.h"
MF_SCANNER_SOURCE="$MF_PROJECT_DIR/QuickReply/MFAccountScopeMetadataScanner.m"
MF_QQ_HEADER="$MF_PROJECT_DIR/QuickReply/MFQQAccountScopeMetadataProbe.h"
MF_QQ_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQAccountScopeMetadataProbe.m"
MF_DOUYIN_HEADER="$MF_PROJECT_DIR/QuickReply/MFDouyinAccountScopeMetadataProbe.h"
MF_DOUYIN_SOURCE="$MF_PROJECT_DIR/QuickReply/MFDouyinAccountScopeMetadataProbe.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_CONTROL="$MF_PROJECT_DIR/control"
MF_RUNNER="$MF_TEST_DIR/run.sh"
MF_PROTECTED_BASE=f887deaa4bb19cc7e344b1992ed1230237ac772b
MF_TASK_BASE=7a107ca30ac1af874e908d98969bad6fc8dbf69b
MF_START_SLICE=$(mktemp /private/tmp/mf-account-abi-191-start.XXXXXX)
MF_HOOK_SLICE=$(mktemp /private/tmp/mf-account-abi-191-hook.XXXXXX)
MF_TASK_ADDITIONS=$(mktemp /private/tmp/mf-account-abi-191-additions.XXXXXX)
MF_TASK_CHANGED=$(mktemp /private/tmp/mf-account-abi-191-task-changed.XXXXXX)
trap 'rm -f "$MF_START_SLICE" "$MF_HOOK_SLICE" "$MF_TASK_ADDITIONS" "$MF_TASK_CHANGED"' EXIT HUP INT TERM

fail() {
    echo "MFAccountScopeMetadata191 boundary source test failed: $1" >&2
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
    pattern=$2
    label=$3
    if grep -Eq -- "$pattern" "$file"; then
        fail "$label"
    fi
}

count_exactly() {
    file=$1
    needle=$2
    expected=$3
    label=$4
    actual=$(grep -Fc -- "$needle" "$file" || true)
    [ "$actual" -eq "$expected" ] ||
        fail "$label (expected $expected, found $actual)"
}

for file in \
    "$MF_RUNTIME" "$MF_SCANNER_HEADER" "$MF_SCANNER_SOURCE" \
    "$MF_QQ_HEADER" "$MF_QQ_SOURCE" \
    "$MF_DOUYIN_HEADER" "$MF_DOUYIN_SOURCE"; do
    [ -f "$file" ] || fail "required 191 source is missing: $file"
done

sed -n '/^- (void)start {$/,/^- (void)installHooksAttempt:/p' \
    "$MF_RUNTIME" > "$MF_START_SLICE"
sed -n '/^static void MFObservedViewDidAppearHook(UIViewController \*controller,$/,/^static void MFObservedQQCollectionSelectHook/p' \
    "$MF_RUNTIME" > "$MF_HOOK_SLICE"
[ -s "$MF_START_SLICE" ] || fail 'runtime start slice is missing'
[ -s "$MF_HOOK_SLICE" ] || fail 'central viewDidAppear hook slice is missing'

# RED gate: the existing main-thread lifecycle seam must reduce its UIKit
# receiver to bounded immutable metadata before either platform queue sees it.
contains "$MF_HOOK_SLICE" \
    'class_getName(object_getClass(controller))' \
    'controller Class result must be used only as the class_getName argument'
reject "$MF_HOOK_SLICE" '(^|[^[:alnum:]_])Class[[:space:]]+[[:alnum:]_]+' \
    'central hook must not retain the controller Class result in a variable'

for import in \
    '#import "MFQQAccountScopeMetadataProbe.h"' \
    '#import "MFDouyinAccountScopeMetadataProbe.h"'; do
    contains "$MF_RUNTIME" "$import" "runtime import is missing: $import"
done

if ! perl -0777 - "$MF_START_SLICE" <<'MF_START_ORDER_PERL'
use strict;
use warnings;

my $source = do { local $/; <> };
my @tokens = (
    'self.platform = platform;',
    'startPassiveForPlatform:self.platform];',
    'if (self.platform == MFQuickReplyPlatformQQ) {',
    '[[MFQQAccountScopeMetadataProbe sharedProbe] start];',
    '} else if (self.platform == MFQuickReplyPlatformDouyin) {',
    '[[MFDouyinAccountScopeMetadataProbe sharedProbe] start];',
);
my $cursor = -1;
for my $token (@tokens) {
    my $position = index($source, $token, $cursor + 1);
    die "runtime startup order is missing or inverted at: $token\n"
        if $position < 0;
    $cursor = $position;
}
MF_START_ORDER_PERL
then
    fail 'exact platform assignment/P1A/probe startup order differs'
fi
count_exactly "$MF_RUNTIME" '[[MFQQAccountScopeMetadataProbe sharedProbe] start];' 1 \
    'runtime must start the QQ probe once'
count_exactly "$MF_RUNTIME" '[[MFDouyinAccountScopeMetadataProbe sharedProbe] start];' 1 \
    'runtime must start the Douyin probe once'
reject "$MF_START_SLICE" 'MFQuickReplyPlatformWeChat|MFWeChat' \
    '191 startup must never enter WeChat'

if ! perl -0777 - "$MF_HOOK_SLICE" <<'MF_HOOK_ORDER_PERL'
use strict;
use warnings;

my $source = do { local $/; <> };
my @tokens = (
    'MFObservedOriginalViewDidAppear(controller, selector, animated);',
    'observeControllerDidAppear:controller];',
    'observeViewControllerDidAppear:controller];',
    'class_getName(object_getClass(controller))',
    'NSString *controllerClassName',
    'observeVisibleControllerClassName:controllerClassName];',
);
my $cursor = -1;
for my $token (@tokens) {
    my $position = index($source, $token, $cursor + 1);
    die "central lifecycle order is missing or inverted at: $token\n"
        if $position < 0;
    $cursor = $position;
}
MF_HOOK_ORDER_PERL
then
    fail 'original/runtime/P1A/metadata lifecycle order differs'
fi

count_exactly "$MF_HOOK_SLICE" 'object_getClass(controller)' 1 \
    'central hook must derive Class exactly once and only inline'
count_exactly "$MF_HOOK_SLICE" 'class_getName(object_getClass(controller))' 1 \
    'central hook must pass the sole Class result directly to class_getName'
contains "$MF_HOOK_SLICE" 'MFAccountScopeMetadataMaximumIdentifierBytes + 1' \
    'class-name C string must use a bounded overlength probe'
contains "$MF_HOOK_SLICE" 'controllerClassNameLength > 0' \
    'class-name UTF-8 bytes must be nonempty'
contains "$MF_HOOK_SLICE" 'controllerClassNameLength <= MFAccountScopeMetadataMaximumIdentifierBytes' \
    'class-name UTF-8 bytes must be capped at 256'
contains "$MF_HOOK_SLICE" 'initWithBytes:controllerClassNameBytes' \
    'class-name metadata must be copied into NSString'
contains "$MF_HOOK_SLICE" 'encoding:NSUTF8StringEncoding' \
    'class-name metadata must be validated as UTF-8'
contains "$MF_HOOK_SLICE" 'NSCharacterSet.controlCharacterSet' \
    'class-name metadata must reject Unicode controls'
contains "$MF_HOOK_SLICE" 'controllerClassName = [candidateClassName copy];' \
    'forwarded class-name metadata must be an immutable copy'
contains "$MF_HOOK_SLICE" 'if (runtime.platform == MFQuickReplyPlatformQQ) {' \
    'central hook must select only the current QQ probe'
contains "$MF_HOOK_SLICE" '} else if (runtime.platform == MFQuickReplyPlatformDouyin) {' \
    'central hook must select only the current Douyin probe'
count_exactly "$MF_HOOK_SLICE" 'observeVisibleControllerClassName:controllerClassName];' 2 \
    'central hook must forward the same bounded string to two exclusive branches'
reject "$MF_HOOK_SLICE" 'observeVisibleControllerClassName:[[:space:]]*(controller|controllerClass)[[:space:]]*\]' \
    'central hook must never forward a controller or Class pointer'
reject "$MF_HOOK_SLICE" 'dispatch_(async|sync)|dispatch_after|NSTimer|timerWith|retry' \
    'central hook must not queue, time, or retry metadata work'
reject "$MF_HOOK_SLICE" 'candidates\.count|candidateCount|MFAccountScopeMetadataScanResult|method_getImplementation|\bIMP\b' \
    'central hook must not consume scan results, candidates, or IMPs'

# The only UIViewController hook remains the pre-existing centralized seam.
count_exactly "$MF_RUNTIME" \
    'MSHookMessageEx(baseController, @selector(viewDidAppear:),' 1 \
    'UIViewController viewDidAppear hook count changed'
count_exactly "$MF_RUNTIME" \
    'static void MFObservedViewDidAppearHook(UIViewController *controller,' 2 \
    'central hook must have only one declaration and one definition'
reject "$MF_RUNTIME" '%hook[[:space:]]+UIViewController|%group[[:space:]]+.*Account|MFAccountScope.*Hook' \
    '191 integration must not add a hook function or Logos group'

git -C "$MF_PROJECT_DIR" diff --unified=0 "$MF_TASK_BASE" -- \
    QuickReply/MFPlatformQuickReplyRuntime.m |
    awk '/^\+\+\+/{next} /^\+/{print substr($0, 2)}' > "$MF_TASK_ADDITIONS"
reject "$MF_TASK_ADDITIONS" 'dispatch_after|NSTimer|timerWith|retry' \
    'Task 4 runtime additions must not add timers or retries'
reject "$MF_TASK_ADDITIONS" 'candidates\.count|candidateCount|MFAccountScopeMetadataScanResult|method_getImplementation|\bIMP\b' \
    'Task 4 runtime additions must not consume scan output or candidate implementations'
reject "$MF_TASK_ADDITIONS" 'snapshot|rebind|publish|Store|CFPreferences|Dock|activat(e|ion)|navigation|pushViewController' \
    'Task 4 runtime additions must not enter product behavior domains'
reject "$MF_TASK_ADDITIONS" 'CFBundleShortVersionString|CFBundleVersion|objectForInfoDictionaryKey' \
    'Task 4 runtime additions must not read App version/build metadata'
reject "$MF_TASK_ADDITIONS" '^static[[:space:]].*Hook|%hook|%group' \
    'Task 4 runtime additions must not define another hook'

for probe in "$MF_QQ_SOURCE" "$MF_DOUYIN_SOURCE"; do
    count_exactly "$probe" 'dispatch_queue_create(' 1 \
        'each platform probe must own exactly one queue'
    count_exactly "$probe" 'DISPATCH_QUEUE_SERIAL' 1 \
        'each platform probe queue must be serial'
    count_exactly "$probe" 'MFAccountScopeMetadataScanRuntime(' 1 \
        'each platform probe must have one full-scanner call site'
    contains "$probe" 'NSString *copiedClassName = [controllerClassName copy];' \
        'probe queue boundary must copy NSString metadata'
    contains "$probe" 'classNameData.length > MFAccountScopeMetadataMaximumIdentifierBytes' \
        'probe queue boundary must revalidate the 256-byte limit'
    reject "$probe" 'dispatch_after|NSTimer|timerWith|retry' \
        'platform probes must not add timers or retries'
    reject "$probe" 'dispatch_get_main_queue' \
        'full metadata scanner must not be scheduled on main'
    reject "$probe" 'UIViewController|\bClass\b|\bid\b' \
        'platform probe queue surface must remain value-only'
    reject "$probe" 'CFBundleShortVersionString|CFBundleVersion|objectForInfoDictionaryKey' \
        'platform probes must not read App version/build metadata'
    reject "$probe" 'CCHmac|CommonCrypto|kCCHmac|CFPreferences|publishSnapshot|publishClient|MFQuickReply.*Transport|MFQuickReply.*Store|MFQuickSessionDock|activateApplication|pushViewController|sendMessage|valueForKey|objc_msgSend|NSInvocation|performSelector|object_getIvar|method_invoke' \
        'platform probes must not cross privacy, value-read, or behavior boundaries'
done
count_exactly "$MF_SCANNER_SOURCE" 'MFAccountScopeMetadataScanRuntime(' 1 \
    'scanner must expose exactly one full scan implementation'
reject "$MF_SCANNER_SOURCE" 'dispatch_get_main_queue|dispatch_after|NSTimer|timerWith|retry' \
    'receiver-free scanner must not schedule main, timers, or retries'
reject "$MF_SCANNER_HEADER" 'UIViewController|\bClass\b|\bid\b' \
    'scanner public API must remain receiver-free'
reject "$MF_SCANNER_SOURCE" 'CCHmac|CommonCrypto|kCCHmac|CFPreferences|publishSnapshot|publishClient|MFQuickReply.*Transport|MFQuickReply.*Store|MFQuickSessionDock|activateApplication|pushViewController|sendMessage|valueForKey|objc_msgSend|NSInvocation|performSelector|object_getIvar|method_invoke' \
    'scanner must not cross privacy, receiver-read, or behavior boundaries'

for probe in "$MF_QQ_SOURCE" "$MF_DOUYIN_SOURCE"; do
    if ! perl -0777 - "$probe" <<'MF_TRIGGER_PERL'
use strict;
use warnings;

my $source = do { local $/; <> };
die "startup trigger semantics differ\n"
    unless $source =~ /executeScanForTrigger:@"startup"\s*triggerSource:@"startup-background-queue"\s*existingHookReused:NO/s;
die "account-surface trigger semantics differ\n"
    unless $source =~ /executeScanForTrigger:@"account-surface"\s*triggerSource:@"existing-platform-view-did-appear"\s*existingHookReused:YES/s;
MF_TRIGGER_PERL
    then
        fail 'startup/account-surface triggerSource or existingHookReused semantics differ'
    fi

    for event in candidate scan-summary; do
        line=$(grep -F "event=$event" "$probe" | head -n 1)
        [ -n "$line" ] || fail "account-abi-191 $event log is missing"
        for field in \
            'metadataOnly=1' 'mainThread=0' 'privateInvocation=0' \
            'receiverRead=0' 'getterInvoked=0' 'impCalled=0' 'kvcRead=0' \
            'ivarRead=0' 'objectValueRead=0' 'accountValueRead=0' \
            'accountValueLogged=0' 'uinRead=0' 'uinLogged=0' 'uidRead=0' \
            'uidLogged=0' 'nicknameRead=0' 'nicknameLogged=0' \
            'identityRead=0' 'identityLogged=0' 'hmacComputed=0' 'keyRead=0' \
            'secretCreated=0' 'scopeTokenComputed=0' 'scopeTokenLogged=0' \
            'opaqueHandleRead=0' 'opaqueHandleLogged=0' 'urlRead=0' \
            'urlLogged=0' 'pathRead=0' 'pathLogged=0' \
            'objectAddressLogged=0' 'impAddressLogged=0' 'contentCaptured=0' \
            'snapshotPublished=0' 'storeMutated=0' 'dockInteractionMutated=0' \
            'activationMutated=0' 'navigationMutated=0' 'transportMutated=0' \
            'newAccountScopeHookInstalled=0' 'hookInstallCountDelta=0' \
            'behaviorMutated=0'; do
            printf '%s\n' "$line" | grep -Fq -- "$field" ||
                fail "account-abi-191 $event log is missing exact field: $field"
        done
        printf '%s\n' "$line" | grep -Fq 'hookInstalled=' &&
            fail 'account-abi-191 logs must use scoped hook fields'
    done
done

reject "$MF_TWEAK" 'MFAccountScopeMetadata|MFQQAccountScopeMetadataProbe|MFDouyinAccountScopeMetadataProbe' \
    '191 units must not start from Tweak or WeChat startup'
for unit in "$MF_SCANNER_HEADER" "$MF_SCANNER_SOURCE" \
            "$MF_QQ_HEADER" "$MF_QQ_SOURCE" \
            "$MF_DOUYIN_HEADER" "$MF_DOUYIN_SOURCE"; do
    reject "$unit" 'MFWeChat|com\.tencent\.xin' \
        '191 units must remain absent from WeChat'
done

if ! git -C "$MF_PROJECT_DIR" diff --quiet "$MF_PROTECTED_BASE" -- \
    'QuickReply/MFQuickReplyTransport.*' \
    'QuickReply/MFPlatformQuickReplyTransport.*' \
    'QuickReply/MFQuickReplySpringBoardStore.*' \
    'QuickReply/MFQuickSessionDockCoordinator.*' \
    'QuickReply/MFQuickSessionDockView.*' \
    'QuickReply/MFWeChat*' \
    'QuickReply/MFQQQuickReplyAdapter*' \
    'QuickReply/MFDouyinQuickReplyAdapter*' \
    QuickReply/MFQuickReplyAvatarPipeline.inc \
    QuickReply/MFQuickReplyUnreadPipeline.inc \
    QuickReply/MFQuickReplyActivationPipeline.inc \
    SmallWindow Tweak.xm MFVersion.h; then
    git -C "$MF_PROJECT_DIR" diff --name-only "$MF_PROTECTED_BASE" -- \
        'QuickReply/MFQuickReplyTransport.*' \
        'QuickReply/MFPlatformQuickReplyTransport.*' \
        'QuickReply/MFQuickReplySpringBoardStore.*' \
        'QuickReply/MFQuickSessionDockCoordinator.*' \
        'QuickReply/MFQuickSessionDockView.*' \
        'QuickReply/MFWeChat*' \
        'QuickReply/MFQQQuickReplyAdapter*' \
        'QuickReply/MFDouyinQuickReplyAdapter*' \
        QuickReply/MFQuickReplyAvatarPipeline.inc \
        QuickReply/MFQuickReplyUnreadPipeline.inc \
        QuickReply/MFQuickReplyActivationPipeline.inc \
        SmallWindow Tweak.xm MFVersion.h >&2
    fail 'protected WeChat/SmallWindow/transport/Store/Dock/adapter domain changed'
fi

[ -f "$MF_CONTROL" ] || fail 'root control file is missing'
MF_CONTROL_VERSION=$(awk '$1 == "Version:" { print $2; exit }' "$MF_CONTROL")
case "$MF_CONTROL_VERSION" in
    0.8.8-190|0.8.8-191)
        ;;
    *)
        fail "Task 4 scope gate encountered an unsupported control version: $MF_CONTROL_VERSION"
        ;;
esac
(
    git -C "$MF_PROJECT_DIR" diff --name-only "$MF_TASK_BASE" --
    git -C "$MF_PROJECT_DIR" ls-files --others --exclude-standard
) | LC_ALL=C sort -u > "$MF_TASK_CHANGED"
while IFS= read -r changed; do
    case "$changed" in
        QuickReply/MFPlatformQuickReplyRuntime.m|\
        tests/MFAccountScopeMetadata191BoundarySourceTests.sh|\
        tests/run.sh)
            continue
            ;;
    esac
    if [ "$MF_CONTROL_VERSION" = '0.8.8-191' ]; then
        case "$changed" in
            control|\
            tests/MFWorkspaceOrientationCleanControlSourceTests.sh|\
            tests/MFBootstrapHandoff182SourceTests.sh|\
            tests/MFCrossAspectPresentation183SourceTests.sh|\
            tests/MFAtomicBootstrapReveal184SourceTests.sh|\
            tests/MFColdBootstrapHandoff185SourceTests.sh|\
            tests/MFApplicationUnderlayBootstrap186SourceTests.sh|\
            docs/evidence/191_ACCOUNT_SCOPE_METADATA_DISCOVERY.md)
                continue
                ;;
        esac
    fi
    fail "file outside the Task 4/later-191 compatibility allowlist changed: $changed"
done < "$MF_TASK_CHANGED"

count_exactly "$MF_RUNNER" 'MFAccountScopeMetadata191BoundarySourceTests.sh' 1 \
    '191 boundary suite runner membership must be exactly one'

echo 'MFAccountScopeMetadata191 boundary source tests passed'
