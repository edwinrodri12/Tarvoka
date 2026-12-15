"""Authenticated casual rooms. Only server-pinned templates are accepted."""
from invitation_service import TEMPLATE, uid, fail

STATUSES = frozenset(("waiting", "matched", "cancelled", "expired"))
ERRORS = frozenset(("unavailable", "invalid_request", "room_conflict", "room_limit"))


class PublicRooms:
    def __init__(self, store, catalogue, ruleset):
        self.store, self.catalogue, self.ruleset = store, catalogue, ruleset

    def create(self, actor, data):
        try:
            if type(data) is not dict or set(data) != {"id", "template", "mode"}:
                raise ValueError("envelope")
            actor, ticket = uid(actor), uid(data["id"])
            template, mode = data["template"], data["mode"]
            if type(template) is not str or not TEMPLATE.fullmatch(template) or mode not in ("room", "quick"):
                raise ValueError("template or mode")
        except (ValueError, TypeError, AttributeError):
            return fail("invalid_request")
        try:
            snapshot = self.catalogue.get(template)
            if type(snapshot) is not str or not 2 <= len(snapshot.encode("utf-8")) <= 1048576:
                return fail("template_unavailable")
            return self.receipt(self.store.create_public_ticket(ticket, actor, template, self.ruleset, mode, snapshot), ticket)
        except Exception:
            return fail("unavailable")

    def act(self, actor, ticket, action, data):
        try:
            actor, ticket = uid(actor), uid(ticket)
            if type(data) is not dict or data or action not in ("status", "join", "cancel"):
                raise ValueError("action")
        except (ValueError, TypeError, AttributeError):
            return fail("invalid_request")
        try:
            result = self.receipt(self.store.act_public_ticket(ticket, actor, self.ruleset, action), ticket)
            if result["ok"] and ((action == "join" and (result["code"] != "matched" or result["match_id"] != ticket))
                                 or (action == "cancel" and result["code"] == "waiting")):
                return fail("unavailable")
            return result
        except Exception:
            return fail("unavailable")

    @staticmethod
    def receipt(result, ticket):
        if type(result) is not dict:
            return fail("unavailable")
        code = result.get("code")
        if result.get("ok") is False and type(code) is str and code in ERRORS:
            return fail(code)
        if result.get("ok") is not True or type(code) is not str or code not in STATUSES or result.get("id") != ticket:
            return fail("unavailable")
        keys = {"ok", "code", "id", "match_id"} if code == "matched" else {"ok", "code", "id"}
        if set(result) != keys:
            return fail("unavailable")
        if code == "matched":
            try:
                uid(result["match_id"])
            except (ValueError, TypeError, AttributeError):
                return fail("unavailable")
        return result.copy()

    def list(self, actor, after):
        try:
            actor = uid(actor)
            if after is not None:
                after = uid(after)
        except (ValueError, TypeError, AttributeError):
            return fail("invalid_request")
        try:
            result = self.store.list_public_rooms(actor, self.ruleset, after)
            if type(result) is not dict or set(result) != {"ok", "items", "next"} or result["ok"] is not True:
                return fail("unavailable")
            items, cursor = result["items"], result["next"]
            if type(items) is not list or len(items) > 32:
                return fail("unavailable")
            previous = after
            for row in items:
                if type(row) is not dict or set(row) != {"id", "template", "expires"}:
                    return fail("unavailable")
                ident = uid(row["id"])
                if previous is not None and ident <= previous:
                    return fail("unavailable")
                if type(row["template"]) is not str or not TEMPLATE.fullmatch(row["template"]):
                    return fail("unavailable")
                if type(row["expires"]) is not int or not 1 <= row["expires"] <= 253402300799:
                    return fail("unavailable")
                previous = ident
            if cursor is not None and (len(items) != 32 or uid(cursor) != previous):
                return fail("unavailable")
            return result
        except Exception:
            return fail("unavailable")

    def recover(self, actor):
        try:
            actor = uid(actor)
        except (ValueError, TypeError, AttributeError):
            return fail("invalid_request")
        try:
            result = self.store.recover_public_ticket(actor, self.ruleset)
            if type(result) is not dict or set(result) != {"ok", "ticket"} or result["ok"] is not True:
                return fail("unavailable")
            ticket = result["ticket"]
            if ticket is not None:
                if type(ticket) is not dict or set(ticket) != {"id", "template", "mode"}:
                    return fail("unavailable")
                uid(ticket["id"])
                if type(ticket["template"]) is not str or not TEMPLATE.fullmatch(ticket["template"]) or ticket["mode"] not in ("room", "quick"):
                    return fail("unavailable")
            return result
        except Exception:
            return fail("unavailable")
