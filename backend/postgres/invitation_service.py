"""Private invitation orchestration. Trusted actor and map catalogue only."""
import re
import uuid

TEMPLATE = re.compile(r"[a-z0-9._-]{1,64}", re.ASCII)


def uid(value):
    if type(value) is not str or str(uuid.UUID(value)) != value:
        raise ValueError("invalid UUID")
    return value


def fail(code):
    return {"ok": False, "code": code}


class Invitations:
    def __init__(self, store, catalogue, ruleset):
        self.store, self.catalogue, self.ruleset = store, catalogue, ruleset

    def create(self, actor, data):
        try:
            if type(data) is not dict or set(data) != {"invitation_id", "invitee_id", "template"}:
                raise ValueError("envelope")
            actor, invite, invitee = map(uid, (actor, data["invitation_id"], data["invitee_id"]))
            template = data["template"]
            if actor == invitee or type(template) is not str or not TEMPLATE.fullmatch(template):
                raise ValueError("invitation")
        except (ValueError, TypeError, AttributeError):
            return fail("invalid_request")
        try:
            snapshot = self.catalogue.get(template)
            if type(snapshot) is not str or not 2 <= len(snapshot.encode("utf-8")) <= 1048576:
                return fail("template_unavailable")
            result = self.store.create_invitation(invite, actor, invitee, template, self.ruleset, snapshot)
            return self._receipt(result, invite, {"pending", "joined"})
        except Exception:
            return fail("unavailable")

    def act(self, actor, invite, action, data):
        try:
            actor, invite = map(uid, (actor, invite))
            if type(data) is not dict or data or action not in ("join", "cancel"):
                raise ValueError("action")
        except (ValueError, TypeError, AttributeError):
            return fail("invalid_request")
        try:
            result = self.store.act_invitation(invite, actor, action)
            return self._receipt(result, invite, {"joined"} if action == "join" else {"cancelled"})
        except Exception:
            return fail("unavailable")

    @staticmethod
    def _receipt(result, invite, allowed):
        if type(result) is not dict:
            return fail("unavailable")
        code = result.get("code")
        if result.get("ok") is True and code in allowed and result.get("invitation_id") == invite:
            receipt = {"ok": True, "code": code, "invitation_id": invite}
            if code == "joined":
                if result.get("match_id") != invite:
                    return fail("unavailable")
                receipt["match_id"] = invite
            return receipt
        if result.get("ok") is False and code in ("unavailable", "invalid_request", "invitation_conflict", "invitation_limit"):
            return fail(code)
        return fail("unavailable")
