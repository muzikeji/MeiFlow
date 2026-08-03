#!/bin/sh
set -eu

NB_PROJECT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
NB_WORKSPACE_DIR=$(dirname "$NB_PROJECT_DIR")
NB_THEOS_SOURCE=${THEOS_ROOTHIDE:-"$NB_WORKSPACE_DIR/theos-roothide"}
NB_LDID_SOURCE=${LDID_BINARY:-}

if [ -z "$NB_LDID_SOURCE" ]; then
    if command -v ldid >/dev/null 2>&1; then
        NB_LDID_SOURCE=$(command -v ldid)
    else
        NB_LDID_SOURCE=/opt/homebrew/bin/ldid
    fi
fi

if [ ! -f "$NB_THEOS_SOURCE/makefiles/common.mk" ]; then
    echo "Missing roothide/Theos at: $NB_THEOS_SOURCE" >&2
    exit 1
fi

if [ ! -x "$NB_LDID_SOURCE" ]; then
    echo "Missing modern ldid. Install it with: brew install ldid-procursus" >&2
    exit 1
fi

NB_LDID_VERSION=$($NB_LDID_SOURCE -v 2>&1 | sed -n '1p' || true)
case "$NB_LDID_VERSION" in
    *"Link Identity Editor v2."*) ;;
    *)
        echo "Incompatible ldid at: $NB_LDID_SOURCE" >&2
        echo "Install a current signer with: brew install ldid-procursus" >&2
        exit 1
        ;;
esac

echo "Using signer: $NB_LDID_SOURCE"
echo "$NB_LDID_VERSION"

NB_BUILD_ROOT=$(mktemp -d /private/tmp/notificationbridge.XXXXXX)
trap 'rm -rf "$NB_BUILD_ROOT"' EXIT HUP INT TERM

mkdir -p "$NB_BUILD_ROOT/project" "$NB_BUILD_ROOT/bin" "$NB_BUILD_ROOT/clang-cache"
ln -s "$NB_THEOS_SOURCE" "$NB_BUILD_ROOT/theos"
ln -s "$NB_LDID_SOURCE" "$NB_BUILD_ROOT/bin/ldid"

rsync -a \
    --exclude .theos \
    --exclude packages \
    "$NB_PROJECT_DIR/" "$NB_BUILD_ROOT/project/"

CLANG_MODULE_CACHE_PATH="$NB_BUILD_ROOT/clang-cache" \
THEOS="$NB_BUILD_ROOT/theos" \
TARGET_CODESIGN="$NB_BUILD_ROOT/bin/ldid" \
make -C "$NB_BUILD_ROOT/project" package "$@"

mkdir -p "$NB_PROJECT_DIR/packages"
rsync -a "$NB_BUILD_ROOT/project/packages/" "$NB_PROJECT_DIR/packages/"

echo "Package copied to: $NB_PROJECT_DIR/packages"
