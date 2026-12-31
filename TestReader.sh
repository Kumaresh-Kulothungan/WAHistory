#!/bin/zsh
set -eu
cd "${0:A:h}"
umask 077
d=$(mktemp -d "$HOME/Library/Caches/WAHistoryTest.XXXXXXXX")
trap 'rm -rf "$d"' EXIT
sed "s|Library/Application Support/WA History|Library/Caches/${d:t}/Archive|" Store.swift > "$d/Store.swift"
sed "s|Library/Group Containers/group.com.apple.usernoted/db2/db|Library/Caches/${d:t}/Fixture/db|" Reader.swift > "$d/Reader.swift"
grep -F "Library/Caches/${d:t}/Fixture/db" "$d/Reader.swift" >/dev/null
grep -F "Library/Caches/${d:t}/Archive" "$d/Store.swift" >/dev/null
swiftc -D FIXTURE -D READER Vault.swift Guard.swift -target "$(uname -m)-apple-macosx14.0" "$d/Store.swift" Capture.swift "$d/Reader.swift" -o "$d/TestReader"
cd "$d"
/usr/bin/python3 - <<'PY'
import os, time, sqlite3, plistlib, json, subprocess, pathlib
os.mkdir('Fixture')
f=sqlite3.connect('Fixture/db')
f.execute('pragma journal_mode=wal')
f.executescript("""
CREATE TABLE app (app_id INTEGER PRIMARY KEY,identifier TEXT);
CREATE TABLE record (rec_id INTEGER PRIMARY KEY,app_id INTEGER,uuid BLOB,delivered_date REAL,data BLOB);
INSERT INTO app VALUES(1,'net.whatsapp.WhatsApp');
""")
f.commit()
p=subprocess.Popen(['./TestReader'])
def wait_for(test, limit=5):
    end=time.monotonic()+limit
    while time.monotonic()<end:
        if p.poll() is not None: raise RuntimeError('Unexpected agent exit')
        try:
            with open('Archive/status.json') as fp: info=json.load(fp)
            if test(info): return
        except FileNotFoundError: pass
        time.sleep(.03)
    print(locals().get('info'),os.listdir('Archive')); raise RuntimeError('Expected file event did not arrive')
try:
    wait_for(lambda s:s['state']=='Running' and s['watching'])
    a=sqlite3.connect('file:Archive/history.sqlite?mode=ro',uri=True)
    def rows(): return a.execute('SELECT sealed,received FROM entries').fetchall()
    assert rows()==[]
    data=plistlib.dumps({'req':{'titl':'Fixture','body':'Event test'}},fmt=plistlib.FMT_BINARY)
    now=time.time()
    f.execute('INSERT INTO record VALUES(1,1,randomblob(16),?,?)',(now-978307200,data))
    f.commit()
    before=[pathlib.Path('Fixture/db'+s).read_bytes() for s in ('','-wal')]
    wait_for(lambda s:s['decoded']==1)
    assert len(rows())==1 and rows()[0][1]==now and len(rows()[0][0])>=93
    assert all(word not in pathlib.Path("Archive/history.sqlite").read_bytes() for word in (b"Event test",b"Fixture"))
    assert before==[pathlib.Path('Fixture/db'+s).read_bytes() for s in ('','-wal')]
    print('PASS. WAL event captured in %.3f s. Fixture database and WAL bytes unchanged by reader.'%(time.time()-now))
    f.execute('DELETE FROM record')
    f.commit()
    wait_for(lambda s:s['current']==0)
    assert len(rows())==1 and rows()[0][1]==now and len(rows()[0][0])>=93
    assert all(word not in pathlib.Path("Archive/history.sqlite").read_bytes() for word in (b"Event test",b"Fixture"))
    print('PASS. Background reader observed removal and preserved the preview.')
finally:
    p.terminate()
    p.wait(timeout=5)
    f.close()
PY
