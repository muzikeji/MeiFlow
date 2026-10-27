#!/usr/bin/env python3
"""Build one on-device behavior test (audit phase 4, 2026-10-27).

Usage: link_test.py <test.m> <output-binary>

The test file is compiled for the device with the project's own compile
flags (the same Theos / SDK flags the MeiFlow dylib is built with, plus the
project's include directories and tests/fixtures), then linked against the
real production objects the worktree build left in .theos/obj/debug/arm64e:
starting from the test object's undefined symbols, every MeiFlow object that
defines one is pulled in, transitively. An object is left out when the test
object defines one of its symbols (a test that #imports a production .m, or
stubs a class by name, wins); whatever is still undefined is listed and
left to dyld (-undefined dynamic_lookup), so a missing MeiFlow symbol
surfaces as a load failure on the device, never silently. The binary is
signed with ldid like every MeiFlow tool.

Environment: THEOS_ROOTHIDE (default ~/Documents/theos-roothide),
LDID_BINARY (default /opt/homebrew/bin/ldid), MF_DEVICE_TEST_VERBOSE=1.
"""
import os, re, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
THEOS = Path(os.environ.get('THEOS_ROOTHIDE', str(Path.home() / 'Documents/theos-roothide')))
LDID = os.environ.get('LDID_BINARY', '/opt/homebrew/bin/ldid')
VERBOSE = os.environ.get('MF_DEVICE_TEST_VERBOSE') == '1'
OBJ_DIR = ROOT / '.theos/obj/debug/arm64e'


def run(cmd, **kw):
    if VERBOSE:
        print('+', ' '.join(str(c) for c in cmd), file=sys.stderr)
    return subprocess.run([str(c) for c in cmd], check=True, text=True, **kw)


def xcrun(*args):
    return subprocess.run(['xcrun', '--sdk', 'iphoneos', *args], check=True, capture_output=True, text=True).stdout.strip()


def makefile_files(name):
    """The source list of a Theos instance, with $(VAR) references expanded."""
    text = (ROOT / 'Makefile').read_text()
    text = re.sub(r'\\\n', ' ', text)
    variables = {}
    for match in re.finditer(r'^([A-Za-z_][A-Za-z0-9_]*)\s*[:?+]?=\s*(.*)$', text, re.M):
        variables.setdefault(match.group(1), match.group(2))

    def expand(value, depth=0):
        assert depth < 10, value
        return re.sub(r'\$\(([A-Za-z_][A-Za-z0-9_]*)\)', lambda m: expand(variables.get(m.group(1), ''), depth + 1), value)
    return [f for f in expand(variables[name]).split() if f.endswith(('.m', '.c', '.mm', '.xm', '.x'))]


_INSTANCE_HASH = None


def instance_hash(sources):
    """Theos names each object <source>.<instance hash>.o; the hash that covers
    the most MeiFlow sources is the main dylib's (the camera dylib shares a
    few sources under another hash)."""
    global _INSTANCE_HASH
    if _INSTANCE_HASH is None:
        counts = {}
        for source in sources:
            for obj in OBJ_DIR.glob(source + '.*.o'):
                counts[obj.name.rsplit('.', 2)[1]] = counts.get(obj.name.rsplit('.', 2)[1], 0) + 1
        assert counts, f'no objects under {OBJ_DIR}'
        _INSTANCE_HASH = max(counts, key=counts.get)
    return _INSTANCE_HASH


def object_for(source, sources):
    obj = OBJ_DIR / f'{source}.{instance_hash(sources)}.o'
    return obj if obj.exists() else None


CONTRACT = re.compile(r'^(_OBJC_CLASS_\$_|_OBJC_METACLASS_\$_|_MF[A-Za-z0-9_]*$)')


def symbols(path, undefined):
    """The MeiFlow contract symbols of an object: ObjC classes and MF-prefixed
    C symbols. Compiler-generated block helpers and protocol labels, which
    every object may carry, never decide what is linked or excluded."""
    out = subprocess.run(['nm', '-g', '-u' if undefined else '-U', str(path)], check=True, capture_output=True, text=True).stdout
    names = set()
    for line in out.splitlines():
        parts = line.split()
        if parts and CONTRACT.match(parts[-1]):
            names.add(parts[-1])
    return names


def main():
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    test = Path(sys.argv[1]).resolve()
    output = Path(sys.argv[2]).resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    if not OBJ_DIR.is_dir():
        print(f'{OBJ_DIR} is missing: build the worktree with Theos first (tests/device/run.sh does)', file=sys.stderr)
        return 1
    sdk = xcrun('--show-sdk-path')
    clang = xcrun('-f', 'clang')
    codesign_allocate = xcrun('-f', 'codesign_allocate')
    common = [
        '-isysroot', sdk, '-target', 'arm64e-apple-ios16.0', '-arch', 'arm64e', '-O0', '-ggdb',
        '-F' + str(Path(sdk) / 'System/Library/PrivateFrameworks'),
        '-F' + str(THEOS / 'vendor/lib/iphone/roothide'), '-F' + str(THEOS / 'lib/iphone/roothide'),
    ]
    includes = ['-I' + str(ROOT)] + ['-I' + str(ROOT / d) for d in (
        'SmallWindow/Core', 'SmallWindow/Geometry', 'SmallWindow/Scene', 'SmallWindow/Presentation',
        'SmallWindow/Interaction', 'SmallWindow/Service', 'SmallWindow/System', 'tests/fixtures')]
    theos_includes = ['-I' + str(THEOS / d) for d in ('include/iphone', 'include', 'vendor/include', 'include/_fallback')]
    test_object = output.with_suffix('.o')
    run([clang, '-x', 'objective-c', '-c', *theos_includes, '-include', THEOS / 'Prefix.pch', '-iquote', ROOT,
         '-DTARGET_IPHONE=1', '-DTHEOS_PACKAGE_INSTALL_PREFIX=""', '-DTHEOS_PACKAGE_SCHEME_ROOTHIDE=1', '-DDEBUG',
         '-DMF_DEVICE_TEST=1', '-Wno-unused-command-line-argument', '-Qunused-arguments',
         '-fobjc-arc', '-fblocks', '-Wall', '-Wextra', '-Werror', *common, *includes, test, '-o', test_object])

    # The production objects of the main dylib (never the Logos hook file).
    index = {}
    missing_objects = []
    sources = [s for s in makefile_files('MeiFlow_FILES') if not s.endswith(('.xm', '.x'))]
    for source in sources:
        obj = object_for(source, sources)
        if obj is None:
            missing_objects.append(source)
            continue
        for symbol in symbols(obj, undefined=False):
            index.setdefault(symbol, obj)
    if missing_objects:
        print('no object for: ' + ', '.join(missing_objects), file=sys.stderr)
        return 1

    defined_by_test = symbols(test_object, undefined=False)
    excluded = {}
    for symbol in defined_by_test:
        if symbol in index:
            excluded.setdefault(index[symbol], set()).add(symbol)
    chosen, pending = [], sorted(symbols(test_object, undefined=True))
    seen = set()
    unresolved = set()
    while pending:
        symbol = pending.pop()
        if symbol in seen or symbol in defined_by_test:
            continue
        seen.add(symbol)
        obj = index.get(symbol)
        if obj is None:
            if symbol.startswith(('_MF', '_OBJC_CLASS_$_MF', '_OBJC_METACLASS_$_MF')):
                unresolved.add(symbol)
            continue
        if obj in excluded or obj in chosen:
            continue
        chosen.append(obj)
        pending.extend(sorted(symbols(obj, undefined=True)))
    if VERBOSE or excluded or unresolved:
        print(f'{test.name}: {len(chosen)} production objects', file=sys.stderr)
        for obj, syms in sorted(excluded.items()):
            print(f'  excluded (the test defines {sorted(syms)[0]}): {obj.name}', file=sys.stderr)
        for symbol in sorted(unresolved):
            print(f'  unresolved MeiFlow symbol left to dyld: {symbol}', file=sys.stderr)

    unsigned = output.with_suffix('.unsigned')
    run([clang, *common, '-L' + str(THEOS / 'vendor/lib/iphone/roothide'), '-L' + str(THEOS / 'vendor/lib'),
         '-lobjc', '-framework', 'Foundation', '-framework', 'CoreFoundation', '-framework', 'UIKit',
         '-framework', 'QuartzCore', '-framework', 'CoreGraphics', '-framework', 'AVFoundation', '-framework', 'ImageIO',
         '-lsubstrate', '-lroothide', '-Wl,-undefined,dynamic_lookup', '-multiply_defined', 'suppress',
         '-o', unsigned, test_object, *chosen], capture_output=not VERBOSE)
    run([LDID, '-S', unsigned], env={**os.environ, 'CODESIGN_ALLOCATE': codesign_allocate})
    unsigned.replace(output)
    print(f'built {output.name}: {len(chosen)} production objects linked', file=sys.stderr)
    return 0


if __name__ == '__main__':
    sys.exit(main())
