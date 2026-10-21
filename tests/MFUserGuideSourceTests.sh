#!/bin/sh
# 1.0.3-001: the in-app user guide. A centered, swipeable card opens by itself
# the first time the settings page appears after install (once per guide
# content version), and a "使用说明" row at the very top of the settings root
# reopens the same card at any time. The settings-list page of the guide must
# name every switch and button the settings pages show, and the keyboard
# feature is called 悬浮键盘 everywhere.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
fail() { echo "MFUserGuideSourceTests failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
MF_GUIDE_CONTROLLER="$MF_ROOT/prefs/MFUserGuideController.m"
MF_GUIDE_MODEL="$MF_ROOT/prefs/MFUserGuideModel.m"
MF_ROOT_CONTROLLER="$MF_ROOT/prefs/MFRootListController.m"
MF_MAKEFILE="$MF_ROOT/prefs/Makefile"
[ -f "$MF_GUIDE_CONTROLLER" ] || fail 'prefs/MFUserGuideController.m is missing'
[ -f "$MF_GUIDE_MODEL" ] || fail 'prefs/MFUserGuideModel.m is missing'
require "$MF_MAKEFILE" 'MFUserGuideController.m' 'the guide controller is not built'
require "$MF_MAKEFILE" 'MFUserGuideModel.m' 'the guide model is not built'
# The card: loads the plist through the model, pages horizontally, shows dots,
# closes from any page, and records the seen version only when closed.
require "$MF_GUIDE_CONTROLLER" '@"UserGuide"' 'the controller does not load UserGuide.plist'
require "$MF_GUIDE_CONTROLLER" 'MFUserGuideModel' 'the controller does not use the model'
require "$MF_GUIDE_CONTROLLER" 'pagingEnabled = YES' 'the card does not page horizontally'
require "$MF_GUIDE_CONTROLLER" 'UIPageControl' 'the card has no page dots'
require "$MF_GUIDE_CONTROLLER" '@"关闭"' 'the card cannot be closed from any page'
require "$MF_GUIDE_CONTROLLER" 'primaryButtonTitleForPageAtIndex:' 'the primary button does not follow the model (下一页 / 开始使用)'
require "$MF_GUIDE_CONTROLLER" 'CFSTR("UserGuideSeenVersion")' 'closing the card does not record the seen guide version'
require "$MF_GUIDE_CONTROLLER" 'UIModalPresentationOverFullScreen' 'the card is not presented over the settings page'
# 1.0.3-002 (device 2026-10-21: blank card until the last page, then half-page
# offsets): pages are laid out by Auto Layout against the pager's frame guide,
# content is plain labels, no scroll view takes automatic safe-area insets, and
# nothing rewrites the pager's offset on a layout pass.
require "$MF_GUIDE_CONTROLLER" 'frameLayoutGuide' 'pages are not sized by the pager frame guide'
require "$MF_GUIDE_CONTROLLER" 'contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever' 'a scroll view still takes automatic safe-area insets'
if grep -q 'UITextView' "$MF_GUIDE_CONTROLLER"; then fail 'the card still renders text through UITextView (lazy layout left pages blank on device)'; fi
if grep -q 'viewDidLayoutSubviews' "$MF_GUIDE_CONTROLLER"; then fail 'a layout pass must not rewrite the pager offset'; fi
require "$MF_GUIDE_CONTROLLER" 'scrollViewDidEndScrollingAnimation:' 'button and dots do not follow an animated page change'
# The settings root: the first group is the guide row, and the page opens the
# card by itself the first time (once per version).
require "$MF_ROOT_CONTROLLER" 'presentUserGuideIfNeeded' 'the root page never opens the guide by itself'
require "$MF_ROOT_CONTROLLER" '- (void)showUserGuide' 'the 使用说明 row has no action'
require "$MF_ROOT_CONTROLLER" 'shouldPresentAutomaticallyAfterSeenVersion:' 'automatic presentation does not follow the model'
python3 - "$MF_ROOT" <<'PY'
import pathlib, plistlib, sys, re
r = pathlib.Path(sys.argv[1])
def load(name): return plistlib.loads((r / 'prefs/Resources' / f'{name}.plist').read_bytes())
root, guide = load('Root'), load('UserGuide')
items = root['items']
assert items[0]['cell'] == 'PSGroupCell' and not items[0].get('label'), 'the guide row sits in an untitled group at the very top'
assert items[1]['cell'] == 'PSButtonCell' and items[1]['label'] == '使用说明' and items[1]['action'] == 'showUserGuide', 'the first row is 使用说明'
assert items[1].get('alignment') == 0, 'the row reads like a link, left-aligned'
assert isinstance(guide['version'], int) and guide['version'] >= 1
pages = guide['pages']
assert len(pages) == 8, 'eight pages'
# The settings-list page names every switch, link and button of every settings page.
settings_page = next(p for p in pages if p['title'] == '设置项清单')
text = '\n'.join(item for section in settings_page['sections'] for item in section['items'])
labels = []
for name in ('Root', 'BarrageSources', 'BarrageStyle', 'LauncherOrb'):
    for s in load(name)['items']:
        if s['cell'] != 'PSGroupCell' and s.get('label') and s['label'] != '使用说明':
            labels.append(s['label'])
missing = [l for l in labels if l not in text]
assert not missing, f'settings-list page does not mention: {missing}'
assert 'KeyboardExternalizationEnabled' in [s.get('key') for s in items], 'the keyboard switch still exists'
assert next(s for s in items if s.get('key') == 'KeyboardExternalizationEnabled')['label'] == '悬浮键盘', 'the keyboard switch is called 悬浮键盘'
# The Dock page explains the 3-second pin.
dock = '\n'.join(next(p for p in pages if p['title'] == '会话 Dock')['items'])
assert '长按头像 3 秒' in dock and '取消固定' in dock
# The last page points at the feedback channels and the record file.
last = '\n'.join(pages[-1]['items'])
assert '1126270914' in last and 'production-history.plist' in last and 'RootHide' in last
# The old feature name is gone from the product and the current docs.
old = []
for path in list(r.glob('prefs/**/*')) + list(r.glob('docs/*.md')) + [r / 'README.md'] + list(r.glob('*/README.md')) + list(r.glob('Runtime/**/*.m')) + list(r.glob('SmallWindow/**/*.m')) + list(r.glob('Tweak.xm')):
    if path.is_file() and path.suffix in ('.plist', '.md', '.m', '.h', '.xm', '.inc'):
        try: body = path.read_text(encoding='utf-8')
        except Exception: continue
        # A line naming both is the rename note itself (DEVELOPMENT / BASELINE history).
        stale = [line for line in body.splitlines() if '下沉键盘' in line and '悬浮键盘' not in line]
        if stale: old.append(str(path.relative_to(r)))
assert not old, f'the keyboard feature is 悬浮键盘 now; still 下沉键盘 in: {old}'
# The contracts document the entry and the seen-version key.
contracts = (r / 'docs/BUSINESS-CONTRACTS.md').read_text(encoding='utf-8')
assert '使用说明' in contracts and '`UserGuideSeenVersion`' in contracts, 'BUSINESS-CONTRACTS does not document the guide'
print('PASS user guide: top 使用说明 row, auto-present once per version, 8 pages, settings-list page names every setting, 3-second pin explained, 悬浮键盘 everywhere')
PY
