"""Non-secret connectivity and clock diagnostics; no login credentials needed."""
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime
from backend import firebase_auth
from backend.server import PROJECT

print('Configured Firebase project:', PROJECT)
print('Computer UTC time:', datetime.now(timezone.utc).isoformat(timespec='seconds'))
try:
    certs, ttl, date=firebase_auth.fetch_certificates()
    print('PASS: verified HTTPS certificate endpoint returned',len(certs),'Firebase signing certificates.')
    if date:
        skew=(datetime.now(timezone.utc)-parsedate_to_datetime(date)).total_seconds()
        print('Clock difference from Google (approx seconds):',round(skew))
        if abs(skew)>60:
            print('CHECK: Windows Settings > Time & language > Date & time > Set time automatically > Sync now.')
    else:
        print('Google did not return a Date header; clock difference unavailable.')
except firebase_auth.AuthError as exc:
    print('FAIL:',str(exc))
    print('Diagnostic category:',exc.reason)
    raise SystemExit(1)
