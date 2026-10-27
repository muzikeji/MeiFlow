#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_DECODER_HEADER="$MF_PROJECT_DIR/QuickReply/Extension/MFQQNotificationServiceProtobuf.h"
MF_DECODER_SOURCE="$MF_PROJECT_DIR/QuickReply/Extension/MFQQNotificationServiceProtobuf.m"
MF_IDENTITY_SOURCE="$MF_PROJECT_DIR/QuickReply/Extension/MFQQNotificationServiceIdentity.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFQQNotificationServiceProtobuf source test failed: $1" >&2
    exit 1
}

for file in "$MF_DECODER_HEADER" "$MF_DECODER_SOURCE" \
            "$MF_IDENTITY_SOURCE" "$MF_MAKEFILE"; do
    [ -s "$file" ] || fail "required E0.1 input is missing: $file"
done

# The acme inspection (the 57392 ordinary route, the two fixed candidate paths,
# value-free log rows, bounded field numbers) is behavior-tested by
# MFQQNotificationServiceProtobufTests (2026-10-27); the two size caps stay pinned.
for required in \
    'MFQQNotificationServiceMaximumProtobufBytes' \
    'MFQQNotificationServiceMaximumFieldCount'; do
    grep -Fq -- "$required" "$MF_DECODER_SOURCE" ||
        fail "bounded protobuf evidence is missing: $required"
done

for forbidden in NSLog CFPreferences NSUserDefaults writeToFile \
                 writeToURL setUserInfo setObject:forKey: \
                 MFQuickReplyTransport MFQQStableSessionPseudonym \
                 group.com.tencent.QQExtension; do
    if grep -Fq -- "$forbidden" "$MF_DECODER_SOURCE"; then
        fail "the pure E0.1 decoder contains forbidden I/O: $forbidden"
    fi
done

for required in \
    'MFABIContractMetadataSnapshot' \
    'event=protobuf-shape' 'event=identity-producer' \
    'rawValueLogged=0' 'contentLogged=0' \
    'extensionKeyReadOnly=1' 'sharedStateWritten=0'; do
    grep -Fq -- "$required" "$MF_IDENTITY_SOURCE" ||
        fail "extension E0.1 integration is missing: $required"
done

for forbidden in QQSharedDataManager currentChatListDoc \
                 QQChatListDocument QQChatListDocumentItem \
                 getList getListReload event=candidate-match \
                 setUserInfo: setValue: setObject: \
                 writeToFile: writeToURL: MFQQStableSessionPseudonym \
                 group.com.tencent.QQExtension; do
    if grep -Fq -- "$forbidden" "$MF_IDENTITY_SOURCE"; then
        fail "extension E0.1 integration mutates state: $forbidden"
    fi
done

grep -Fq 'QuickReply/Extension/MFQQNotificationServiceProtobuf.m' "$MF_MAKEFILE" ||
    fail 'the pure protobuf probe is absent from the production compile set'

echo 'MFQQNotificationServiceProtobuf source tests passed'
