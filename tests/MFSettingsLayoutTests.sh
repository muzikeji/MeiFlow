#!/bin/sh
# The settings root stays short: barrage sources and style live on plist-driven
# second-level pages, the small-window switches share one group, recovery
# actions share one group, and every preference cell posts the change notice.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 - "$MF_ROOT" <<'PY'
import pathlib, plistlib, re, sys
r = pathlib.Path(sys.argv[1])
def load(name): return plistlib.loads((r / 'prefs/Resources' / f'{name}.plist').read_bytes())
root, sources, style, orb = load('Root'), load('BarrageSources'), load('BarrageStyle'), load('LauncherOrb')
items = root['items']
groups = [i for i, s in enumerate(items) if s['cell'] == 'PSGroupCell']
assert [items[i].get('label') for i in groups] == [None, '弹幕通知', '小窗', '头像 Dock', '恢复与重置', '诊断日志', None], 'seven groups in order: the untitled guide row first'
assert items[1]['cell'] == 'PSButtonCell' and items[1]['label'] == '使用说明' and items[1]['action'] == 'showUserGuide', 'the guide row is the first cell'
def group(label):
    start = next(i for i in groups if items[i].get('label') == label and i > 0)
    end = next((i for i in groups if i > start), len(items))
    return items[start + 1:end]
barrage = group('弹幕通知')
assert [s.get('key') or s.get('label') for s in barrage] == ['BarrageEnabled', '弹幕来源', 'BarrageDisplayFormat', '弹幕样式', 'BarrageHideWhenCaptured', 'BarrageTapOpenEnabled']
assert next(s for s in barrage if s.get('key') == 'BarrageTapOpenEnabled')['default'] is True, 'tap to open stays on by default'
links = {s['label']: s for s in barrage if s['cell'] == 'PSLinkCell'}
assert links['弹幕来源']['detail'] == 'MFSettingsSubpageController' and links['弹幕来源']['MFPlistName'] == 'BarrageSources'
assert links['弹幕样式']['detail'] == 'MFSettingsSubpageController' and links['弹幕样式']['MFPlistName'] == 'BarrageStyle'
assert [s.get('key') or s.get('label') for s in group('小窗')] == ['SmallWindowEnabled', '横屏图标显示配置', 'EdgeGestureEnabled', 'FullscreenShrinkGestureEnabledV2', 'NotificationDownSwipeEnabledV2', 'KeyboardExternalizationEnabled', 'OutsideDoubleTapCloseEnabled'], 'the landscape orb settings live on their own page'
assert next(s for s in group('小窗') if s.get('key') == 'OutsideDoubleTapCloseEnabled')['default'] is False, 'outside double-tap close stays off by default'
orb_link = next(s for s in group('小窗') if s.get('label') == '横屏图标显示配置')
assert orb_link['cell'] == 'PSLinkCell' and orb_link['detail'] == 'MFLauncherOrbSettingsController' and orb_link['MFPlistName'] == 'LauncherOrb'
assert next(s for s in group('小窗') if s.get('key') == 'FullscreenShrinkGestureEnabledV2')['default'] is True, 'the Full -> Mini gesture stays on by default'
assert [s['detail'] for s in group('头像 Dock')] == ['MFConversationBlacklistPlatformsController']
assert [s['action'] for s in group('恢复与重置')] == ['resetLandscapeHorizontalPlacement', 'resetAllMeiFlowSettings']
assert [s.get('id') or s.get('action') or s.get('get') or s.get('key') for s in group('诊断日志')] == ['MFDiagnosticCaptureSwitch', 'showDiagnosticReports', 'diagnosticCaptureStatus:', 'DiagnosticsVerboseLogging']
assert next(s for s in group('诊断日志') if s.get('key') == 'DiagnosticsVerboseLogging')['default'] is False, 'verbose logging stays off by default'
assert items[-1]['footerText'] == '开发者：张小生\n版本：1.0.3', 'the plist carries the product version; the controller appends the build'
# Sub-pages.
assert sources['title'] == '弹幕来源' and style['title'] == '弹幕样式' and orb['title'] == '横屏图标显示配置'
assert [s.get('key') or s.get('action') for s in orb['items'] if s['cell'] != 'PSGroupCell'] == ['FloatingOrbEnabled', 'chooseLauncherOrbImage', 'resetLauncherOrbImage'], 'switch, change image, back to the panda'
assert [s['label'] for s in orb['items'] if s['cell'] != 'PSGroupCell'] == ['显示横屏图标', '更换图标', '恢复默认小熊猫']
assert next(s for s in orb['items'] if s.get('key') == 'FloatingOrbEnabled')['default'] is True, 'the orb stays on by default'
assert [s['key'] for s in sources['items'] if s['cell'] == 'PSSwitchCell'] == [
    'BarrageSource.com.tencent.xin', 'BarrageSource.com.tencent.mqq',
    'BarrageSource.com.ss.iphone.ugc.Aweme', 'BarrageSource.com.ss.iphone.ugc.aweme.lite']
assert all(s['default'] is True for s in sources['items'] if s['cell'] == 'PSSwitchCell')
style_keys = {s['key']: s for s in style['items'] if 'key' in s}
assert set(style_keys) == {'BarrageLaneCount', 'BarrageHeightPercent', 'BarrageSpeedMode', 'BarrageColorMode', 'BarrageMaximumCharacters', 'BarrageMaximumWidthRatio'}
# Audit B19 (2026-10-22): the two keys both ends clamp now have rows; their ranges are the clamps in MFBarrageComposer / MFBarrageController.
assert (style_keys['BarrageMaximumCharacters']['min'], style_keys['BarrageMaximumCharacters']['max'], style_keys['BarrageMaximumCharacters']['default']) == (20, 160, 80)
assert style_keys['BarrageMaximumCharacters'].get('cellClass') == 'MFIntegerSliderCell' and style_keys['BarrageMaximumCharacters'].get('showValue') is False
assert style_keys['BarrageMaximumWidthRatio']['validValues'] == [0.4, 0.5, 0.68, 0.8] and style_keys['BarrageMaximumWidthRatio']['default'] == 0.68
assert all(0.35 <= v <= 0.80 for v in style_keys['BarrageMaximumWidthRatio']['validValues'])
composer = (r / 'Barrage/MFBarrageComposer.m').read_text(); controller = (r / 'Barrage/MFBarrageController.m').read_text()
assert 'if (configured <= 0) return 80;' in composer and 'MIN(MAX(configured, 20), 160)' in composer
assert 'MFDefaultMaximumWidthRatio = 0.68;' in controller and 'MIN(MAX((CGFloat)configured, 0.35), 0.80)' in controller
assert style_keys['BarrageLaneCount']['validValues'] == [1, 2, 3] and style_keys['BarrageLaneCount']['default'] == 1
assert (style_keys['BarrageHeightPercent']['min'], style_keys['BarrageHeightPercent']['max'], style_keys['BarrageHeightPercent']['default']) == (5, 70, 16)
# The height shows a whole number in its own label (427): the stock value
# label printed decimals that were cut off.
assert style_keys['BarrageHeightPercent'].get('cellClass') == 'MFIntegerSliderCell'
assert style_keys['BarrageHeightPercent'].get('showValue') is False
# 2026-10-22 (user feedback): the integer slider rows are two lines, title + value then the slider; the plist height matches the cell's constant.
cell_source = (r / 'prefs/MFIntegerSliderCell.m').read_text()
assert 'const CGFloat MFIntegerSliderRowHeight = 76.0;' in cell_source and '- (CGFloat)preferredHeightForWidth:(CGFloat)width inTableView:' in cell_source
assert 'self.integerTitleLabel.text = specifier.name' in cell_source and 'self.textLabel.text = nil;' in cell_source
for key in ('BarrageHeightPercent', 'BarrageMaximumCharacters'):
    assert style_keys[key].get('height') == 76, key
# Every custom cell class a settings page names is implemented and built.
import glob
prefs_make = (r / 'prefs/Makefile').read_text()
for plist_path in glob.glob(str(r / 'prefs/Resources/*.plist')):
    for item in plistlib.load(open(plist_path, 'rb')).get('items', []):
        cell_class = item.get('cellClass')
        if cell_class:
            source = r / 'prefs' / (cell_class + '.m')
            assert source.exists() and ('@implementation ' + cell_class) in source.read_text(), cell_class
            assert (cell_class + '.m') in prefs_make, cell_class
# Nothing moved to a sub-page is still on the root, and no key appears twice.
all_keys = [s['key'] for plist in (root, sources, style, orb) for s in plist['items'] if 'key' in s]
assert len(all_keys) == len(set(all_keys)), 'no duplicate preference keys across pages'
assert not any(k.startswith('BarrageSource.') or k in style_keys or k == 'FloatingOrbEnabled' for k in (s['key'] for s in items if 'key' in s))
# Every preference cell names the domain and posts the change notice.
for plist in (root, sources, style, orb):
    for s in plist['items']:
        if 'key' in s:
            assert s['defaults'] == 'com.xcode.meiflow' and s['PostNotification'] == 'com.xcode.meiflow/preferences.changed', s['key']
# Every key is documented in the contracts table.
contracts = (r / 'docs/BUSINESS-CONTRACTS.md').read_text()
for key in all_keys:
    documented = re.sub(r'\.com\..*$', '.<bundle>', key) if key.startswith('BarrageSource.') else key
    assert f'`{documented}`' in contracts, f'{key} missing from BUSINESS-CONTRACTS'
# The sub-page controller is built and reads the plist name from its specifier.
make = (r / 'prefs/Makefile').read_text()
assert 'MFSettingsSubpageController.m' in make and 'MFLauncherOrbSettingsController.m' in make
controller = (r / 'prefs/MFSettingsSubpageController.m').read_text()
assert 'propertyForKey:@"MFPlistName"' in controller and 'loadSpecifiersFromPlistName:' in controller
root_controller = (r / 'prefs/MFRootListController.m').read_text()
assert 'MFCandidatePackageVersion' in root_controller and '版本：%@' in root_controller
print('PASS settings layout: guide row first, six setting groups, barrage sources/style sub-pages, small-window group, recovery group, diagnostics order, change notices, documented keys, build in footer')
PY
