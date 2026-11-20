#!/bin/sh
# ARC ownership of alloc / init / new / copy / mutableCopy family selectors
# invoked by name (B25, 441). A method in one of these families returns +1.
# Calling it through an id-returning objc_msgSend cast (or a generic getter
# built on one) makes ARC assume +0 and leaks one retain per call: that kept
# every window's temporary Scene view (launch placeholder image), the Scene
# view controller and the suspend snapshot alive in SpringBoard. Each such
# invocation must hand the +1 to ARC with (__bridge_transfer id) on a
# void*-returning call, or send the message directly.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 - "$MF_ROOT" <<'PY'
import os,re,sys
root=sys.argv[1]
family=re.compile(r'@"(new[A-Z][A-Za-z:]*|alloc|allocWithZone:|copy|mutableCopy|copyWithZone:|mutableCopyWithZone:|init[A-Z][A-Za-z:]*)"')
# Lines that only describe a selector (ABI checks, method lookups, logs, declarations, literal lists).
descriptive=re.compile(r'SEL [A-Za-z]+ *=|HasExactMethod|Signature\(|IdentityMethod\(|InstanceMethod\(|MethodTypes\(|MFVerboseLog|NSLog\(|NSString \*[A-Za-z]+ *=|@\[|@\{|: *@"|\?: *@"|isEqual|containsString|hasPrefix|stringWithFormat|initializerName|initSelector|^\s*//|^\s*@"')
# A class method named init… is not in ARC's init family (the family covers
# instance methods), so it returns +0 and must NOT be transferred. Each entry
# was measured on a device: created inside an autorelease pool, observed
# through a weak reference, gone after the pool.
#   QQ 9.3.86, 2026-11-20: +[FADataLineTransferMgr initWithUid:].
measured_plus_zero={('QuickReply/App/MFPlatformQuickReplyRuntime.m','initWithUid:')}
failures=[]
for base in ('Runtime','SmallWindow','QuickReply','Barrage','prefs'):
    for directory,_,names in os.walk(os.path.join(root,base)):
        for name in names:
            if not name.endswith(('.m','.inc','.xm')): continue
            path=os.path.join(directory,name)
            lines=open(path,encoding='utf-8',errors='replace').read().split('\n')
            for i,line in enumerate(lines):
                if not family.search(line) or descriptive.search(line): continue
                if (os.path.relpath(path,root),family.search(line).group(1)) in measured_plus_zero: continue
                # The invocation statement: this line and 6 lines either side
                # (an alloc feeds the init that takes the +1 over a few lines later).
                window='\n'.join(lines[max(0,i-6):i+7])
                if '__bridge_transfer' in window: continue
                if 'NSSelectorFromString' not in window and 'sel_registerName' not in window: continue
                failures.append('%s:%d: %s'%(os.path.relpath(path,root),i+1,line.strip()[:120]))
if failures:
    print('selector family invoked without taking over its +1:')
    print('\n'.join(failures))
    sys.exit(1)
print('PASS selector family ownership: every alloc/init/new/copy family selector invoked by name hands its +1 to ARC')
PY
