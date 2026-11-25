#!/usr/bin/env python3
"""Generate immutable metadata from the original source tree for this build copy."""
from pathlib import Path
import hashlib,json,os,subprocess,sys
root,out=map(Path,sys.argv[1:])
excluded={'.git','.theos','packages','device-access','docs','tests','outputs','__pycache__','.playwright-cli','.claude'}
paths=sorted(p for p in root.rglob('*') if p.is_file() and not excluded.intersection(p.relative_to(root).parts)
    and (p.suffix in {'.m','.c','.h','.xm','.inc','.plist','.png'} or p.name in {'Makefile','control','build.sh','postinst','prerm','generate_build_identity.py'})
    and p.name!='MFBuildIdentity.generated.h')
digest=hashlib.sha256()
for path in paths:
    digest.update(str(path.relative_to(root)).encode()+b'\0'+path.read_bytes()+b'\0')
version=next(line.split(':',1)[1].strip() for line in (root/'control').read_text().splitlines() if line.startswith('Version:'))
git_env=os.environ.copy()
# Git metadata must not inherit an Xcode DeveloperDir that requires an
# interactive license prompt; the build itself still uses the caller's DeveloperDir for Theos/SDK selection.
git_env["DEVELOPER_DIR"] = "/Library/Developer/CommandLineTools"
head=subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True,env=git_env).strip()
dirty=bool(subprocess.check_output(['git','status','--porcelain'],cwd=root,text=True,env=git_env).strip())
values={'MFCandidatePackageVersion':version,'MFCandidateSourceSHA':digest.hexdigest(),'MFCandidateGitHead':head}
out.write_text(''.join(f'#define {key} @{json.dumps(value)}\n' for key,value in values.items())+f'#define MFCandidateDirty {"YES" if dirty else "NO"}\n')
