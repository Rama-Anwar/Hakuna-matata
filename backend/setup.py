from pathlib import Path
from getpass import getpass
import secrets
import sys
import re
p=Path(__file__).with_name('.env')
if not p.exists():
    text=p.with_name('.env.example').read_text(encoding='utf-8').replace('MASAR_STATE_SECRET=','MASAR_STATE_SECRET='+secrets.token_hex(32))
    p.write_text(text,encoding='utf-8')
    try:p.chmod(0o600)
    except OSError:pass
    print('Created private backend/.env. Keep this file; changing the state secret invalidates saved records.')
text=p.read_text(encoding='utf-8')
if '--generate-webhook-key' in sys.argv or '--rotate-webhook-key' in sys.argv:
    if '--rotate-webhook-key' not in sys.argv and any(line.startswith('MASAR_N8N_KEY=') and line.split('=',1)[1].strip() for line in text.splitlines()):
        raise SystemExit('A private n8n key already exists. Use --rotate-webhook-key to intentionally replace it at both ends.')
    key=secrets.token_urlsafe(32)
    text=re.sub(r'^MASAR_N8N_KEY=.*$',lambda _: 'MASAR_N8N_KEY='+key,text,flags=re.M)
    p.write_text(text,encoding='utf-8')
    print('A new private key was saved locally. Copy the next line into the Value field of the dedicated Masar Internal Webhook Auth credential in n8n. Keep it private and do not paste into chat.')
    print(key)
    raise SystemExit(0)
if not any(line.startswith('MASAR_N8N_KEY=') and line.split('=',1)[1].strip() for line in text.splitlines()):
    print('Enter the same private secret configured in the n8n Header Auth credential (or press Enter to test Firebase only).')
    key=getpass('n8n secret: ').strip()
    if key:
        if not key.isascii() or not all(c.isalnum() or c in '-_.' for c in key):raise SystemExit('Use a URL-safe random secret with A-Z, a-z, digits, hyphen, period or underscore.')
        p.write_text(text.replace('MASAR_N8N_KEY=','MASAR_N8N_KEY='+key),encoding='utf-8')
print('Configuration ready. Start: python -m uvicorn backend.server:app --host 127.0.0.1 --port 8000 --no-access-log')
