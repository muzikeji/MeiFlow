#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFAccountScopeMetadataScanner.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFAccountScopeMetadataScanner.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_RUNNER="$MF_TEST_DIR/run.sh"

require() {
    if ! grep -Fq -- "$1" "$2"; then
        echo "missing required scanner contract: $1" >&2
        exit 1
    fi
}

forbid() {
    if grep -Eq -- "$1" "$2"; then
        echo "forbidden scanner surface: $1" >&2
        exit 1
    fi
}

require 'MFAccountScopeMetadataMaximumRuntimeClasses = 32768' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumOwnerClasses = 2048' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumMethodsPerClass = 256' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumPropertiesPerClass = 128' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumResults = 96' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumIdentifierBytes = 256' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumTypeBytes = 256' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumPropertyAttributeBytes = 512' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumTokensPerIdentifier = 32' "$MF_SOURCE"
require 'MFAccountScopeMetadataImageOriginEmbeddedFramework' "$MF_HEADER"
require 'MFAccountScopeMetadataImageOriginEmbeddedDylib' "$MF_HEADER"
require 'MFAccountScopeMetadataTerminalReasonResultLimit' "$MF_HEADER"
require '@"instance-method"' "$MF_SOURCE"
require '@"current-account-getter-metadata"' "$MF_SOURCE"
require '@"main-executable"' "$MF_SOURCE"
require '@"account-metadata-v2"' "$MF_SOURCE"
require 'MFAccountScopeMetadataIdentifierLooksLikeAccountSurface' "$MF_SOURCE"
require 'class_copyMethodList' "$MF_SOURCE"
require 'class_copyPropertyList' "$MF_SOURCE"
require 'objc_copyClassList' "$MF_SOURCE"
require 'method_getImplementation' "$MF_SOURCE"
require 'dladdr' "$MF_SOURCE"
require 'free(copiedClasses)' "$MF_SOURCE"
require 'free(methods)' "$MF_SOURCE"
require 'free(properties)' "$MF_SOURCE"
require '[classes sortUsingComparator:' "$MF_SOURCE"
require '[candidates sortUsingComparator:' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumRuntimeClasses' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumOwnerClasses' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumMethodsPerClass' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumPropertiesPerClass' "$MF_SOURCE"
require 'MFAccountScopeMetadataMaximumResults' "$MF_SOURCE"
require 'MFAccountScopeMetadataNormalizedImplementation' "$MF_SOURCE"
require 'MFAccountScopeMetadataClassifyImagePath' "$MF_SOURCE"
require 'implementationOffsetKnown' "$MF_HEADER"
require 'implementationOffset = offset' "$MF_SOURCE"
require 'MFAccountScopeMetadataMemberKindInstanceProperty' "$MF_SOURCE"
require 'MFAccountScopeMetadataImageOriginNone' "$MF_SOURCE"
require 'ownerImageOrigin = ownerOrigin' "$MF_SOURCE"
require 'implementationImageOrigin = implementationOrigin' "$MF_SOURCE"
require 'MFAccountScopeMetadataCandidateForMember' "$MF_SOURCE"
require 'conversationExcludedCount' "$MF_SOURCE"
require 'memberStrong' "$MF_SOURCE"
require 'derived' "$MF_SOURCE"
require 'genericOnly' "$MF_SOURCE"
require 'MFAccountScopeMetadataMethodGetterShape' "$MF_SOURCE"
require 'MFAccountScopeMetadataPropertyGetterShape' "$MF_SOURCE"
require 'MFAccountScopeMetadataTerminalReasonImageOwnershipUnresolved' "$MF_SOURCE"
require 'MFAccountScopeMetadataTerminalReasonRuntimeClassLimit' "$MF_SOURCE"
require 'MFAccountScopeMetadataTerminalReasonNoCandidate' "$MF_SOURCE"

forbid 'objc_msgSend|NSInvocation|performSelector|valueForKey|object_getIvar|method_invoke' "$MF_SOURCE"
forbid 'NSLog|HMAC|CFPreferences|snapshot|transport|activation|Dock|Store' "$MF_SOURCE"
forbid 'QQ|Aweme|AwemeCore' "$MF_SOURCE"
forbid '(^|[^[:alnum:]_])id([^[:alnum:]_]|$)|(^|[^[:alnum:]_])Class([^[:alnum:]_]|$)|UIViewController' "$MF_HEADER"
forbid 'fullPath|nativeAddress|implementationAddress' "$MF_HEADER"
forbid 'object_getClass\(' "$MF_HEADER"

if [ "$(grep -Fc 'QuickReply/MFAccountScopeMetadataScanner.m' "$MF_MAKEFILE")" -ne 1 ]; then
    echo 'scanner Makefile membership must be exactly one' >&2
    exit 1
fi
if [ "$(grep -Fc 'MFAccountScopeMetadataScannerSourceTests.sh' "$MF_RUNNER")" -ne 1 ]; then
    echo 'scanner source-suite membership must be exactly one' >&2
    exit 1
fi
if [ "$(grep -Fc 'MF_ACCOUNT_SCOPE_METADATA_SCANNER_TEST_BINARY' "$MF_RUNNER")" -ne 4 ]; then
    echo 'scanner host binary must have one declaration, trap cleanup, and run block' >&2
    exit 1
fi
