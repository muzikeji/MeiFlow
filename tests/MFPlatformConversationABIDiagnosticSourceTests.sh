#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFPlatformConversationABIDiagnosticProbe.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFPlatformConversationABIDiagnosticProbe.m"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_EXACT_TABLE=$(mktemp /private/tmp/mf-platform-abi-189-table.XXXXXX)
MF_EXACT_TABLE_COMPACT=$(mktemp /private/tmp/mf-platform-abi-189-table-compact.XXXXXX)
MF_PRODUCTION=$(mktemp /private/tmp/mf-platform-abi-189-production.XXXXXX)
MF_PRODUCTION_WITHOUT_TABLE=$(mktemp /private/tmp/mf-platform-abi-189-production-without-table.XXXXXX)
MF_PRODUCTION_COMPACT=$(mktemp /private/tmp/mf-platform-abi-189-production-compact.XXXXXX)
trap 'rm -f "$MF_EXACT_TABLE" "$MF_EXACT_TABLE_COMPACT" "$MF_PRODUCTION" "$MF_PRODUCTION_WITHOUT_TABLE" "$MF_PRODUCTION_COMPACT"' EXIT HUP INT TERM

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
    'QuickReply/MFPlatformConversationABIDiagnosticProbe.m' \
    'passive ABI observer is not compiled'
[ "$(grep -Fc 'QuickReply/MFPlatformConversationABIDiagnosticProbe.m' "$MF_MAKEFILE")" -eq 1 ] ||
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

# Candidate 189 exact rows are defined beside the unchanged production
# constants and consumed exactly once by the passive metadata observer.  The
# table builder owns no receiver and the helper is the only exact extractor.
contains "$MF_SOURCE" '#import "MFABIContractMetadata.h"' \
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
    "$MF_RUNTIME" > "$MF_EXACT_TABLE"
[ -s "$MF_EXACT_TABLE" ] || fail 'production-bound exact ABI table is missing'
tr -d '[:space:]' < "$MF_EXACT_TABLE" > "$MF_EXACT_TABLE_COMPACT"
sh "$MF_TEST_DIR/materialize_local_includes.sh" "$MF_RUNTIME" \
    > "$MF_PRODUCTION"
sed '/^NSArray<NSDictionary<NSString \*, id> \*> \*$/,/^}/d' \
    "$MF_PRODUCTION" > "$MF_PRODUCTION_WITHOUT_TABLE"
tr -d '[:space:]' < "$MF_PRODUCTION_WITHOUT_TABLE" \
    > "$MF_PRODUCTION_COMPACT"

assert_production_grounding() {
    gate=$1
    class_name=$2
    selector_name=$3
    class_method=$4
    types=$5
    image=$6
    offset=$7
    awk -v gate="$gate" -v className="$class_name" \
        -v selector="@\"$selector_name\"" -v classMethod="$class_method" \
        -v types="@\"$types\"" -v image="@\"$image\"" \
        -v offset="$offset" '
        {
            source = source $0
        }
        END {
            classOccurrences = 0
            classRemainder = source
            while ((classPosition = index(classRemainder, className)) > 0) {
                classOccurrences += 1
                classRemainder = substr(classRemainder,
                    classPosition + length(className))
            }
            if (classOccurrences < 2) exit 1

            remainder = source
            consumed = 0
            while ((position = index(remainder, offset)) > 0) {
                absolute = consumed + position
                start = absolute > 1800 ? absolute - 1800 : 1
                window = substr(source, start, 3600)
                selectorGrounded = index(window, selector) > 0
                imageGrounded = index(window, image) > 0
                cTypes = substr(types, 2)
                typeGrounded = index(window, types) > 0 ||
                    index(window, cTypes) > 0
                if (!typeGrounded && types == "@\"@16@0:8\"") {
                    typeGrounded = index(window,
                        "MFObservedInvokeObjectGetter(") > 0 ||
                        index(window,
                        "MFObservedInvokeClassObjectGetter(") > 0
                }
                if (!typeGrounded && types == "@\"@?16@0:8\"") {
                    typeGrounded = index(window,
                        "MFObservedInvokeBlockGetter(") > 0
                }
                if (!typeGrounded && types == "@\"B16@0:8\"") {
                    typeGrounded = index(window,
                        "MFObservedInvokeBoolGetter(") > 0
                }
                if (!typeGrounded && types == "@\"Q16@0:8\"") {
                    typeGrounded = index(window,
                        "MFObservedInvokeUnsignedIntegerGetter(") > 0 ||
                        index(window,
                        "MFObservedInvokeUnsignedIntegerGetterWithTypes(") > 0
                }
                classMethodGrounded = classMethod == "NO" ||
                    index(window, "MFObservedInvokeClassObjectGetter(") > 0 ||
                    index(window, "object_getClass(") > 0 ||
                    index(window, "MetaClass") > 0 ||
                    index(window, "metaClass") > 0
                if (selectorGrounded && imageGrounded && typeGrounded &&
                    classMethodGrounded) {
                    found = 1
                    break
                }
                consumed = absolute
                remainder = substr(source, absolute + length(offset))
            }
            if (!found) exit 1
        }
    ' "$MF_PRODUCTION_COMPACT" ||
        fail "diagnostic expectation is not grounded in its production call site: $gate"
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

while IFS='|' read -r phase gate class_name selector_name class_method \
        owner_name types arguments image offset; do
    [ -n "$phase" ] || continue
    assert_exact_row "$phase" "$gate" "$class_name" "$selector_name" \
        "$class_method" "$owner_name" "$types" "$arguments" "$image" \
        "$offset"
    assert_production_grounding "$gate" "$class_name" "$selector_name" \
        "$class_method" "$types" "$image" "$offset"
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

# The brief used stale readable labels.  Candidate 189 must follow the
# executable production contracts and never bind their offsets to these names.
for stale in \
    '@"currentSession"' \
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
