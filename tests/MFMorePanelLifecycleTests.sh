#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-more-lifecycle.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:]);s=(root/'SmallWindow/Interaction/MFSmallWindowMorePanelController.m').read_text()
methods=[]
for selector in ['- (BOOL)isAcceptingInput', '- (void)showAnimated:', '- (void)dismissAnimated:', '- (void)manageTapped:', '- (void)collectionView:(__unused UICollectionView *)collectionView\n        didSelectItemAtIndexPath:']:
 a=s.index(selector);b=s.find('\n- (',a+3);methods.append(s[a:b])
out.write_text((root/'tests/MFMorePanelLifecycleTests.m.in').read_text().replace('/* METHODS */','\n'.join(methods)))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- reopen stale-selection duplicate-dismiss stale-discovery; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
