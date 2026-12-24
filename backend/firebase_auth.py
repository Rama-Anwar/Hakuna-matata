"""Verify Firebase ID tokens using Google's HTTPS signing certificates."""
import logging
import re
import ssl
import sys
import threading
import time

import httpx
import certifi
import jwt
from cryptography import x509

CERT_URL = 'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com'
CLOCK_SKEW_SECONDS = 60
logger = logging.getLogger('uvicorn.error')

class AuthError(Exception):
    def __init__(self, status, message, reason):
        super().__init__(message)
        self.status = status
        self.reason = reason

def tls_context():
    # Windows may trust an organization CA that Python's bundled CA file lacks.
    # Verified HTTPS remains mandatory. Preserve the default CA behavior elsewhere.
    if sys.platform == 'win32':
        import truststore
        return truststore.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    return ssl.create_default_context(cafile=certifi.where())

def google_request(method, url, **kwargs):
    with httpx.Client(verify=tls_context(), timeout=20.0) as client:
        return client.request(method, url, **kwargs)

def fetch_certificates():
    try:
        response = google_request('GET', CERT_URL)
        response.raise_for_status()
        values = response.json()
        if not isinstance(values, dict) or not values or not all(
            isinstance(k, str) and isinstance(v, str) for k, v in values.items()
        ):
            raise ValueError('Invalid signing certificate response')
        # Missing or nonstandard cache-control must never break authentication.
        max_age = re.search(r'(?:^|[,;\s])max-age\s*=\s*"?(\d+)', response.headers.get('cache-control',''), re.I)
        ttl = min(3600, int(max_age.group(1))) if max_age else 0
        if re.search(r'\b(?:no-cache|no-store)\b', response.headers.get('cache-control',''), re.I):
            ttl=0
        return values, ttl, response.headers.get('date')
    except httpx.TimeoutException as exc:
        raise AuthError(503,'Firebase verification timed out. Check that this computer can reach Google and try again.',type(exc).__name__) from None
    except (httpx.HTTPError, ssl.SSLError, OSError) as exc:
        raise AuthError(503,'Cannot reach Google’s Firebase signing certificates over HTTPS. Check your internet, proxy or certificate settings.',type(exc).__name__) from None
    except (ValueError, TypeError, ImportError) as exc:
        raise AuthError(503,'Firebase signing certificates could not be read. Restart Masar and try again.',type(exc).__name__) from None

class Verifier:
    def __init__(self):
        self.certs = {}
        self.expires = 0.0
        self.lock = threading.Lock()

    def key(self, kid):
        with self.lock:
            if time.monotonic() >= self.expires or kid not in self.certs:
                certificates, ttl, _ = fetch_certificates()
                self.certs=certificates
                self.expires=time.monotonic()+ttl
            pem=self.certs.get(kid)
        if not pem:
            raise AuthError(401,'Firebase signing key was not recognized. Sign in again.','unknown_signing_key')
        try:
            return x509.load_pem_x509_certificate(pem.encode('ascii')).public_key()
        except (ValueError, TypeError, UnicodeError) as exc:
            raise AuthError(503,'Firebase returned an unreadable signing certificate. Try again shortly.',type(exc).__name__) from None

    def verify(self, token, project):
        try:
            if not token or len(token)>32768:
                raise jwt.InvalidTokenError()
            header = jwt.get_unverified_header(token)
            kid = header.get('kid')
            if header.get('alg')!='RS256' or not isinstance(kid,str) or not kid:
                raise jwt.InvalidTokenError()
            public = self.key(kid)
            claims=jwt.decode(
                token,public,algorithms=['RS256'],audience=project,
                issuer=f'https://securetoken.google.com/{project}',
                leeway=CLOCK_SKEW_SECONDS,
                options={'require':['exp','iat','sub','auth_time'],'strict_aud':True},
            )
            uid=claims['sub']
            if not isinstance(uid,str) or not uid or len(uid)>128 or '/' in uid:
                raise jwt.InvalidTokenError()
            if any(type(claims[k]) is not int for k in ('exp','iat','auth_time')):
                raise jwt.InvalidTokenError()
            if claims['auth_time']>time.time()+CLOCK_SKEW_SECONDS or claims['auth_time']<0:
                raise jwt.ImmatureSignatureError()
            return uid
        except AuthError:
            raise
        except (jwt.InvalidAudienceError,jwt.InvalidIssuerError) as exc:
            raise AuthError(401,'The login belongs to a different Firebase project. Check FIREBASE_PROJECT_ID in backend/.env.',type(exc).__name__) from None
        except jwt.ImmatureSignatureError as exc:
            raise AuthError(401,'Your computer clock appears out of sync with Firebase. Enable automatic date and time in Windows, sync now, then sign in again.',type(exc).__name__) from None
        except jwt.ExpiredSignatureError as exc:
            raise AuthError(401,'Firebase session expired or the computer clock is ahead. Sync automatic date and time, then sign in again.',type(exc).__name__) from None
        except (jwt.InvalidTokenError, KeyError, ValueError, TypeError) as exc:
            raise AuthError(401,'Firebase rejected the session token. Please sign in again.',type(exc).__name__) from None

verifier = Verifier()
