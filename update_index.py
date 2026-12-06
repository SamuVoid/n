"""Recalculate MD5 hashes for indexed scripts; register new scripts in index.json first."""
import hashlib,json
from pathlib import Path
root=Path(__file__).resolve().parents[1]
p=root/'index.json'
index=json.loads(p.read_text())
ids=set()
for row in index['scripts']:
    path=root/'src'/row['lang']/(row['fileName']+'.lua')
    raw=path.read_bytes()
    header=json.loads(raw.splitlines()[0].decode()[3:])
    for key in ('id','ver','libVer'):
        assert header[key]==row[key], f'{path}: {key} mismatch'
    assert row['id'] not in ids, 'duplicate id'
    ids.add(row['id'])
    row['md5']=hashlib.md5(raw).hexdigest()
p.write_text(json.dumps(index,indent=2)+'\n')
print('Validated', len(ids), 'extension(s) and updated hashes.')
