"""Restore checksum-verified compiled Flutter web assets from the repository."""
import hashlib
import io
import json
from pathlib import Path
import shutil
import tempfile
import zipfile

root = Path(__file__).resolve().parent.parent
dist = root / 'dist'
prebuilt = root / 'prebuilt'
manifest_bytes = (prebuilt / 'manifest.json').read_bytes()
manifest = json.loads(manifest_bytes.decode('utf-8'))
revision = hashlib.sha256(manifest_bytes).hexdigest()
marker = dist / '.masar-bundle-sha256'
if (dist / 'index.html').is_file() and (dist / 'main.dart.js').is_file() and marker.is_file() and marker.read_text(encoding='utf-8').strip() == revision:
    print('Flutter website is ready.')
    raise SystemExit(0)

def extract(spec, destination):
    buf = io.BytesIO()
    for part in spec['parts']:
        data = (prebuilt / part['name']).read_bytes()
        if len(data) != part['bytes'] or hashlib.sha256(data).hexdigest() != part['sha256']:
            raise SystemExit('Prebuilt website part is missing or corrupt: ' + part['name'])
        buf.write(data)
    if buf.tell() != spec['bytes'] or hashlib.sha256(buf.getvalue()).hexdigest() != spec['sha256']:
        raise SystemExit('Prebuilt website checksum mismatch.')
    buf.seek(0)
    with zipfile.ZipFile(buf) as bundle:
        for name in bundle.namelist():
            target = (destination / name).resolve()
            if not target.is_relative_to(destination.resolve()):
                raise SystemExit('Unsafe file path in prebuilt web bundle.')
            bundle.extract(name, destination)

with tempfile.TemporaryDirectory(dir=root, prefix='.masar-restore-') as tmp:
    staging = Path(tmp) / 'dist'
    staging.mkdir()
    extract(manifest, staging)
    if 'update' in manifest:
        extract(manifest['update'], staging)
    (staging / '.masar-bundle-sha256').write_text(revision, encoding='utf-8')
    if dist.exists():
        shutil.rmtree(dist)
    staging.rename(dist)
print('Restored compiled Flutter website to dist/.')
