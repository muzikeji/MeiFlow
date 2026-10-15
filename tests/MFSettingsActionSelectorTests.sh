#!/bin/sh
# Every selector a settings plist names (button action, value getter / setter)
# must be defined with exactly that name in the settings bundle's code. A
# missing colon makes Preferences ignore the tap without any error.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 - "$MF_ROOT" <<'PY'
import pathlib, plistlib, re, sys
root = pathlib.Path(sys.argv[1])
defined = set()
for source in (root / 'prefs').glob('*.m'):
    text = source.read_text()
    for header in re.findall(r'^[-+]\s*\([^)]*\)\s*([^{;]+?)\s*\{', text, re.M | re.S):
        header = ' '.join(header.split())
        keywords = re.findall(r'(\w+)\s*:', header)
        defined.add(''.join(k + ':' for k in keywords) if keywords else header.strip())
missing = []
for plist in sorted((root / 'prefs/Resources').glob('*.plist')):
    for item in plistlib.loads(plist.read_bytes()).get('items', []):
        for field in ('action', 'get', 'set'):
            selector = item.get(field)
            if selector and selector not in defined:
                missing.append(f"{plist.name}: {item.get('label')!r} {field}={selector!r}")
assert not missing, 'plist selectors without an exact method: ' + '; '.join(missing)
print('PASS settings selectors: every plist action / getter / setter has an exactly named method')
PY
