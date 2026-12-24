"""Restore the prebuilt, checksum-verified Flutter web bundle from the repository."""
import hashlib
import io
import json
from pathlib import Path
import zipfile

root = Path(__file__).resolve().parent.parent
dist = root / 'dist'
if (dist / 'index.html').is_file() and (dist / 'main.dart.js').is_file():
    print('Flutter website is ready.')
    raise SystemExit(0)
prebuilt = root / 'prebuilt'
manifest = json.loads((prebuilt / 'manifest.json').read_text(encoding='utf-8'))
buf = io.BytesIO()
for part in manifest['parts']:
    data = (prebuilt / part['name']).read_bytes()
    if len(data) != part['bytes'] or hashlib.sha256(data).hexdigest() != part['sha256']:
        raise SystemExit('Prebuilt website part is missing or corrupt: ' + part['name'])
    buf.write(data)
if buf.tell() != manifest['bytes'] or hashlib.sha256(buf.getvalue()).hexdigest() != manifest['sha256']:
    raise SystemExit('Prebuilt website checksum mismatch.')
buf.seek(0)
with zipfile.ZipFile(buf) as bundle:
    for name in bundle.namelist():
        target = (dist / name).resolve()
        if not target.is_relative_to(dist.resolve()):
            raise SystemExit('Unsafe file path in prebuilt web bundle.')
    bundle.extractall(dist)
print('Restored compiled Flutter website to dist/.')
