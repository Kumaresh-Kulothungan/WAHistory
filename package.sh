#!/bin/zsh
set -eu
cd "${0:A:h}"
umask 022
mkdir -p dist
/usr/bin/python3 - <<'PY'
from pathlib import Path
from zipfile import ZipFile,ZipInfo,ZIP_DEFLATED
import hashlib
out=Path('dist/WAHistory-source.zip')
with ZipFile(out,'w') as z:
    for name in Path('Files.txt').read_text().splitlines():
        p=Path(name)
        assert p.name==name and not p.is_symlink() and p.is_file()
        assert p.suffix in ('.swift','.py','.sh','.command','.md','.svg','.entitlements','.icns','.png','.txt') or name in ('LICENSE','.gitignore')
        b=p.read_bytes()
        assert b'/' + b'Users/' not in b and b'PRIVATE ' + b'KEY-----' not in b
        entry=ZipInfo('WAHistory/'+name,(2026,1,1,0,0,0))
        entry.external_attr=(0o100755 if p.suffix in ('.sh','.command') else 0o100644)<<16
        z.writestr(entry,b,compress_type=ZIP_DEFLATED)
digest=hashlib.sha256(out.read_bytes()).hexdigest()
out.with_suffix('.zip.sha256').write_text(digest+'  '+out.name+'\n')
print(out,digest)
PY
