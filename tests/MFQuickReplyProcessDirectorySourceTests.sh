#!/bin/sh
# Audit D15 (2026-10-22): QuickReply is laid out by process — SpringBoard,
# WeChat, App (the QQ / Douyin runtime and its adapters), Extension (the two
# notification service extensions) and Shared (the value layer every process
# uses: transport, platform identity, pseudonym material, identity envelope,
# live display state). A process directory imports only itself and Shared;
# tools/audit_coupling.py reports every other edge and this guard keeps the
# list empty.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
fail() { echo "MFQuickReplyProcessDirectorySourceTests failed: $1" >&2; exit 1; }
for d in Shared SpringBoard WeChat App Extension; do
    [ -d "$MF_PROJECT_DIR/QuickReply/$d" ] || fail "QuickReply/$d is missing"
    [ "$(ls "$MF_PROJECT_DIR/QuickReply/$d" | wc -l)" -gt 0 ] || fail "QuickReply/$d is empty"
done
[ "$(ls "$MF_PROJECT_DIR/QuickReply" | grep -c '\.m$')" -eq 0 ] || fail 'compile units still sit at the QuickReply root'
for f in SpringBoard/MFPlatformQuickReplyTransport.m App/MFPlatformQuickReplyRuntime.m WeChat/MFWeChatQuickReplyEntry.m Extension/MFQQNotificationServiceIdentity.m Shared/MFQuickReplyPlatform.m; do
    case "$f" in SpringBoard/MFPlatformQuickReplyTransport.m) f=Shared/MFPlatformQuickReplyTransport.m;; esac
    [ -f "$MF_PROJECT_DIR/QuickReply/$f" ] || fail "$f is not where the process layout puts it"
done
violations=$(python3 "$MF_PROJECT_DIR/tools/audit_coupling.py" --pairs 1 | python3 -c 'import json,sys; print("\n".join(json.load(sys.stdin)["quickReplyProcessViolations"]))')
[ -z "$violations" ] || fail "process directories import each other: $violations"
echo 'MFQuickReplyProcessDirectorySourceTests passed'
