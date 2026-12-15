"""WSGI transport adapter; no listener, TLS termination or deployment config.

A production HTTP server/proxy must reject ambiguous raw framing, cap headers,
set read deadlines, enforce TLS and apply pre-auth abuse limits before WSGI.
"""
from http import HTTPStatus
import json
import re

from match_service import MAX_BODY, failure

LENGTH = re.compile(r"(?:0|[1-9][0-9]{0,9})", re.ASCII)


class MatchWSGI:
    def __init__(self, service):
        self.service = service

    def __call__(self, environ, start_response):
        try:
            status, result = self.dispatch(environ)
        except Exception:
            status, result = failure(503, "unavailable")
        data = json.dumps(result, ensure_ascii=True, separators=(",", ":"), allow_nan=False).encode("ascii")
        headers = [("Content-Type", "application/json"), ("Content-Length", str(len(data))),
                   ("Cache-Control", "no-store"), ("X-Content-Type-Options", "nosniff")]
        if status == 401:
            headers.append(("WWW-Authenticate", "Bearer"))
        start_response(f"{status} {HTTPStatus(status).phrase}", headers)
        return [data]

    def dispatch(self, environ):
        method = environ.get("REQUEST_METHOD", "")
        target = environ.get("PATH_INFO", "")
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
        if length > MAX_BODY:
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
        return self.service.handle(method, target, environ.get("HTTP_AUTHORIZATION"), body)
