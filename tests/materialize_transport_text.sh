#!/bin/sh
# The session transport as one text for the source guards (2026-11-25 audit
# D24): the wire header both halves share, then the SpringBoard server, then
# the App client. The text guards read it instead of a single unit, so a
# rule about the transport keeps covering both halves.
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_SHARED_DIR=$(dirname "$MF_TEST_DIR")/QuickReply/Shared

cat "$MF_SHARED_DIR/MFPlatformQuickReplyTransportWire.h" \
    "$MF_SHARED_DIR/MFPlatformQuickReplyTransport.m" \
    "$MF_SHARED_DIR/MFPlatformQuickReplyTransportClient.m"
