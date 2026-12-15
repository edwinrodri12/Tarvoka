"""Read-only scoped battle projection; never forward a private snapshot."""
import uuid

MAX_REVISION = 2147483647
MAX_SNAPSHOT_BYTES = 1048576
SIZES = {(10, 8), (24, 18), (40, 30)}
TILES = {"plain", "forest", "road", "mountain", "water"}
MASKS = {"visible", "explored", "unknown"}


def unavailable():
    return {"ok": False, "code": "unavailable"}


def integer(value, lo, hi):
    return type(value) is int and lo <= value <= hi


def validate_view(view, revision, seat):
    required = {"version", "revision", "active_seat", "winner", "units", "terrain", "fog"}
    if type(view) is not dict or set(view) not in (required, required | {"own_credits"}):
        return False
    if not integer(view["version"], 1, 1) or not integer(view["revision"], revision, revision):
        return False
    if not integer(view["active_seat"], 0, 1) or not integer(view["winner"], -1, 1):
        return False
    terrain, fog, units = view["terrain"], view["fog"], view["units"]
    if type(terrain) is not list or not terrain or type(terrain[0]) is not list or type(fog) is not list:
        return False
    w, h = len(terrain[0]), len(terrain)
    if (w, h) not in SIZES or len(fog) != h or type(units) is not list or len(units) > 256:
        return False
    for row, mask in zip(terrain, fog):
        if type(row) is not list or type(mask) is not list or len(row) != w or len(mask) != w:
            return False
        for tile, status in zip(row, mask):
            if type(tile) is not str or type(status) is not str or status not in MASKS:
                return False
            if (status == "unknown" and tile != "unknown") or (status != "unknown" and tile not in TILES):
                return False
    ids = set()
    for unit in units:
        if type(unit) is not dict or set(unit) != {"id", "faction", "hp", "pos", "role"}:
            return False
        if any(type(unit[k]) is not str or not 0 < len(unit[k]) <= 64 for k in ("id", "role")):
            return False
        if unit["id"] in ids or not integer(unit["faction"], 0, 1) or not integer(unit["hp"], 0, 100000):
            return False
        ids.add(unit["id"])
        pos = unit["pos"]
        if type(pos) is not list or len(pos) != 2 or not integer(pos[0], 0, w-1) or not integer(pos[1], 0, h-1):
            return False
        # A visible enemy must occupy a currently visible tile (not merely explored).
        if unit["faction"] != seat and fog[pos[1]][pos[0]] != "visible":
            return False
    return "own_credits" not in view or integer(view["own_credits"], 0, 100000)


def view_match(store, engine, *, match_id, actor_id, ruleset):
    """Caller supplies authenticated actor and server-pinned ruleset."""
    try:
        match_id, actor_id = str(uuid.UUID(str(match_id))), str(uuid.UUID(str(actor_id)))
    except (ValueError, TypeError, AttributeError):
        return {"ok": False, "code": "invalid_request"}
    try:
        data = store.load(match_id, actor_id)
        if type(data) is not dict or data.get("ok") is not True or data.get("code") != "ready":
            return unavailable()
        if data.get("ruleset") != ruleset:
            return {"ok": False, "code": "ruleset_mismatch"}
        seat, revision, snapshot = data.get("seat"), data.get("revision"), data.get("snapshot")
        if not integer(seat, 0, 1) or not integer(revision, 0, MAX_REVISION) or type(snapshot) is not str:
            return unavailable()
        if not 2 <= len(snapshot.encode("utf-8")) <= MAX_SNAPSHOT_BYTES:
            return unavailable()
        result = engine.view(snapshot, seat, revision)
        if type(result) is not dict or set(result) != {"ok", "view"} or result["ok"] is not True:
            return unavailable()
        if not validate_view(result["view"], revision, seat):
            return unavailable()
        if "resigned_seat" in data:
            resigned = data["resigned_seat"]
            if not integer(resigned, 0, 1) or result["view"]["winner"] != -1:
                return unavailable()
            result = {"ok": True, "view": dict(result["view"], winner=1-resigned)}
        if "deadline_epoch" in data or "timeout_claimable" in data:
            deadline, claimable = data.get("deadline_epoch"), data.get("timeout_claimable")
            view = result["view"]
            if not integer(deadline, 1, 253402300799) or type(claimable) is not bool or view["winner"] != -1 or (claimable and view["active_seat"] == seat):
                return unavailable()
            result = {"ok": True, "view": dict(view, deadline_epoch=deadline, timeout_claimable=claimable)}
        return result
    except Exception:
        return unavailable()
