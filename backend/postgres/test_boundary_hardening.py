"""Regression for ambiguous signed JSON and malformed internal HTTP replies."""
import base64
import json
import time
import unittest
from unittest.mock import MagicMock

import jwt
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec
from jwt.algorithms import ECAlgorithm
from http_adapter import MatchWSGI, MAX_RESPONSE
from token_verifier import TokenVerifier

ACTOR = '00000000-0000-0000-0000-000000000001'
ISSUER = 'https://auth.example.invalid'
HEADER = b'{"alg":"ES256","kid":"qa"}'


def b64(raw):
    return base64.urlsafe_b64encode(raw).rstrip(b'=')


class SignedJSONTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.key = ec.generate_private_key(ec.SECP256R1())
        public = cls.key.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)
        cls.verify = TokenVerifier(issuer=ISSUER, audience='authenticated', public_keys={'qa':('ES256',public)})

    def setUp(self):
        now = int(time.time())
        self.claims = {'iss':ISSUER,'aud':'authenticated','sub':ACTOR,'role':'authenticated','iat':now-1,'exp':now+60}
        self.payload = json.dumps(self.claims).encode()

    def sign(self, header=HEADER, payload=None):
        msg = b64(header)+b'.'+b64(self.payload if payload is None else payload)
        return (msg+b'.'+b64(ECAlgorithm(ECAlgorithm.SHA256).sign(msg,self.key))).decode()

    def reject(self, token):
        with self.assertRaisesRegex(ValueError, '^invalid credential$'):
            self.verify(token)

    def test_normal_tokens_and_finite_extra_claims(self):
        self.assertEqual(self.verify(self.sign()),ACTOR)
        claims={**self.claims,'custom':{'ratio':1.25,'flag':True}}
        self.assertEqual(self.verify(jwt.encode(claims,self.key,algorithm='ES256',headers={'kid':'qa'})),ACTOR)

    def test_duplicate_header(self):
        self.reject(self.sign(header=b'{"alg":"ES256","kid":"other","kid":"qa"}'))

    def test_duplicate_subject_and_nested_claim(self):
        for prefix in (b'{"sub":"other",',b'{"custom":{"x":1,"x":2},'):
            self.reject(self.sign(payload=prefix+self.payload[1:]))

    def test_nonfinite_and_overflow(self):
        for value in (b'NaN',b'Infinity',b'-Infinity',b'1e999'):
            self.reject(self.sign(payload=b'{"custom":'+value+b','+self.payload[1:]))

    def test_invalid_utf8_and_nonobject(self):
        self.reject(self.sign(payload=b'{"custom":"\xff",'+self.payload[1:]))
        self.reject(self.sign(payload=b'[]'))

    def test_deeply_nested_claim(self):
        self.reject(self.sign(payload=b'{"custom":'+b'['*1100+b'0'+b']'*1100+b','+self.payload[1:]))

    def test_noncanonical_signature_base64(self):
        token=self.sign(); alphabet='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'
        # ES256 signatures are 64 bytes, so last base64url character has 4 unused bits.
        self.assertEqual(alphabet.index(token[-1]) % 16,0)
        alternate=token[:-1]+alphabet[alphabet.index(token[-1])+1]
        self.reject(alternate)


class ResponseTests(unittest.TestCase):
    def call(self, response):
        service=MagicMock();service.handle.return_value=response
        start=MagicMock();app=MatchWSGI(service)
        data=b''.join(app({'REQUEST_METHOD':'GET','PATH_INFO':'/v1/profile'},start))
        status,headers=start.call_args.args
        self.assertEqual(dict(headers)['Content-Length'],str(len(data)))
        self.assertEqual(dict(headers)['Cache-Control'],'no-store')
        return int(status.split()[0]),json.loads(data)

    def test_nonserializable_and_nonfinite_response(self):
        for bad in (float('nan'),float('inf'),object(),{1,2}):
            self.assertEqual(self.call((200,{'ok':True,'value':bad})),(503,{'ok':False,'code':'unavailable'}))

    def test_status_and_envelope_consistency(self):
        for response in ((999,{'ok':False}),(302,{'ok':False}),(True,{'ok':True}),(200,{'ok':1}),(200,{'ok':False}),(503,{'ok':True}),(200,[]),(200,None)):
            self.assertEqual(self.call(response),(503,{'ok':False,'code':'unavailable'}))

    def test_response_size_and_normal_success(self):
        self.assertEqual(self.call((200,{'ok':True,'data':'x'*MAX_RESPONSE})),(503,{'ok':False,'code':'unavailable'}))
        self.assertEqual(self.call((200,{'ok':True,'code':'accepted','revision':2})),(200,{'ok':True,'code':'accepted','revision':2}))
        self.assertEqual(self.call((409,{'ok':False,'code':'stale_revision','revision':2})),(409,{'ok':False,'code':'stale_revision','revision':2}))


if __name__=='__main__': unittest.main(verbosity=2)
