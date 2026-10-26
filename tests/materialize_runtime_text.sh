#!/bin/sh
# The quick-reply runtime as one text for the source guards (audit D6, first
# cut, 2026-10-26): the two platform adapters (which compile the QQ and
# Douyin slices) first, then the runtime with the shared pipelines, then the
# private header that holds the class extension.
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_APP_DIR=$(dirname "$MF_TEST_DIR")/QuickReply/App

sh "$MF_TEST_DIR/materialize_local_includes.sh" "$MF_APP_DIR/MFQQQuickReplyAdapter.m"
sh "$MF_TEST_DIR/materialize_local_includes.sh" "$MF_APP_DIR/MFDouyinQuickReplyAdapter.m"
sh "$MF_TEST_DIR/materialize_local_includes.sh" "$MF_APP_DIR/MFPlatformQuickReplyRuntime.m"
cat "$MF_APP_DIR/MFPlatformQuickReplyRuntime+Private.h"
# Audit D6, second step: the platform state is declared in the adapters' private headers.
cat "$MF_APP_DIR/MFQQQuickReplyAdapter+Private.h" "$MF_APP_DIR/MFDouyinQuickReplyAdapter+Private.h"
