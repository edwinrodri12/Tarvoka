"""Authenticated Workshop routes; no reviewer or public listener surface."""
import re
import json
from match_service import Admission, BEARER, MAX_TOKEN, MAX_BODY, canonical_uuid, failure, unique_object, reject_constant
from map_admission import MAX_BYTES
from workshop_feedback import MAX_FEEDBACK_BODY

SUBMISSION = re.compile(r"/v1/workshop/submissions/([0-9a-f-]{36})(/withdraw)?", re.ASCII)
OWN = re.compile(r"/v1/workshop/submissions(?:/after/([0-9a-f-]{36}))?", re.ASCII)
CATALOGUE = re.compile(r"/v1/workshop/maps(?:/after/([0-9a-f-]{36}))?", re.ASCII)
RATING = re.compile(r"/v1/workshop/maps/([0-9a-f-]{36})/rating", re.ASCII)
REPORT = re.compile(r"/v1/workshop/maps/([0-9a-f-]{36})/report", re.ASCII)
DOWNLOAD = re.compile(r"/v1/workshop/maps/([0-9a-f-]{36})", re.ASCII)


def route(method, target):
    if type(target) is not str or len(target) > 100:
        return None
    if target == '/v1/workshop/search':
        return ('search','POST',None)
    for pattern, operations in ((SUBMISSION, None), (OWN, ("submissions", "GET")), (CATALOGUE, ("catalogue", "GET")),
                                (DOWNLOAD, ("download", "GET")),
                                (RATING, ("summary", "GET") if method == "GET" else ("rate", "POST")),
                                (REPORT, ("report", "POST"))):
        matched = pattern.fullmatch(target)
        if not matched:
            continue
        try:
            ident = canonical_uuid(matched[1]) if matched[1] else None
        except ValueError:
            return None
        if operations is None:
            operations = (("withdraw", "POST") if matched[2] else
                          ("status", "GET") if method == "GET" else ("submit", "POST"))
        return (*operations, ident)
    return None


class WorkshopHTTP:
    def __init__(self, service, authenticate, admission=None, uploads=None, feedback=None):
        self.service, self.authenticate = service, authenticate
        self.feedback = feedback
        self.admission = admission if admission is not None else Admission(concurrent=4)
        # Native validation is more expensive than metadata queries.
        self.uploads = uploads if uploads is not None else Admission(concurrent=1, burst=2, per_second=1/60)

    @staticmethod
    def body_limit(method, target):
        selected = route(method, target)
        if selected and selected[0] in ("rate", "report") and method == "POST":
            return MAX_FEEDBACK_BODY
        return MAX_BYTES if selected and selected[:2] == ("submit", "POST") and method == "POST" else MAX_BODY

    def handle(self, method, target, authorization, body=b""):
        selected = route(method, target)
        if not selected:
            return failure(404, "not_found")
        operation, expected_method, ident = selected
        if method != expected_method:
            return failure(405, "method_not_allowed")
        if type(body) is not bytes or len(body) > self.body_limit(method, target):
            return failure(413, "invalid_request")
        if (method == "GET" and body) or (operation == "withdraw" and body.strip() != b"{}"):
            return failure(400, "invalid_request")
        if type(authorization) is not str or len(authorization) > MAX_TOKEN + 7:
            return failure(401, "unauthorized")
        credential = BEARER.fullmatch(authorization)
        if not credential or len(credential[1]) > MAX_TOKEN:
            return failure(401, "unauthorized")
        if not self.admission.slots.acquire(blocking=False):
            return failure(503, "busy")
        upload_lease = False
        try:
            try:
                actor = canonical_uuid(self.authenticate(credential[1]))
            except (ValueError, TypeError):
                return failure(401, "unauthorized")
            if not self.admission.allow(actor):
                return failure(429, "rate_limited")
            if operation == "submit":
                upload_lease = self.uploads.slots.acquire(blocking=False)
                if not upload_lease:
                    return failure(503, "busy")
                if not self.uploads.allow(actor):
                    return failure(429, "rate_limited")
                result = self.service.submit(actor, ident, body)
            elif operation in ("summary", "rate", "report"):
                if self.feedback is None:
                    return failure(404, "not_found")
                result = self.feedback.handle(operation, actor, ident, body)
            elif operation == "search":
                try:
                    data = json.loads(body.decode("utf-8"),object_pairs_hook=unique_object,parse_constant=reject_constant)
                except (ValueError,TypeError,RecursionError):
                    return failure(400,"invalid_request")
                result = self.service.search(data)
            elif operation == "status":
                result = self.service.status(actor, ident)
            elif operation == "withdraw":
                result = self.service.withdraw(actor, ident)
            elif operation == "submissions":
                result = self.service.submissions(actor, ident)
            elif operation == "catalogue":
                result = self.service.catalogue(ident)
            else:
                result = self.service.download(ident)
            if type(result) is dict and result.get("ok") is True:
                return 200, result
            code = result.get("code") if type(result) is dict else None
            status = {"invalid_request": 400, "invalid_map": 422, "submission_conflict": 409,
                      "submission_limit": 429, "feedback_limit": 429, "unavailable": 404}.get(code, 503)
            return failure(status, code if status != 503 else "unavailable")
        except Exception:
            return failure(503, "unavailable")
        finally:
            if upload_lease:
                self.uploads.slots.release()
            self.admission.slots.release()
