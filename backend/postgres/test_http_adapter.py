from io import BytesIO
import http.client
import json
import threading
import time
import unittest
from unittest.mock import MagicMock
from wsgiref.simple_server import make_server, WSGIRequestHandler

import jwt
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives import serialization
from http_adapter import MatchWSGI
from match_service import MatchService
from token_verifier import TokenVerifier

MATCH = "00000000-0000-0000-0000-000000000001"
ACTOR = "00000000-0000-0000-0000-000000000002"
REQUEST = "00000000-0000-0000-0000-000000000003"
PATH = "/v1/matches/" + MATCH + "/orders"
BODY = json.dumps({"request_id": REQUEST, "order": {"version": 1, "revision": 0, "kind": "end_turn", "args": {}}}).encode()


class QuietHandler(WSGIRequestHandler):
    def log_message(self, *args):
        pass


class HTTPTests(unittest.TestCase):
    def setUp(self):
        self.service = MagicMock()
        self.service.handle.return_value = (200, {"ok": True})
        self.app = MatchWSGI(self.service)

    def call(self, **overrides):
        env = {"REQUEST_METHOD": "POST", "PATH_INFO": PATH, "QUERY_STRING": "",
               "CONTENT_LENGTH": str(len(BODY)), "CONTENT_TYPE": "application/json",
               "HTTP_AUTHORIZATION": "Bearer token", "wsgi.input": BytesIO(BODY), **overrides}
        start = MagicMock()
        data = json.loads(b"".join(self.app(env, start)))
        status, headers = start.call_args.args
        return int(status.split()[0]), dict(headers), data

    def test_exact_dispatch_and_no_store(self):
        status, headers, data = self.call()
        self.assertEqual((status, data), (200, {"ok": True}))
        self.assertEqual(headers["Cache-Control"], "no-store")
        self.assertEqual(headers["Content-Type"], "application/json")
        self.service.handle.assert_called_once_with("POST", PATH, "Bearer token", BODY)

    def test_bad_lengths_and_short_body(self):
        for value, expected in (("", 411), ("-1", 400), ("1,2", 400), ("0002", 400), ("4097", 413), (str(len(BODY)+1), 400)):
            self.assertEqual(self.call(CONTENT_LENGTH=value)[0], expected)
        self.service.handle.assert_not_called()

    def test_reject_transport_ambiguity(self):
        for overrides, status in (({"HTTP_TRANSFER_ENCODING":"chunked"}, 400),
                                  ({"HTTP_CONTENT_ENCODING":"gzip"}, 400),
                                  ({"CONTENT_TYPE":"text/plain"}, 415),
                                  ({"QUERY_STRING":"actor=x"}, 404),
                                  ({"REQUEST_METHOD":"GET"}, 400)):
            self.assertEqual(self.call(**overrides)[0], status)
        self.service.handle.assert_not_called()

    def test_auth_challenge_and_generic_error(self):
        self.service.handle.return_value = (401, {"ok": False, "code": "unauthorized"})
        self.assertEqual(self.call()[1]["WWW-Authenticate"], "Bearer")
        self.service.handle.side_effect = RuntimeError("private exception")
        self.assertEqual(self.call()[2], {"ok": False, "code": "unavailable"})

    def test_real_loopback_signed_request(self):
        private = ec.generate_private_key(ec.SECP256R1())
        public = private.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)
        issuer = "https://auth.example.invalid/auth/v1"
        verifier = TokenVerifier(issuer=issuer, audience="authenticated", public_keys={"v1": ("ES256", public)})
        now = int(time.time())
        claims = {"iss":issuer,"aud":"authenticated","sub":ACTOR,"role":"authenticated","iat":now-1,"exp":now+60}
        token = jwt.encode(claims, private, algorithm="ES256", headers={"kid":"v1"})
        store, engine = MagicMock(), MagicMock()
        store.prepare.return_value = {"ok": True, "code": "accepted", "revision": 1}
        app = MatchWSGI(MatchService(store, engine, verifier, "pinned-v1"))
        with make_server("127.0.0.1", 0, app, handler_class=QuietHandler) as server:
            worker = threading.Thread(target=server.serve_forever, daemon=True)
            worker.start()
            try:
                for auth, expected in (("Bearer invalid", 401), ("Bearer " + token, 200)):
                    client = http.client.HTTPConnection("127.0.0.1", server.server_port, timeout=3)
                    try:
                        client.request("POST", PATH, BODY, {"Authorization":auth,"Content-Type":"application/json"})
                        response = client.getresponse()
                        self.assertEqual(response.status, expected)
                        self.assertEqual(response.getheader("Cache-Control"), "no-store")
                        response.read()
                    finally:
                        client.close()
                self.assertEqual(store.prepare.call_args.args[:3], (MATCH, ACTOR, REQUEST))
                self.assertEqual(store.prepare.call_count, 1)
                engine.apply.assert_not_called()
            finally:
                server.shutdown()
                worker.join(3)
            self.assertFalse(worker.is_alive())


if __name__ == "__main__":
    unittest.main(verbosity=2)
