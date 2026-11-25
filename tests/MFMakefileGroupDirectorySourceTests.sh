#!/bin/sh
# 2026-11-25 audit M35: every MF_*_FILES group of the main dylib holds only
# files of its own directory, and MeiFlow_FILES lists nothing but Tweak.xm and
# the groups. Files that moved directories (D2 / D13 / D16 / R28) used to stay
# in their old group, so the build file and the directory tree told two stories.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 - "$ROOT" <<'PY'
import pathlib, re, sys
root = pathlib.Path(sys.argv[1])
text = (root / 'Makefile').read_text().replace('\\\n', ' ')
values = {m.group(1): m.group(2).split() for m in re.finditer(r'^(\w+)\s*=\s*(.*)$', text, re.M)}
groups = {
    'MF_RUNTIME_FILES': 'Runtime/', 'MF_BARRAGE_FILES': 'Barrage/', 'MF_QUICK_REPLY_FILES': 'QuickReply/',
    'MF_NOTIFICATION_FILES': 'Notification/',
    'MF_SMALL_WINDOW_CORE_FILES': 'SmallWindow/Core/', 'MF_SMALL_WINDOW_GEOMETRY_FILES': 'SmallWindow/Geometry/',
    'MF_SMALL_WINDOW_SCENE_FILES': 'SmallWindow/Scene/', 'MF_SMALL_WINDOW_PRESENTATION_FILES': 'SmallWindow/Presentation/',
    'MF_SMALL_WINDOW_INTERACTION_FILES': 'SmallWindow/Interaction/', 'MF_SMALL_WINDOW_SYSTEM_FILES': 'SmallWindow/System/',
    'MF_SMALL_WINDOW_SERVICE_FILES': 'SmallWindow/Service/',
}
declared = {name for name in values if re.fullmatch(r'MF_\w+_FILES', name)}
assert declared == set(groups), f'group list changed: {sorted(declared ^ set(groups))}'
seen = set()
for name, prefix in groups.items():
    assert values[name], f'{name} is empty'
    for path in values[name]:
        assert path.startswith(prefix), f'{path} is listed in {name} but lives outside {prefix}'
        assert (root / path).is_file(), f'{path} in {name} does not exist'
        assert path not in seen, f'{path} is listed twice'
        seen.add(path)
main = values['MeiFlow_FILES']
assert main[0] == 'Tweak.xm', 'MeiFlow_FILES starts with Tweak.xm'
assert set(main[1:]) == {f'$({name})' for name in groups}, f'MeiFlow_FILES must list only the groups: {main[1:]}'
print(f'PASS makefile groups: {len(groups)} groups, {len(seen)} units, each group holds only its own directory')
PY
