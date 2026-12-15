"""Bounded actor-scoped lobby summaries; no engine work or raw snapshots."""
import re
from invitation_service import uid, fail

LIMIT = 32
RULESET = re.compile(r"[a-z0-9._-]{1,80}", re.ASCII)
TEMPLATE = re.compile(r"[a-z0-9._-]{1,64}", re.ASCII)


def integer(value, lo, hi):
    return type(value) is int and lo <= value <= hi


class PlayerInbox:
    def __init__(self, store):
        self.store = store

    def list(self, actor, kind, after=None):
        try:
            actor = uid(actor)
            if kind not in ("matches", "invitations", "history"):
                raise ValueError("kind")
            if after is not None:
                after = uid(after)
        except (ValueError, TypeError, AttributeError):
            return fail("invalid_request")
        try:
            result = self.store.list_match_history(actor, after) if kind == "history" else self.store.list_inbox(actor, kind, after)
            if type(result) is not dict or set(result) != {"ok", "items", "next"} or result["ok"] is not True:
                return fail("unavailable")
            items, cursor = result["items"], result["next"]
            if type(items) is not list or len(items) > LIMIT:
                return fail("unavailable")
            previous = after or ""
            previous_key = None
            seen = set()
            for item in items:
                if type(item) is not dict or not self._valid(item, kind, actor):
                    return fail("unavailable")
                ident = uid(item["id"])
                if kind == "history":
                    key = (item["ended_epoch"], ident)
                    if ident == after or ident in seen or (previous_key is not None and key >= previous_key):
                        return fail("unavailable")
                    previous_key = key
                    seen.add(ident)
                elif ident <= previous:
                    return fail("unavailable")
                previous = ident
            if cursor is not None and (len(items) != LIMIT or cursor != previous):
                return fail("unavailable")
            return result
        except Exception:
            return fail("unavailable")

    @staticmethod
    def _valid(item, kind, actor):
        common = {"id", "opponent", "ruleset"}
        extra = {"seat", "revision", "active_seat", "winner"} if kind == "matches" else {"direction", "template", "expires_epoch"}
        if kind == "history":
            extra = {"seat", "revision", "winner", "reason", "ended_epoch"}
        if set(item) != common | extra or uid(item["opponent"]) == actor:
            return False
        if type(item["ruleset"]) is not str or not RULESET.fullmatch(item["ruleset"]):
            return False
        if kind == "history":
            return (integer(item["seat"], 0, 1) and integer(item["revision"], 0, 2147483647)
                    and integer(item["winner"], 0, 1) and item["reason"] in ("battle", "surrender", "timeout")
                    and integer(item["ended_epoch"], 1, 253402300799))
        if kind == "matches":
            return (integer(item["seat"], 0, 1) and integer(item["revision"], 0, 2147483647)
                    and integer(item["active_seat"], 0, 1) and integer(item["winner"], -1, 1))
        return (item["direction"] in ("incoming", "outgoing") and type(item["template"]) is str
                and TEMPLATE.fullmatch(item["template"]) is not None
                and integer(item["expires_epoch"], 0, 253402300799))
