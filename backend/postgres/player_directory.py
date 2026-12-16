"""Opt-in exact handle discovery for authenticated players; no account enumeration API."""
import re
from invitation_service import uid, fail

HANDLE = re.compile(r"[a-z][a-z0-9_]{2,23}", re.ASCII)


def valid_handle(value):
    return type(value) is str and HANDLE.fullmatch(value) is not None


class PlayerDirectory:
    def __init__(self, store):
        self.store = store

    def request(self, actor, operation, data):
        try:
            actor = uid(actor)
            if type(data) is not dict:
                raise ValueError("body")
            if operation == "profile":
                if data:
                    raise ValueError("body")
                result = self.store.get_profile(actor)
            elif operation == "register":
                if set(data) != {"handle", "discoverable"} or not valid_handle(data["handle"]) or type(data["discoverable"]) is not bool:
                    raise ValueError("profile")
                result = self.store.register_profile(actor, data["handle"], data["discoverable"])
            elif operation == "lookup":
                if set(data) != {"handle"} or not valid_handle(data["handle"]):
                    raise ValueError("lookup")
                result = self.store.lookup_profile(actor, data["handle"])
            else:
                raise ValueError("operation")
        except (ValueError, TypeError, AttributeError):
            return fail("invalid_request")
        except Exception:
            return fail("unavailable")
        try:
            if type(result) is not dict:
                return fail("unavailable")
            if result.get("ok") is False and result.get("code") in ("unavailable", "handle_taken", "handle_immutable"):
                return fail(result["code"])
            if operation == "lookup":
                if set(result) != {"ok", "player_id", "handle"} or result["ok"] is not True or uid(result["player_id"]) == actor or result["handle"] != data["handle"]:
                    return fail("unavailable")
            else:
                if set(result) != {"ok", "handle", "discoverable"} or result["ok"] is not True or not valid_handle(result["handle"]) or type(result["discoverable"]) is not bool:
                    return fail("unavailable")
                if operation == "register" and (result["handle"] != data["handle"] or result["discoverable"] != data["discoverable"]):
                    return fail("unavailable")
            return result
        except (ValueError, TypeError, KeyError):
            return fail("unavailable")
