import json
import time
import unittest
from unittest.mock import MagicMock

import jwt
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec, rsa

from token_verifier import TokenVerifier
from match_service import MatchService

ISSUER = "https://auth.example.invalid/auth/v1"
ACTOR = "00000000-0000-0000-0000-000000000002"


def pem(key):
    return key.public_key().public_bytes(serialization.Encoding.PEM,
                                         serialization.PublicFormat.SubjectPublicKeyInfo)


class TokenTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rsa = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        cls.ec = ec.generate_private_key(ec.SECP256R1())
        cls.foreign = ec.generate_private_key(ec.SECP256R1())
        cls.keys = {"rsa-v1": ("RS256", pem(cls.rsa)), "ec-v2": ("ES256", pem(cls.ec))}
        cls.verifier = TokenVerifier(issuer=ISSUER, audience="authenticated", public_keys=cls.keys, leeway=0)

    def make(self, overrides=None, *, key=None, alg="ES256", headers=None, remove=()):
        now = int(time.time())
        claims = {"iss": ISSUER, "aud": "authenticated", "sub": ACTOR,
                  "role": "authenticated", "iat": now-1, "exp": now+120}
        claims.update(overrides or {})
        for name in remove:
            claims.pop(name)
        return jwt.encode(claims, self.ec if key is None else key, algorithm=alg,
                          headers={"kid": "ec-v2", **(headers or {})})

    def reject(self, token):
        with self.assertRaisesRegex(ValueError, "^invalid credential$"):
            self.verifier(token)

    def test_signatures_and_rotation(self):
        self.assertEqual(self.verifier(self.make()), ACTOR)
        self.assertEqual(self.verifier(self.make(key=self.rsa, alg="RS256", headers={"kid": "rsa-v1"})), ACTOR)

    def test_wrong_key(self):
        self.reject(self.make(key=self.foreign))

    def test_unknown_kid_and_algorithm_mismatch(self):
        self.reject(self.make(headers={"kid": "unknown"}))
        self.reject(self.make(key=self.rsa, alg="RS256"))

    def test_no_none_or_hmac(self):
        self.reject(self.make(key="local-secret-at-least-32-bytes-long", alg="HS256"))
        self.reject(self.make(key="", alg="none"))

    def test_no_remote_or_embedded_keys(self):
        for header in ({"jku": "https://example.invalid/keys"}, {"jwk": {}}, {"x5u": "https://example.invalid/cert"}):
            self.reject(self.make(headers=header))

    def test_issuer_audience_role(self):
        for claims in ({"iss": "https://other.invalid"}, {"aud": "other"},
                       {"aud": ["authenticated"]}, {"role": "service_role"}):
            self.reject(self.make(claims))

    def test_expiry_future_and_lifetime(self):
        now = int(time.time())
        for claims in ({"iat": now-100, "exp": now-1}, {"iat": now+60},
                       {"nbf": now+60}, {"exp": now+7201}, {"iat": now, "exp": now}):
            self.reject(self.make(claims))

    def test_required_claims_and_numeric_types(self):
        for claim in ("exp", "iat", "iss", "aud", "sub", "role"):
            self.reject(self.make(remove=(claim,)))
        self.reject(self.make({"exp": str(int(time.time())+60)}))
        self.reject(self.make({"iat": True}))

    def test_bad_subject_and_token_shape(self):
        self.reject(self.make({"sub": "not-a-uuid"}))
        self.reject(self.make({"sub": ACTOR.replace("-", "")}))
        for token in (None, "a.b", "x"*8193, "a.b.c\n"):
            self.reject(token)

    def test_real_signature_bound_to_match_service(self):
        store, engine = MagicMock(), MagicMock()
        store.prepare.return_value = {"ok": True, "code": "accepted", "revision": 1}
        service = MatchService(store, engine, self.verifier, "pinned-v1")
        match = "00000000-0000-0000-0000-000000000001"
        request = "00000000-0000-0000-0000-000000000003"
        path = "/v1/matches/" + match + "/orders"
        body = json.dumps({"request_id": request, "order": {"version": 1, "revision": 0, "kind": "end_turn", "args": {}}}).encode()
        self.assertEqual(service.handle("POST", path, "Bearer " + self.make(key=self.foreign), body)[0], 401)
        store.prepare.assert_not_called()
        self.assertEqual(service.handle("POST", path, "Bearer " + self.make(), body)[0], 200)
        self.assertEqual(store.prepare.call_args.args[:3], (match, ACTOR, request))
        engine.apply.assert_not_called()

    def test_configuration_rejects_wrong_key_type(self):
        with self.assertRaises(ValueError):
            TokenVerifier(issuer=ISSUER, audience="authenticated", public_keys={"wrong": ("RS256", pem(self.ec))})


if __name__ == "__main__":
    unittest.main(verbosity=2)
