"""Extract only verified named Settings PNGs for local visual inspection."""
from pathlib import Path
import importlib.util
import io
import tarfile
import sys

root=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('verifier',root/'tools/verify_diagnostic_package.py')
module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
package=Path(sys.argv[1]).resolve()
assert package.parent==root/'packages'
parts=module.ar_members(package.read_bytes())
payload=next(v for k,v in parts.items() if k.startswith('data.tar'))
output=root/'outputs'/'347-icon-preview';output.mkdir(parents=True,exist_ok=True)
with tarfile.open(fileobj=io.BytesIO(payload),mode='r:*') as archive:
    for member in archive.getmembers():
        if member.isfile() and member.name.endswith(('/MeiFlowPrefs.bundle/icon@3x.png','/MeiFlowPrefs.bundle/icon-dark@3x.png')):
            data=archive.extractfile(member).read();module.verify_rounded_icon(data,87)
            path=output/Path(member.name).name;path.write_bytes(data);print(path.relative_to(root))
