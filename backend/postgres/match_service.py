"""Transport-neutral authenticated match boundary; no public listener or auth provider."""
import json
import re
import threading
import time
import uuid

from authority_worker import canonical_order, submit
from projection_worker import view_match

MAX_BODY = 4096
MAX_TOKEN = 8192
ROUTE = re.compile(r"/v1/matches/([0-9a-f-]{36})(/orders)?", re.ASCII)
INVITE_ROUTE = re.compile(r"/v1/invitations/([0-9a-f-]{36})/(join|cancel)", re.ASCII)
INBOX_ROUTE = re.compile(r"/v1/inbox/(matches|invitations|history)(?:/after/([0-9a-f-]{36}))?", re.ASCII)
ROOM_ROUTE = re.compile(r"/v1/rooms(?:/after/([0-9a-f-]{36})|/([0-9a-f-]{36})(?:/(join|cancel))?)?", re.ASCII)
BEARER = re.compile(r"Bearer ([A-Za-z0-9._~+/=-]+)", re.ASCII | re.IGNORECASE)


def failure(status, code):
    return status, {"ok": False, "code": code}


def canonical_uuid(value):
    if type(value) is not str:
        raise ValueError("identity shape")
    normalized = str(uuid.UUID(value))
    if normalized != value:
        raise ValueError("identity canonical form")
    return normalized


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("duplicate key")
        result[key] = value
    return result


def reject_constant(value):
    raise ValueError("nonfinite JSON")


class Admission:
    """Bound in-flight work and per-actor request rate on one service instance.

    No active actor eviction; a full table rejects new actors until entries
    refill. A production gateway still needs distributed and pre-auth limits.
    """
    def __init__(self, concurrent=4, burst=20, per_second=1.0,
                 max_actors=4096, clock=time.monotonic):
        if concurrent < 1 or burst < 1 or per_second <= 0 or max_actors < 1:
            raise ValueError("admission configuration")
        self.slots = threading.BoundedSemaphore(concurrent)
        self.burst, self.rate, self.max_actors = burst, per_second, max_actors
        self.clock = clock
        self.entries = {}
        self.lock = threading.Lock()

    def allow(self, actor):
        with self.lock:
            now = self.clock()
            if actor not in self.entries and len(self.entries) >= self.max_actors:
                # Only evict buckets that would have fully refilled anyway.
                for key, (balance, updated) in list(self.entries.items()):
                    if balance + max(0, now - updated) * self.rate >= self.burst:
                        del self.entries[key]
                if len(self.entries) >= self.max_actors:
                    return False
            balance, updated = self.entries.get(actor, (self.burst, now))
            balance = min(self.burst, balance + max(0, now - updated) * self.rate)
            allowed = balance >= 1
            self.entries[actor] = (balance - int(allowed), now)
            return allowed


class MatchService:
    """authenticate(token) must verify credentials and return a canonical UUID.

    Never use decoded-but-unverified claims or a client-provided actor/ruleset.
    A future TLS HTTP adapter must cap headers/body BEFORE calling handle.
    """
    def __init__(self, store, engine, authenticate, ruleset, admission=None, invitations=None, inbox=None, directory=None, rooms=None, ranked=None):
        if not re.fullmatch(r"[a-z0-9._-]{1,80}", ruleset):
            raise ValueError("ruleset configuration")
        self.store, self.engine, self.authenticate = store, engine, authenticate
        self.ruleset = ruleset
        self.invitations = invitations
        self.inbox = inbox
        self.directory = directory
        self.rooms = rooms
        self.ranked = ranked
        self.admission = admission if admission is not None else Admission()

    def handle(self, method, target, authorization, body=b""):
        if type(target) is not str or len(target) > 80:
            return failure(404, "not_found")
        route = ROUTE.fullmatch(target)
        invitation = INVITE_ROUTE.fullmatch(target) if self.invitations is not None else None
        create = self.invitations is not None and target == "/v1/invitations"
        inbox = INBOX_ROUTE.fullmatch(target) if self.inbox is not None else None
        directory = {"/v1/profile": "profile" if method == "GET" else "register",
                     "/v1/players/lookup": "lookup"}.get(target) if self.directory is not None else None
        room = ROOM_ROUTE.fullmatch(target) if self.rooms is not None else None
        recover_room = self.rooms is not None and target == '/v1/rooms/active'
        ranked_action = {'/v1/ranked':'view','/v1/ranked/consent':'consent','/v1/ranked/queue':'queue_context' if method=='GET' else 'enqueue','/v1/ranked/queue/cancel':'queue_cancel'}.get(target) if self.ranked is not None else None
        room_action = None
        if room:
            room_action = ("list" if room[1] else (room[3] or "status") if room[2]
                           else "list" if method == "GET" else "create")
        if not route and not invitation and not create and not inbox and not directory and not room and not recover_room and not ranked_action:
            return failure(404, "not_found")
        try:
            match = canonical_uuid(route[1]) if route else None
            invite = canonical_uuid(invitation[1]) if invitation else None
            after = canonical_uuid(inbox[2]) if inbox and inbox[2] else None
            room_after = canonical_uuid(room[1]) if room and room[1] else None
            room_id = canonical_uuid(room[2]) if room and room[2] else None
        except ValueError:
            return failure(404, "not_found")
        expected_method = "GET" if inbox or recover_room or ranked_action in ("view","queue_context") or directory == "profile" or room_action in ("list","status") or (route and not route[2]) else "POST"
        if method != expected_method:
            return failure(405, "method_not_allowed")
        if type(body) is not bytes or len(body) > MAX_BODY:
            return failure(413, "invalid_request")
        if type(authorization) is not str or len(authorization) > MAX_TOKEN + 7:
            return failure(401, "unauthorized")
        credential = BEARER.fullmatch(authorization)
        if not credential or len(credential[1]) > MAX_TOKEN:
            return failure(401, "unauthorized")
        if not self.admission.slots.acquire(blocking=False):
            return failure(503, "busy")
        try:
            try:
                actor = canonical_uuid(self.authenticate(credential[1]))
            except (ValueError, TypeError):
                return failure(401, "unauthorized")
            except Exception:
                return failure(503, "unavailable")
            if not self.admission.allow(actor):
                return failure(429, "rate_limited")
            if method == "GET":
                if body:
                    return failure(400, "invalid_request")
                if ranked_action:
                    result = self.ranked.queue_context(actor) if ranked_action=="queue_context" else self.ranked.view(actor)
                elif recover_room:
                    result = self.rooms.recover(actor)
                elif room:
                    result = self.rooms.list(actor, room_after) if room_action == "list" else self.rooms.act(actor, room_id, "status", {})
                elif directory:
                    result = self.directory.request(actor, directory, {})
                elif inbox:
                    result = self.inbox.list(actor, inbox[1], after)
                else:
                    result = view_match(self.store, self.engine, match_id=match,
                                        actor_id=actor, ruleset=self.ruleset)
            else:
                try:
                    data = json.loads(body.decode("utf-8"), object_pairs_hook=unique_object,
                                      parse_constant=reject_constant)
                    if not route:
                        if type(data) is not dict:
                            raise ValueError("request envelope")
                    elif type(data) is not dict or set(data) != {"request_id", "order"}:
                        raise ValueError("request envelope")
                    if route:
                        request_id = canonical_uuid(data["request_id"])
                        canonical_order(data["order"])
                except (ValueError, TypeError, OverflowError, RecursionError):
                    return failure(400, "invalid_request")
                if ranked_action:
                    result = (self.ranked.enqueue(actor,data) if ranked_action=="enqueue" else self.ranked.cancel_ticket(actor,data) if ranked_action=="queue_cancel" else self.ranked.consent(actor,data))
                elif room:
                    result = self.rooms.create(actor, data) if room_action == "create" else self.rooms.act(actor, room_id, room_action, data)
                elif directory:
                    result = self.directory.request(actor, directory, data)
                elif create:
                    result = self.invitations.create(actor, data)
                elif invitation:
                    result = self.invitations.act(actor, invite, invitation[2], data)
                else:
                    result = submit(self.store, self.engine, match_id=match, actor_id=actor,
                                    request_id=request_id, order=data["order"], ruleset=self.ruleset)
            if result.get("ok") is True:
                return 200, result
            code = result.get("code")
            status = {"unavailable": 404, "invalid_request": 400, "invalid_order": 400,
                      "illegal_order": 422, "stale_revision": 409, "not_available": 409,
                      "request_id_conflict": 409, "ruleset_mismatch": 409,
                      "invalid_transition": 503, "template_unavailable": 404,
                      "invitation_conflict": 409, "invitation_limit": 429,
                      "handle_taken": 409, "handle_immutable": 409,
                      "room_conflict": 409, "room_limit": 429, "consent_required": 409}.get(code, 503)
            return status, result
        finally:
            self.admission.slots.release()
