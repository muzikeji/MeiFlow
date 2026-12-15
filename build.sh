#!/bin/sh
set -eu

MF_PROJECT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_WORKSPACE_DIR=$(dirname "$MF_PROJECT_DIR")
MF_THEOS_SOURCE=${THEOS_ROOTHIDE:-"$MF_WORKSPACE_DIR/theos-roothide"}
MF_LDID_SOURCE=${LDID_BINARY:-}

if [ -z "$MF_LDID_SOURCE" ]; then
    if command -v ldid >/dev/null 2>&1; then
        MF_LDID_SOURCE=$(command -v ldid)
    else
        MF_LDID_SOURCE=/opt/homebrew/bin/ldid
    fi
fi

if [ ! -f "$MF_THEOS_SOURCE/makefiles/common.mk" ]; then
    echo "Missing roothide/Theos at: $MF_THEOS_SOURCE" >&2
    exit 1
fi

if [ ! -x "$MF_LDID_SOURCE" ]; then
    echo "Missing modern ldid. Install it with: brew install ldid-procursus" >&2
    exit 1
fi

MF_LDID_VERSION=$($MF_LDID_SOURCE -v 2>&1 | sed -n '1p' || true)
case "$MF_LDID_VERSION" in
    *"Link Identity Editor v2."*|*"Link Identity Editor 2."*) ;;
    *)
        echo "Incompatible ldid at: $MF_LDID_SOURCE" >&2
        echo "Install a current signer with: brew install ldid-procursus" >&2
        exit 1
        ;;
esac

echo "Using signer: $MF_LDID_SOURCE"
echo "$MF_LDID_VERSION"

MF_BUILD_ROOT=$(mktemp -d /private/tmp/meiflow.XXXXXX)
trap 'rm -rf "$MF_BUILD_ROOT"' EXIT HUP INT TERM

mkdir -p "$MF_BUILD_ROOT/project" "$MF_BUILD_ROOT/bin" "$MF_BUILD_ROOT/clang-cache"
ln -s "$MF_THEOS_SOURCE" "$MF_BUILD_ROOT/theos"
ln -s "$MF_LDID_SOURCE" "$MF_BUILD_ROOT/bin/ldid"

rsync -a \
    --exclude .git \
    --exclude .theos \
    --exclude packages \
    --exclude device-access \
    --exclude outputs \
    --exclude .playwright-cli \
    --exclude .claude \
    --exclude __pycache__ \
    "$MF_PROJECT_DIR/" "$MF_BUILD_ROOT/project/"

xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation -framework CoreGraphics -framework ImageIO \
    "$MF_PROJECT_DIR/tools/render_settings_icons.m" -o "$MF_BUILD_ROOT/bin/render-settings-icons"
"$MF_BUILD_ROOT/bin/render-settings-icons" "$MF_PROJECT_DIR/prefs/Artwork" "$MF_BUILD_ROOT/project/prefs/Resources"

python3 "$MF_PROJECT_DIR/scripts/generate_build_identity.py" "$MF_PROJECT_DIR" "$MF_BUILD_ROOT/project/MFBuildIdentity.generated.h"

# Maintainer scripts enter DEBIAN during packaging, not the earlier stage hook.
# Normalize modes only in this isolated build copy, never in the user's tree.
for MF_SCRIPT in postinst prerm; do
    MF_SCRIPT_PATH="$MF_BUILD_ROOT/project/layout/DEBIAN/$MF_SCRIPT"
    if [ -f "$MF_SCRIPT_PATH" ]; then chmod 0755 "$MF_SCRIPT_PATH"; fi
done

# Runtime and dpkg lifecycle use the same launchd policy, not duplicated rules.
mkdir -p "$MF_BUILD_ROOT/project/layout/usr/libexec"
cp "$MF_BUILD_ROOT/project/layout/DEBIAN/prerm" "$MF_BUILD_ROOT/project/layout/usr/libexec/meiflow-service-control"
chmod 0755 "$MF_BUILD_ROOT/project/layout/usr/libexec/meiflow-service-control"

CLANG_MODULE_CACHE_PATH="$MF_BUILD_ROOT/clang-cache" \
THEOS="$MF_BUILD_ROOT/theos" \
TARGET_CODESIGN="$MF_BUILD_ROOT/bin/ldid" \
make -C "$MF_BUILD_ROOT/project" package "$@"

mkdir -p "$MF_PROJECT_DIR/packages"
rsync -a "$MF_BUILD_ROOT/project/packages/" "$MF_PROJECT_DIR/packages/"

echo "Package copied to: $MF_PROJECT_DIR/packages"
