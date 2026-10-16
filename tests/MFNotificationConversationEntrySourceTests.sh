#!/bin/sh
set -eu
# The three ways a notification opens or marks a conversation (pull-down,
# barrage tap, background publication) share one lookup (0.8.8-424); before,
# each kept its own platform branches and only some had the Douyin fallback.
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
NOTIFICATION="$MF_ROOT/SmallWindow/Interaction/MFNotificationSmallWindowController.m"
PRESENTER="$MF_ROOT/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
python3 - "$NOTIFICATION" "$PRESENTER" "$MF_ROOT/Makefile" <<'PYCODE'
import sys
n=open(sys.argv[1]).read();p=open(sys.argv[2]).read();make=open(sys.argv[3]).read()
def method(src,signature):
    a=src.index(signature);b=src.find('\n- (',a+2)
    return src[a:b if b>0 else len(src)]
entries={
    'pull-down':method(n,'- (BOOL)handleBannerTransitionForRequestPresenter:'),
    'barrage':method(n,'- (BOOL)openBarrageBulletin:'),
    'background':method(n,'- (void)observePublishedBulletin:'),
}
for name,body in entries.items():
    assert 'MFNotificationConversationReferenceResolve(' in body, name+' resolves through the shared lookup'
for name in ('pull-down','barrage'):
    assert entries[name].count('MFNotificationConversationReferenceDiscard(reference, sectionIdentifier)') == 2, \
        name+' releases its challenge when terminal and when not admitted'
for retired in ('opaqueHandleForNotificationThreadIdentifier','opaqueHandleForNotificationIdentityCandidate',
                'registerNotificationIdentityChallengeForBundleIdentifier','MFWeChatNotificationIdentityDiagnostic',
                'MFRegisterNotificationIdentityChallenge','MFNotificationThreadIdentifierFromRequestPresenter',
                'MFQQResolveNotificationIdentityEnvelope','MFWeChatResolveNotificationIdentityEnvelope'):
    assert retired not in n, 'the controller keeps no platform lookup of its own: '+retired
bg=entries['background']
assert bg.index('hasLiveClientGenerationForBundleIdentifier:sectionIdentifier]') < bg.index('MFNotificationConversationReferenceResolve('), \
    'WeChat / QQ register nothing for an App that has not connected'
assert 'SmallWindow/Interaction/MFNotificationConversationLookup.m' in make
notice=method(p,'- (void)presentNotificationConversationFailure {')
assert 'UIView *card = self.contentCardView;' in notice
assert 'CGRectGetWidth(card.bounds) - 32.0' in notice and '[card addSubview:label];' in notice, 'the notice is centered on the App card'
assert '[self.shellView addSubview:label]' not in notice
PYCODE
echo "PASS notification conversation entries: pull-down, barrage and background share one lookup and release challenges; failure notice centered on the App card"
