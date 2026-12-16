"""Trusted worker orchestration; not an HTTP endpoint or authentication provider."""
import hashlib
import json
import uuid

MAX_REVISION = 2147483647
MAX_ORDER_BYTES = 2048
MAX_SNAPSHOT_BYTES = 1048576

# Keep this wire contract aligned with MatchAuthorityV1 and OnlineClientProtocolV1.
# These are only shape/global bounds; actual map bounds, ownership and legality
# are still evaluated by Godot. Preserve raw valid numeric types for replay hashes.
ORDER_FIELDS = {
    "move": ({"unit", "x", "y"}, ("unit",)),
    "attack": ({"attacker", "defender"}, ("attacker", "defender")),
    "purchase": ({"role", "x", "y"}, ("role",)),
    "resupply": ({"unit"}, ("unit",)),
    "deploy_camp": ({"unit", "kind"}, ("unit",)),
    "attack_camp": ({"attacker", "x", "y"}, ("attacker",)),
    "end_turn": (set(), ()),
    "surrender": (set(), ()),
    "claim_timeout": (set(), ()),
}
CAMP_KINDS = {"suministros", "reconocimiento", "defensivo", "medico"}


def _coordinate(value, maximum):
    return type(value) in (int, float) and 0 <= value <= maximum and value == int(value)


def _validate_args(kind, args):
    if kind not in ORDER_FIELDS:
        raise ValueError("unknown order")
    keys, tokens = ORDER_FIELDS[kind]
    if set(args) != keys:
        raise ValueError("order arguments")
    if any(type(args[key]) is not str or not 0 < len(args[key]) <= 64 for key in tokens):
        raise ValueError("unit or role token")
    if kind == "deploy_camp" and (type(args["kind"]) is not str or args["kind"] not in CAMP_KINDS):
        raise ValueError("camp kind")
    if "x" in keys and not (_coordinate(args["x"], 39) and _coordinate(args["y"], 29)):
        raise ValueError("coordinate")


def canonical_order(order):
    if type(order) is not dict or set(order) != {"version", "revision", "kind", "args"}:
        raise ValueError("order envelope")
    if type(order["version"]) is not int or order["version"] != 1:
        raise ValueError("version")
    if type(order["revision"]) is not int or not 0 <= order["revision"] <= MAX_REVISION:
        raise ValueError("revision")
    if type(order["kind"]) is not str or type(order["args"]) is not dict:
        raise ValueError("order shape")
    _validate_args(order["kind"], order["args"])
    raw = json.dumps(order, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False)
    if len(raw.encode("utf-8")) > MAX_ORDER_BYTES:
        raise ValueError("order too large")
    return raw


def _uuid(value):
    return str(uuid.UUID(str(value)))


def _failure(code):
    return {"ok": False, "code": code}


def _public_receipt(result, expected):
    """Whitelist receipts: never forward private data or arbitrary diagnostics."""
    if type(result) is not dict:
        return _failure("unavailable")
    code = result.get("code")
    revision = result.get("revision")
    if (result.get("ok") is True and code == "accepted"
            and type(revision) is int and revision == expected + 1):
        return {"ok": True, "code": "accepted", "revision": revision}
    if result.get("ok") is False:
        if code in ("unavailable", "invalid_request", "ruleset_mismatch", "request_id_conflict", "invalid_transition"):
            return _failure(code)
        if code in ("stale_revision", "not_available", "illegal_order", "invalid_order") and type(revision) is int and 0 <= revision <= MAX_REVISION:
            return {"ok": False, "code": code, "revision": revision}
    return _failure("unavailable")


def submit(store, engine, *, match_id, actor_id, request_id, order, ruleset):
    """actor_id and ruleset are trusted server context, not client claims.

    Store methods perform committed transactions; engine returns an internal
    dict {ok, code, revision, snapshot?}. No persistence occurs on rejection.
    """
    try:
        match_id, actor_id, request_id = map(_uuid, (match_id, actor_id, request_id))
        raw = canonical_order(order)
        expected = order["revision"]
        digest = hashlib.sha256(raw.encode("utf-8")).hexdigest()
    except (ValueError, TypeError, OverflowError, RecursionError):
        return _failure("invalid_request")
    args = (match_id, actor_id, request_id, digest, expected, ruleset)
    try:
        # Terminal online event uses the same durable UUID receipt, but does
        # not modify the native combat snapshot or require the active turn.
        if order["kind"] == "surrender":
            return _public_receipt(store.surrender(*args), expected)
        if order["kind"] == "claim_timeout":
            return _public_receipt(store.claim_timeout(*args), expected)
        prepared = store.prepare(*args)
        if type(prepared) is not dict or prepared.get("ok") is not True or prepared.get("code") != "ready":
            return _public_receipt(prepared, expected)
        seat, snapshot = prepared.get("seat"), prepared.get("snapshot")
        if (type(seat) is not int or seat not in (0, 1) or type(prepared.get("revision")) is not int
                or prepared["revision"] != expected or type(snapshot) is not str
                or not 2 <= len(snapshot.encode("utf-8")) <= MAX_SNAPSHOT_BYTES):
            return _failure("unavailable")
        result = engine.apply(snapshot, seat, expected, raw)
        receipt = _public_receipt(result, expected)
        if not receipt["ok"]:
            # A competing worker may have accepted this same request after
            # our preflight; prefer its persisted receipt/conflict if present.
            refreshed = store.prepare(*args)
            if type(refreshed) is dict and refreshed.get("code") != "ready":
                return _public_receipt(refreshed, expected)
            return receipt
        candidate = result.get("snapshot")
        if type(candidate) is not str or not 2 <= len(candidate.encode("utf-8")) <= MAX_SNAPSHOT_BYTES:
            return _failure("invalid_transition")
        return _public_receipt(store.commit(*args, candidate), expected)
    except Exception:
        # Ambiguous commit errors are safely retryable using the SAME UUID.
        # Do not disclose exceptions, credentials or private snapshots.
        return _failure("unavailable")


class PostgresStore:
    """DB-API/psycopg-compatible connection factory; no embedded credentials."""
    def __init__(self, connect):
        self.connect = connect

    def _call(self, query, args):
        connection = self.connect()
        try:
            with connection.cursor() as cursor:
                cursor.execute(query, args)
                row = cursor.fetchone()
            if not row or type(row[0]) is not dict:
                raise ValueError("unexpected database response")
            connection.commit()  # acknowledgement only after COMMIT succeeds
            return row[0]
        except Exception:
            connection.rollback()
            raise
        finally:
            connection.close()

    def prepare(self, *args):
        return self._call("SELECT tarvoka_online.prepare_order(%s::uuid,%s::uuid,%s::uuid,%s,%s::bigint,%s)", args)

    def commit(self, *args):
        return self._call("SELECT tarvoka_online.commit_accepted_order(%s::uuid,%s::uuid,%s::uuid,%s,%s::bigint,%s,%s)", args)

    def load(self, match_id, actor_id):
        return self._call("SELECT tarvoka_online.load_match_for_actor(%s::uuid,%s::uuid)", (match_id, actor_id))

    def create_invitation(self, *args):
        return self._call("SELECT tarvoka_online.create_invitation(%s::uuid,%s::uuid,%s::uuid,%s,%s,%s)", args)

    def act_invitation(self, *args):
        return self._call("SELECT tarvoka_online.act_invitation(%s::uuid,%s::uuid,%s)", args)

    def list_inbox(self, actor_id, kind, after=None):
        return self._call("SELECT tarvoka_online.list_inbox(%s::uuid,%s,%s::uuid)", (actor_id, kind, after))

    def get_profile(self, actor):
        return self._call("SELECT tarvoka_online.get_profile(%s::uuid)", (actor,))

    def register_profile(self, actor, handle, discoverable):
        return self._call("SELECT tarvoka_online.register_profile(%s::uuid,%s,%s::boolean)", (actor, handle, discoverable))

    def lookup_profile(self, actor, handle):
        return self._call("SELECT tarvoka_online.lookup_profile(%s::uuid,%s)", (actor, handle))

    def create_public_ticket(self, *args):
        return self._call("SELECT tarvoka_online.create_public_ticket(%s::uuid,%s::uuid,%s,%s,%s,%s)", args)

    def act_public_ticket(self, *args):
        return self._call("SELECT tarvoka_online.act_public_ticket(%s::uuid,%s::uuid,%s,%s)", args)

    def list_public_rooms(self, *args):
        return self._call("SELECT tarvoka_online.list_public_rooms(%s::uuid,%s,%s::uuid)", args)

    def recover_public_ticket(self, actor, ruleset):
        return self._call("SELECT tarvoka_online.recover_public_ticket(%s::uuid,%s)", (actor, ruleset))

    def surrender(self, *args):
        return self._call("SELECT tarvoka_online.surrender_match(%s::uuid,%s::uuid,%s::text::uuid,%s,%s::bigint,%s)", args)

    def list_match_history(self, actor, after=None):
        return self._call("SELECT tarvoka_online.list_match_history(%s::uuid,%s::uuid)", (actor, after))

    def ranked_view(self, actor, ruleset):
        return self._call("SELECT tarvoka_online.ranked_view(%s::uuid,%s)", (actor,ruleset))

    def ranked_consent(self, actor, ruleset, season, opted_in):
        return self._call("SELECT tarvoka_online.ranked_consent(%s::uuid,%s,%s,%s::boolean)", (actor,ruleset,season,opted_in))

    def claim_timeout(self, *args):
        return self._call("SELECT tarvoka_online.claim_timeout(%s::uuid,%s::uuid,%s::uuid,%s,%s::bigint,%s)", args)

    def ranked_queue_context(self, actor, ruleset):
        return self._call("SELECT tarvoka_online.ranked_queue_context(%s::uuid,%s)", (actor,ruleset))

    def enqueue_ranked(self, *args):
        return self._call("SELECT tarvoka_online.enqueue_ranked(%s::uuid,%s::uuid,%s,%s,%s,%s::integer,%s)", args)

    def cancel_ranked_ticket(self, *args):
        return self._call("SELECT tarvoka_online.cancel_ranked_ticket(%s::uuid,%s::uuid,%s)", args)
