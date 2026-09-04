#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SPIKE="$MF_PROJECT_DIR/QuickReply/MFQQAvatarViewControlledSpike.inc"

fail() {
    echo "MFQQ parameter canonical evidence 230 source test failed: $1" >&2
    exit 1
}

for required in \
    '#define MFQQAvatarTemplateCanonicalEvidenceOnly YES' \
    'copyCanonicalJSONIfReady' \
    'event=parameter-template-canonical' \
    'canonicalJSON=%@' \
    'genericOnly=1' \
    'controlledLoadEnabled=0' \
    'userAuthorized=1' \
    'parameterKeysLogged=1' \
    'parameterValuesLogged=1' \
    'identityLogged=0' \
    'peerLogged=0' \
    'avatarBytesLogged=0'; do
    grep -Fq "$required" "$MF_SPIKE" ||
        fail "canonical evidence marker is missing: $required"
done

MF_GATE_LINE=$(grep -nF 'if (MFQQAvatarTemplateCanonicalEvidenceOnly)' \
    "$MF_SPIKE" | head -n 1 | cut -d: -f1)
MF_VIEW_LINE=$(grep -nF 'Class viewClass = NSClassFromString' \
    "$MF_SPIKE" | head -n 1 | cut -d: -f1)
[ -n "$MF_GATE_LINE" ] && [ -n "$MF_VIEW_LINE" ] &&
    [ "$MF_GATE_LINE" -lt "$MF_VIEW_LINE" ] ||
    fail 'evidence-only gate must precede controlled view construction'

echo 'MFQQ parameter canonical evidence 230 source tests passed'
