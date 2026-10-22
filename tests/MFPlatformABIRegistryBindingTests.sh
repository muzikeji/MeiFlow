#!/bin/sh
set -eu
MF_BINDING_PROJECT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_BINDING_TMP=$(mktemp -d /private/tmp/mf-platform-abi-registry.XXXXXX)
trap 'rm -rf "$MF_BINDING_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
    -I "$MF_BINDING_PROJECT" \
    "$MF_BINDING_PROJECT/QuickReply/App/MFPlatformObservedABIContracts.m" \
    "$MF_BINDING_PROJECT/QuickReply/App/MFQQDisplayCapabilityRegistry.m" \
    "$MF_BINDING_PROJECT/QuickReply/Shared/MFABICapabilityResolver.m" \
    "$MF_BINDING_PROJECT/tests/MFPlatformABIRegistryBindingTests.m" \
    -o "$MF_BINDING_TMP/test"
"$MF_BINDING_TMP/test"
