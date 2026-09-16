"""Keep Settings discoverable through the device-supported lazy controller entry."""
from pathlib import Path
import plistlib
import struct

root = Path(__file__).resolve().parent.parent
entry = plistlib.loads((root / 'layout/Library/PreferenceLoader/Preferences/MeiFlowPrefs.plist').read_bytes())['entry']
info = plistlib.loads((root / 'prefs/Resources/Info.plist').read_bytes())
assert entry['isController'] is True, 'Settings must expose the lazy link before loading the preferences executable'
assert entry['detail'] == info['NSPrincipalClass'] == 'MFRootListController'
assert entry['bundle'] == info['CFBundleExecutable'] == 'MeiFlowPrefs'
assert entry['cell'] == 'PSLinkCell' and entry['icon'] == 'icon-dark.png'
for theme in ('icon', 'icon-dark'):
    for scale in (1, 2, 3):
        suffix = '' if scale == 1 else f'@{scale}x'
        data = (root / f'prefs/Resources/{theme}{suffix}.png').read_bytes()
        assert struct.unpack('>II', data[16:24]) == (29 * scale, 29 * scale)
print('Settings lazy entry, controller navigation and both icon families: PASS')
