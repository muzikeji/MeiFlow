#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_ADAPTER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"
MF_CONNECTOR_H="$MF_PROJECT_DIR/QuickReply/MFWeChatExistingSurfaceConnector.h"
MF_CONNECTOR_M="$MF_PROJECT_DIR/QuickReply/MFWeChatExistingSurfaceConnector.m"
MF_PROBE_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatStableIdentityProbe.h"
MF_PROBE="$MF_PROJECT_DIR/QuickReply/MFWeChatStableIdentityProbe.m"

fail() {
    echo "MFWeChat stable-identity diagnostic source test failed: $1" >&2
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

contains "$MF_MAKEFILE" 'QuickReply/MFWeChatStableIdentityProbe.m' \
    'the exact stable-identity probe must remain linked for adapter-local identity matching'
contains "$MF_PROBE" '#import "MFQuickReplyPlatform.h"' \
    'stable-identity probe must import centralized platform identity'
contains "$MF_PROBE" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    'stable-identity probe must use centralized platform process identity'
contains "$MF_PROBE" 'MFQuickReplyPlatformWeChat' \
    'stable-identity probe must request exact WeChat process identity'
for obsolete in MFWeChatStableIdentityProbeBundleIdentifier \
                MFWeChatStableIdentityProbeVersion \
                MFWeChatStableIdentityProbeBuild \
                CFBundleShortVersionString CFBundleVersion 8.0.75; do
    excludes "$MF_PROBE" "$obsolete" \
        "stable-identity probe must not retain version admission token $obsolete"
done
excludes "$MF_PROBE_HEADER" 'Version-pinned' \
    'stable-identity header must describe capability admission'
excludes "$MF_PROBE_HEADER" 'exact version/ABI' \
    'stable-identity header must not direct future App-version admission'
excludes "$MF_MAKEFILE" 'QuickReply/MFQuickReplyPersistentStore.m' \
    'the retired WeChat-owned session store must not be restored'
contains "$MF_ADAPTER" '#import "MFWeChatStableIdentityProbe.h"' \
    'only the WeChat adapter should consume the stable-identity probe'
contains "$MF_ADAPTER" 'keyByStableIdentityToken' \
    'stable identity must map replacement CContact objects to one session key'
contains "$MF_ADAPTER" \
    'key = self.keyByStableIdentityToken[stableIdentityToken];' \
    'ingestion must reuse the existing key before allocating a UUID handle'
contains "$MF_ADAPTER" \
    'self.keyByStableIdentityToken[stableIdentityToken] = key;' \
    'the accepted stable token must be registered without leaving the adapter'
contains "$MF_ADAPTER" \
    'strongSelf.keyByStableIdentityToken[stableIdentityToken] = key;' \
    'full inventory rebind must converge on the same stable key map'
contains "$MF_ADAPTER" 'MFWeChatProbeStableIdentity(leftContact)' \
    'the adapter must compare both current-generation contacts'
contains "$MF_ADAPTER" 'affectsAdmission=1 affectsAcceptance=1 anchorMutated=0 activeKeyMutated=0' \
    'exact stable identity must participate in current and settled contact equivalence'
contains "$MF_ADAPTER" 'quick-reply-activation-anchor event=preflight' \
    'candidate 31 must expose the current-generation anchor gate'
contains "$MF_ADAPTER" 'targetContactPresent=%d currentContactPresent=%d' \
    'anchor diagnostics must distinguish target and current weak anchors'
contains "$MF_ADAPTER" 'targetResolutionApplied=%d currentResolutionApplied=%d targetLocalRetention=%d currentLocalRetention=%d' \
    'anchor preflight must distinguish ephemeral resolved target and current contacts'
contains "$MF_ADAPTER" 'behaviorMutated=%d identityLogged=0 usernameLogged=0 nicknameLogged=0' \
    'anchor preflight must disclose local admission changes without exposing identity'
contains "$MF_ADAPTER" 'quick-reply-activation-anchor event=reresolution' \
    'missing weak anchors need an on-demand resolver boundary'
contains "$MF_ADAPTER" 'GetSessionByUserName:' \
    'the resolver diagnostic must use the existing current-generation session proxy'
contains "$MF_ADAPTER" 'self.enumeratedSessionManagerProxy;' \
    'the resolver diagnostic must use the session manager instead of the Push manager'
contains "$MF_ADAPTER" 'logicManagerUsedForResolution=0' \
    'candidate 32 must make the corrected proxy boundary explicit'
contains "$MF_ADAPTER" 'targetResultApplied=%d currentResultApplied=%d resultApplied=%d targetLocalRetention=%d currentLocalRetention=%d anchorMutated=0 navigationMutated=0' \
    'candidate 35 must apply exact target and current contacts symmetrically as ephemeral activation values'
excludes "$MF_ADAPTER" '[self.keyToObject setObject:targetContact' \
    'ephemeral target resolution must not mutate the weak native-anchor map'
excludes "$MF_ADAPTER" '[self.keyToObject setObject:currentContact' \
    'ephemeral current resolution must not mutate the weak native-anchor map'
contains "$MF_CONNECTOR_H" 'MFWeChatExistingSurfaceContactIdentityMatcher' \
    'the connector needs a boolean-only adapter identity boundary'
contains "$MF_CONNECTOR_M" 'topContactIdentityContract=%d topContactIdentityMatches=%d topContactEquivalent=%d identityAffectsAcceptance=1' \
    'settled acceptance must allow pointer or exact stable target identity without logging identity values'
contains "$MF_CONNECTOR_M" 'currentContactEquivalent=%d identityAffectsAdmission=1' \
    'chat admission must allow pointer or exact stable current identity'
contains "$MF_CONNECTOR_M" 'settledTopContactEquivalent && !settledTopContactException' \
    'candidate 35 must accept pointer or exact stable target identity at settlement'
contains "$MF_CONNECTOR_M" 'currentObservationAffectsAdmission=0' \
    'released historical passive contact pointers must remain diagnostic-only'
excludes "$MF_CONNECTOR_M" 'MFWeChatProbeStableIdentity' \
    'the connector must not invoke or own the private identity probe'
excludes "$MF_CONNECTOR_M" 'diagnosticHMACToken' \
    'stable tokens must not cross the adapter boundary'
contains "$MF_PROBE" 'MFWeChatStableIdentityProbeExpectedImageOffset' \
    'the private getter must remain image-offset pinned'
contains "$MF_PROBE" 'MFWeChatStableIdentityProbeExpectedTypes' \
    'the private getter ABI must remain exact'
contains "$MF_PROBE" 'CCHmac(kCCHmacAlgSHA256' \
    'raw internal identity must be converted before leaving the probe'
contains "$MF_ADAPTER" 'identityLogged=0 usernameLogged=0 nicknameLogged=0' \
    'diagnostics must not log contact identity values'

echo "MFWeChat stable-identity source boundary tests passed"
