"""Offline signature verification with explicitly configured public keys.

No key discovery, token-controlled URLs, symmetric secrets or account setup.
"""
import base64
import json
import math
import re
import uuid

import jwt
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ec, rsa

KEY_ID = re.compile(r"[A-Za-z0-9._-]{1,128}", re.ASCII)
TOKEN = re.compile(r"[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+", re.ASCII)


def _unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("duplicate claim or header")
        result[key] = value
    return result


def _reject_constant(value):
    raise ValueError("nonfinite JSON")


def _finite_float(value):
    number = float(value)
    if not math.isfinite(number):
        raise ValueError("nonfinite JSON")
    return number


def _strict_segment(segment):
    raw = base64.b64decode(segment + '=' * (-len(segment) % 4), altchars=b'-_', validate=True)
    if base64.urlsafe_b64encode(raw).rstrip(b'=').decode('ascii') != segment:
        raise ValueError("noncanonical base64url")
    return raw


def _strict_object(segment):
    raw = _strict_segment(segment)
    value = json.loads(raw.decode('utf-8'), object_pairs_hook=_unique_object,
                       parse_constant=_reject_constant, parse_float=_finite_float)
    if type(value) is not dict:
        raise ValueError("JWT object required")
    # Do not rely on interpreter-specific JSON recursion limits.
    pending = [(value, 0)]
    while pending:
        node, depth = pending.pop()
        if depth > 32:
            raise ValueError("JWT nesting too deep")
        if isinstance(node, dict):
            pending.extend((child, depth + 1) for child in node.values())
        elif isinstance(node, list):
            pending.extend((child, depth + 1) for child in node)
    return value


class TokenVerifier:
    def __init__(self, *, issuer, audience, public_keys, role="authenticated",
                 max_lifetime=7200, leeway=15):
        if not isinstance(issuer, str) or not issuer.startswith("https://") or not isinstance(audience, str) or not audience:
            raise ValueError("invalid issuer/audience configuration")
        if not role or not 0 < max_lifetime <= 86400 or not 0 <= leeway <= 60:
            raise ValueError("invalid token policy")
        if not 1 <= len(public_keys) <= 16:
            raise ValueError("invalid key count")
        self.issuer, self.audience, self.role = issuer, audience, role
        self.max_lifetime, self.leeway = max_lifetime, leeway
        self.keys = {}
        for kid, (algorithm, pem) in public_keys.items():
            if not KEY_ID.fullmatch(kid) or algorithm not in ("RS256", "ES256"):
                raise ValueError("invalid key configuration")
            key = serialization.load_pem_public_key(pem)
            if algorithm == "RS256":
                valid = isinstance(key, rsa.RSAPublicKey) and key.key_size >= 2048
            else:
                valid = isinstance(key, ec.EllipticCurvePublicKey) and isinstance(key.curve, ec.SECP256R1)
            if not valid:
                raise ValueError("key type does not match algorithm")
            self.keys[kid] = (algorithm, key)

    def __call__(self, token):
        if type(token) is not str or len(token) > 8192 or not TOKEN.fullmatch(token):
            raise ValueError("invalid credential")
        try:
            # Unverified header only selects an explicitly trusted local key.
            encoded_header, encoded_claims, encoded_signature = token.split(".")
            header = _strict_object(encoded_header)
            _strict_object(encoded_claims)
            _strict_segment(encoded_signature)
            if not {"alg", "kid"} <= set(header) <= {"alg", "kid", "typ"}:
                raise ValueError("invalid header")
            if "typ" in header and header["typ"] != "JWT":
                raise ValueError("invalid token type")
            kid = header["kid"]
            if type(kid) is not str or kid not in self.keys:
                raise ValueError("unknown key")
            algorithm, key = self.keys[kid]
            if header["alg"] != algorithm:
                raise ValueError("algorithm mismatch")
            claims = jwt.decode(token, key, algorithms=[algorithm], issuer=self.issuer,
                                audience=self.audience, leeway=self.leeway,
                                options={"require": ["exp", "iat", "iss", "aud", "sub", "role"],
                                         "strict_aud": True, "verify_iat": True,
                                         "verify_nbf": True})
            if claims["role"] != self.role or any(type(claims[k]) is not int for k in ("iat", "exp")):
                raise ValueError("invalid claims")
            if "nbf" in claims and type(claims["nbf"]) is not int:
                raise ValueError("invalid claims")
            if not 0 < claims["exp"] - claims["iat"] <= self.max_lifetime:
                raise ValueError("invalid lifetime")
            actor = claims["sub"]
            if type(actor) is not str or str(uuid.UUID(actor)) != actor:
                raise ValueError("invalid subject")
            return actor
        except (jwt.InvalidTokenError, ValueError, TypeError, OverflowError, KeyError, RecursionError):
            # Never forward token contents or details of cryptographic failure.
            raise ValueError("invalid credential") from None
