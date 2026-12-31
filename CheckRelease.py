"""Fail closed on stray private data. Never print matches or author details."""
from pathlib import Path
import subprocess, sys, zipfile, re
markers=[str(Path.home()).encode(),b'/' + b'Users/',b'BEGIN ' + b'PRIVATE KEY',b'BEGIN OPENSSH ' + b'PRIVATE KEY']
for key in ['GIT_AUTHOR_IDENT','GIT_COMMITTER_IDENT']:
    result=subprocess.run(['git','var',key],capture_output=True)
    match=re.search(rb'<([^>]+)>',result.stdout)
    if match: markers.append(match[1])
if len(Path.home().name)>=6:
    markers.append(('/'+Path.home().name+'/').encode())
for path in sys.argv[1:]:
    with zipfile.ZipFile(path) as z:
        for member in z.infolist():
            name=Path(member.filename)
            if name.is_absolute() or set(name.parts).intersection(['..','.git','__MACOSX','.DS_Store']) or name.suffix in ['.pub','.se','.sqlite','.bookmark','.pem','.log','.key'] or name.name in ['WebApps.txt','status.json']:
                sys.exit('Unexpected private or metadata file in ZIP')
            data=(member.filename.encode()+z.read(member)).lower()
            if any(value.lower() in data for value in markers):
                sys.exit('Potential private identifier in '+name.name)
        print('Passed release privacy checks:',len(z.infolist()),'items')

if len(sys.argv)==3:
    with zipfile.ZipFile(sys.argv[1]) as source, zipfile.ZipFile(sys.argv[2]) as app:
        prefix='Install WA History.app/Contents/Helpers/WA History.app/Contents/Resources/Source/'
        embedded={name[len(prefix):] for name in app.namelist() if name.startswith(prefix) and not name.endswith('/')}
        if embedded!={Path(name).name for name in source.namelist()} or any(app.read(prefix+Path(name).name)!=source.read(name) for name in source.namelist()):
            sys.exit('Embedded source differs from release source')
        print('Embedded and standalone source files match')
