"""JWT verification regression tests using a locally generated signing certificate."""
import time
import unittest
from datetime import datetime, timedelta, timezone
from unittest.mock import patch

import httpx
import jwt
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.x509.oid import NameOID
from backend import firebase_auth as a

class FirebaseVerification(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.private=rsa.generate_private_key(public_exponent=65537,key_size=2048)
        now=datetime.now(timezone.utc)
        name=x509.Name([x509.NameAttribute(NameOID.COMMON_NAME,'TEST ONLY')])
        cls.cert=x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(cls.private.public_key()).serial_number(x509.random_serial_number()).not_valid_before(now-timedelta(days=1)).not_valid_after(now+timedelta(days=1)).sign(cls.private,hashes.SHA256()).public_bytes(serialization.Encoding.PEM).decode()
    def token(self, **overrides):
        now=int(time.time())
        return jwt.encode({'sub':'qa-user','aud':'project','iss':'https://securetoken.google.com/project','iat':now,'exp':now+3600,'auth_time':now,**overrides},self.private,algorithm='RS256',headers={'kid':'test'})
    def test_valid_no_cache_header(self):
        with patch.object(a,'google_request',return_value=httpx.Response(200,json={'test':self.cert},request=httpx.Request('GET',a.CERT_URL))):
            self.assertEqual(a.Verifier().verify(self.token(),'project'),'qa-user')
    def test_wrong_project(self):
        with patch.object(a,'fetch_certificates',return_value=({'test':self.cert},300,None)):
            with self.assertRaises(a.AuthError) as ctx:a.Verifier().verify(self.token(aud='wrong-project'),'project')
            self.assertEqual(ctx.exception.status,401)
            self.assertIn('different Firebase project',str(ctx.exception))
    def test_clock_skew(self):
        with patch.object(a,'fetch_certificates',return_value=({'test':self.cert},300,None)):
            self.assertEqual(a.Verifier().verify(self.token(iat=int(time.time())+15),'project'),'qa-user')
            with self.assertRaises(a.AuthError) as ctx:a.Verifier().verify(self.token(iat=int(time.time())+300),'project')
            self.assertIn('clock',str(ctx.exception))
    def test_expired(self):
        with patch.object(a,'fetch_certificates',return_value=({'test':self.cert},300,None)):
            with self.assertRaises(a.AuthError) as ctx:a.Verifier().verify(self.token(exp=int(time.time())-600),'project')
            self.assertEqual(ctx.exception.status,401)
    def test_invalid_signature(self):
        other=rsa.generate_private_key(public_exponent=65537,key_size=2048)
        now=int(time.time());token=jwt.encode({'sub':'qa-user','aud':'project','iss':'https://securetoken.google.com/project','iat':now,'exp':now+3600,'auth_time':now},other,algorithm='RS256',headers={'kid':'test'})
        with patch.object(a,'fetch_certificates',return_value=({'test':self.cert},300,None)):
            with self.assertRaises(a.AuthError) as ctx:a.Verifier().verify(token,'project')
            self.assertEqual(ctx.exception.status,401)
    def test_certificate_timeout(self):
        with patch.object(a,'google_request',side_effect=httpx.ReadTimeout('private request data')):
            with self.assertRaises(a.AuthError) as ctx:a.Verifier().verify(self.token(),'project')
            self.assertEqual(ctx.exception.status,503)
            self.assertNotIn('private request data',str(ctx.exception))
    def test_cache_header(self):
        with patch.object(a,'google_request',return_value=httpx.Response(200,json={'test':self.cert},headers={'cache-control':'public, max-age=900'},request=httpx.Request('GET',a.CERT_URL))):
            _,ttl,_=a.fetch_certificates();self.assertEqual(ttl,900)
    def test_no_store(self):
        with patch.object(a,'google_request',return_value=httpx.Response(200,json={'test':self.cert},headers={'cache-control':'no-store, max-age=900'},request=httpx.Request('GET',a.CERT_URL))):
            _,ttl,_=a.fetch_certificates();self.assertEqual(ttl,0)
