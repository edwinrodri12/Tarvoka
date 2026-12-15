"""WSGI transport adapter; no listener, TLS termination or deployment config.

A production HTTP server/proxy must reject ambiguous raw framing, cap headers,
set read deadlines, enforce TLS and apply pre-auth abuse limits before WSGI.
"""
from http import HTTPStatus
import json
import re

from match_service import MAX_BODY, failure

MAX_RESPONSE = 262144  # Match the Android HTTP body limit.
LENGTH = re.compile(r"(?:0|[1-9][0-9]{0,9})", re.ASCII)


class MatchWSGI:
    def __init__(self, service, workshop=None):
        self.service = service
        self.workshop = workshop

    def __call__(self, environ, start_response):
        try:
            status, result = self.dispatch(environ)
            if type(status) is not int or not (status == 200 or 400 <= status <= 599):
                raise ValueError("invalid response status")
            HTTPStatus(status)
            if type(result) is not dict or type(result.get("ok")) is not bool or result["ok"] != (status == 200):
                raise ValueError("invalid response envelope")
            data = json.dumps(result, ensure_ascii=True, separators=(",", ":"), allow_nan=False).encode("ascii")
            if len(data) > MAX_RESPONSE:
                raise ValueError("oversized response")
        except Exception:
            # Includes serialization faults. Never emit a partial success or
            # traceback; a committed order can be recovered with its exact UUID.
            status = 503
            data = b'{"ok":false,"code":"unavailable"}'
        headers = [("Content-Type", "application/json"), ("Content-Length", str(len(data))),
                   ("Cache-Control", "no-store"), ("X-Content-Type-Options", "nosniff")]
        if status == 401:
            headers.append(("WWW-Authenticate", "Bearer"))
        start_response(f"{status} {HTTPStatus(status).phrase}", headers)
        return [data]

    def dispatch(self, environ):
        method = environ.get("REQUEST_METHOD", "")
        target = environ.get("PATH_INFO", "")
        workshop = self.workshop if type(target) is str and target.startswith("/v1/workshop/") else None
        service = workshop if workshop is not None else self.service
        limit = workshop.body_limit(method, target) if workshop is not None else MAX_BODY
        if environ.get("QUERY_STRING"):
            return failure(404, "not_found")
        if environ.get("HTTP_TRANSFER_ENCODING") or environ.get("HTTP_CONTENT_ENCODING"):
            return failure(400, "invalid_request")
        raw_length = environ.get("CONTENT_LENGTH", "")
        if raw_length == "":
            if method == "POST":
                return failure(411, "length_required")
            length = 0
        elif type(raw_length) is not str or not LENGTH.fullmatch(raw_length):
            return failure(400, "invalid_request")
        else:
            length = int(raw_length)
        if length > limit:
            return failure(413, "invalid_request")
        if method == "POST":
            media = environ.get("CONTENT_TYPE", "")
            if not isinstance(media, str) or media.lower() not in ("application/json", "application/json; charset=utf-8"):
                return failure(415, "unsupported_media_type")
        elif length:
            return failure(400, "invalid_request")
        # Never read to EOF or consume bytes beyond the declared length.
        body = environ["wsgi.input"].read(length) if length else b""
        if type(body) is not bytes or len(body) != length:
            return failure(400, "invalid_request")
        return service.handle(method, target, environ.get("HTTP_AUTHORIZATION"), body)
