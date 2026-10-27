#!/bin/sh
# On-device behavior tests (audit phase 4, 2026-10-27): the units that need
# UIKit / SpringBoard run on the USB-connected iPhone instead of being sliced
# into Foundation stubs. Each tests/device/*Tests.m is compiled for the device
# against the real production objects of the worktree's Theos build (see
# link_test.py), pushed over SSH and run there; its exit status and output
# come back here. The phone is reached as $MF_DEVICE_SSH (default
# meiflow-device: ~/.ssh/config, iproxy 2222 22). Without a reachable phone
# the suite fails here, loudly; MF_SKIP_DEVICE_TESTS=1 skips with a line.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_DEVICE_DIR="$MF_TEST_DIR/device"
MF_DEVICE_SSH=${MF_DEVICE_SSH:-meiflow-device}
MF_DEVICE_TEST_ROOT=${MF_DEVICE_TEST_ROOT:-/var/tmp/mf-device-tests}
MF_THEOS=${THEOS_ROOTHIDE:-"$HOME/Documents/theos-roothide"}
MF_LDID=${LDID_BINARY:-/opt/homebrew/bin/ldid}
MF_BUILD="$MF_DEVICE_DIR/.build"

if [ "${MF_SKIP_DEVICE_TESTS:-0}" = "1" ]; then
    echo "SKIPPED device tests (MF_SKIP_DEVICE_TESTS=1): $(ls "$MF_DEVICE_DIR"/*Tests.m | wc -l | tr -d ' ') tests not run"
    exit 0
fi
ssh -o ConnectTimeout=8 -o BatchMode=yes "$MF_DEVICE_SSH" true 2>/dev/null || {
    echo "device tests: $MF_DEVICE_SSH is unreachable (USB + 'iproxy 2222 22'); set MF_SKIP_DEVICE_TESTS=1 to skip" >&2
    exit 1
}

# 1. The production objects, built in place (incremental; .theos/ is ignored).
mkdir -p "$MF_BUILD/clang-cache" "$MF_BUILD/bin"
CLANG_MODULE_CACHE_PATH="$MF_BUILD/clang-cache" make -C "$MF_PROJECT_DIR" THEOS="$MF_THEOS" TARGET_CODESIGN="$MF_LDID" \
    > "$MF_BUILD/make.log" 2>&1 || { tail -30 "$MF_BUILD/make.log" >&2; echo "device tests: the worktree Theos build failed (see $MF_BUILD/make.log)" >&2; exit 1; }

# 2. One binary per test.
rm -f "$MF_BUILD"/bin/*
for source in "$MF_DEVICE_DIR"/*Tests.m; do
    name=$(basename "$source" .m)
    THEOS_ROOTHIDE="$MF_THEOS" LDID_BINARY="$MF_LDID" python3 "$MF_DEVICE_DIR/link_test.py" "$source" "$MF_BUILD/bin/$name" \
        2> "$MF_BUILD/$name.build.log" || { cat "$MF_BUILD/$name.build.log" >&2; echo "device tests: $name failed to build" >&2; exit 1; }
done

# 3. Push and run.
ssh "$MF_DEVICE_SSH" "mkdir -p '$MF_DEVICE_TEST_ROOT' && ln -sfn ../../../.jbroot '$MF_DEVICE_TEST_ROOT/.jbroot' && rm -f '$MF_DEVICE_TEST_ROOT'/*Tests"
COPYFILE_DISABLE=1 tar --no-xattrs --no-mac-metadata -C "$MF_BUILD/bin" -cf - . | ssh "$MF_DEVICE_SSH" "tar -C '$MF_DEVICE_TEST_ROOT' -xf -"
failed=0
for binary in "$MF_BUILD"/bin/*Tests; do
    name=$(basename "$binary")
    if ssh "$MF_DEVICE_SSH" "cd '$MF_DEVICE_TEST_ROOT' && ./$name" > "$MF_BUILD/$name.device.log" 2>&1; then
        grep -E '^PASS|passed' "$MF_BUILD/$name.device.log" || echo "PASS $name"
    else
        failed=$((failed + 1))
        echo "FAIL $name (device exit $?)" >&2
        tail -20 "$MF_BUILD/$name.device.log" >&2
    fi
done
[ "$failed" -eq 0 ] || { echo "device tests: $failed failed" >&2; exit 1; }
echo "PASS device tests: $(ls "$MF_BUILD"/bin/*Tests | wc -l | tr -d ' ') binaries ran on $MF_DEVICE_SSH"
