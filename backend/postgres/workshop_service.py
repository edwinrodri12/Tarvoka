"""Internal Workshop operations; no HTTP exposure or reviewer credentials."""
import hashlib
import re
import uuid
from map_admission import canonical_map, prepare_map, SIZES

STATES = {"pending", "approved", "rejected", "withdrawn", "revoked"}
DIGEST = re.compile(r"[0-9a-f]{64}")
RULESET = re.compile(r"[a-z0-9._-]{1,80}")
PAGE = 16


def uid(value):
    if type(value) is not str or str(uuid.UUID(value)) != value:
        raise ValueError("UUID")
    return value


def digest(value):
    return type(value) is str and DIGEST.fullmatch(value) is not None


def fail(code="unavailable"):
    return {"ok": False, "code": code}


class WorkshopStore:
    """Use trusted committed parameterized call (e.g. PostgresStore._call)."""
    def __init__(self, call):
        self.call = call

    def submit(self, *args):
        return self.call("SELECT tarvoka_online.submit_workshop_map(%s::uuid,%s::uuid,%s,%s,%s)", args)

    def status(self, actor, entry):
        return self.call("SELECT tarvoka_online.get_workshop_submission(%s::uuid,%s::uuid)", (actor, entry))

    def withdraw(self, actor, entry):
        return self.call("SELECT tarvoka_online.withdraw_workshop_map(%s::uuid,%s::uuid)", (actor, entry))

    def catalogue(self, ruleset, after):
        return self.call("SELECT tarvoka_online.list_workshop_maps(%s,%s::uuid)", (ruleset, after))

    def submissions(self, actor, ruleset, after):
        return self.call("SELECT tarvoka_online.list_own_workshop_submissions(%s::uuid,%s,%s::uuid)", (actor, ruleset, after))

    def download(self, ruleset, entry):
        return self.call("SELECT tarvoka_online.download_workshop_map(%s,%s::uuid)", (ruleset, entry))


class WorkshopService:
    def __init__(self, store, validate, ruleset):
        if type(ruleset) is not str or not RULESET.fullmatch(ruleset):
            raise ValueError("ruleset")
        self.store, self.validate, self.ruleset = store, validate, ruleset

    @staticmethod
    def _receipt(result, entry=None, expected_digest=None, required_status=None):
        if type(result) is not dict:
            return fail()
        if result.get("ok") is False and result.get("code") in ("unavailable", "invalid_map", "submission_conflict", "submission_limit"):
            return fail(result["code"])
        if set(result) != {"ok", "id", "map_id", "status"} or result["ok"] is not True:
            return fail()
        if (not uid(result["id"]) or not digest(result["map_id"]) or result["status"] not in STATES
                or (entry is not None and result["id"] != entry)
                or (expected_digest is not None and result["map_id"] != expected_digest)
                or (required_status is not None and result["status"] != required_status)):
            return fail()
        return result

    def submit(self, actor, entry, raw):
        try:
            actor, entry = uid(actor), uid(entry)
        except (ValueError, TypeError, AttributeError):
            return fail("invalid_request")
        prepared = prepare_map(raw, self.validate)
        if prepared.get("ok") is not True:
            return prepared
        try:
            result = self.store.submit(entry, actor, self.ruleset, prepared["map_id"], prepared["document"])
            # Same creator/ruleset/content can return the original submission ID.
            return self._receipt(result, expected_digest=prepared["map_id"])
        except Exception:
            return fail()

    def status(self, actor, entry):
        try:
            actor, entry = uid(actor), uid(entry)
            return self._receipt(self.store.status(actor, entry), entry=entry)
        except Exception:
            return fail()

    def withdraw(self, actor, entry):
        try:
            actor, entry = uid(actor), uid(entry)
            return self._receipt(self.store.withdraw(actor, entry), entry=entry, required_status="withdrawn")
        except Exception:
            return fail()

    @staticmethod
    def _page(result, after, own=False):
        if type(result) is not dict or set(result) != {"ok", "items", "next"} or result["ok"] is not True:
            return fail()
        items, cursor = result["items"], result["next"]
        if type(items) is not list or len(items) > PAGE:
            return fail()
        keys = {"id", "map_id", "title", "width", "height"}
        if own:
            keys.add("status")
        previous = after or ""
        for item in items:
            if type(item) is not dict or set(item) != keys:
                return fail()
            if (uid(item["id"]) <= previous or not digest(item["map_id"])
                    or type(item["title"]) is not str or not item["title"].strip() or len(item["title"]) > 80
                    or type(item["width"]) is not int or type(item["height"]) is not int
                    or (item["width"], item["height"]) not in SIZES
                    or (own and item["status"] not in STATES)):
                return fail()
            previous = item["id"]
        if cursor is not None and (len(items) != PAGE or cursor != previous):
            return fail()
        return result

    def catalogue(self, after=None):
        try:
            if after is not None:
                after = uid(after)
            return self._page(self.store.catalogue(self.ruleset, after), after)
        except Exception:
            return fail()

    def submissions(self, actor, after=None):
        try:
            actor = uid(actor)
            if after is not None:
                after = uid(after)
            return self._page(self.store.submissions(actor, self.ruleset, after), after, own=True)
        except Exception:
            return fail()

    def download(self, entry):
        try:
            entry = uid(entry)
            result = self.store.download(self.ruleset, entry)
            if type(result) is not dict or set(result) != {"ok", "id", "map_id", "document"} or result["ok"] is not True or result["id"] != entry:
                return fail()
            raw = result["document"].encode("utf-8")
            canonical, _, _ = canonical_map(raw)
            if raw != canonical or hashlib.sha256(raw).hexdigest() != result["map_id"]:
                return fail()
            return result
        except Exception:
            return fail()
