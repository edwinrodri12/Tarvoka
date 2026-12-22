extends RefCounted
# Local authoritative match boundary. No transport, account or storage credentials.
# The host supplies the authenticated seat; it is NEVER parsed from an order.
const Fields = preload("res://scripts/core/DocumentFields.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Vision = preload("res://scripts/core/Visibility.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const VERSION := 1
const MAX_ORDER_BYTES := 2048
const MAX_REVISION := 2147483647

var _state: Dictionary = {}
var _revision: int = 0

# Only a trusted host may call restore. Persistence must eventually bind the
# snapshot and revision in one atomic transaction, not accept client saves.
func restore(raw: String, revision: int = 0) -> bool:
    if not _state.is_empty() or revision < 0 or revision > MAX_REVISION:
        return false
    var decoded: Dictionary = Codec.decode(raw)
    if decoded.is_empty() or Codec.encode(decoded).is_empty():
        return false
    _state = decoded
    _revision = revision
    return true

func checkpoint() -> Dictionary:
    # INTERNAL ONLY. Never send this to a player.
    return {"revision": _revision, "snapshot": Codec.encode(_state)} if not _state.is_empty() else {}

static func whole(v: Variant, lo: int, hi: int) -> bool:
    return Fields.whole(v, lo, hi)

static func token(v: Variant) -> bool:
    return Fields.token(v)

static func exact_keys(d: Dictionary, required: Array) -> bool:
    return Fields.exact_keys(d, required)

func submit(seat: int, raw: String) -> Dictionary:
    if _state.is_empty() or seat not in [0, 1]:
        return {"ok": false, "code": "unavailable"}
    if raw.to_utf8_buffer().size() > MAX_ORDER_BYTES:
        return _reply(false, "invalid_order")
    var parser := JSON.new()
    if parser.parse(raw) != OK:
        return _reply(false, "invalid_order")
    var parsed: Variant = parser.data
    if not parsed is Dictionary:
        return _reply(false, "invalid_order")
    var order: Dictionary = parsed
    if not exact_keys(order, ["version", "revision", "kind", "args"]):
        return _reply(false, "invalid_order")
    if not whole(order["version"], VERSION, VERSION) or not whole(order["revision"], 0, MAX_REVISION):
        return _reply(false, "invalid_order")
    if int(order["revision"]) != _revision:
        return _reply(false, "stale_revision")
    if _revision == MAX_REVISION or _state["winner"] != -1 or _state["faction"] != seat:
        return _reply(false, "not_available")
    if not order["kind"] is String or not order["args"] is Dictionary:
        return _reply(false, "invalid_order")
    var args: Dictionary = order["args"]
    var result: Dictionary = {}
    match order["kind"]:
        "move":
            if not exact_keys(args, ["unit", "x", "y"]) or not token(args["unit"]):
                return _reply(false, "invalid_order")
            var size := Rules.map_size(_state["terrain"])
            if not whole(args["x"], 0, size.x - 1) or not whole(args["y"], 0, size.y - 1):
                return _reply(false, "invalid_order")
            result = Session.move(_state, args["unit"], Vector2i(int(args["x"]), int(args["y"])))
        "attack":
            if not exact_keys(args, ["attacker", "defender"]) or not token(args["attacker"]) or not token(args["defender"]):
                return _reply(false, "invalid_order")
            result = Session.attack(_state, args["attacker"], args["defender"])
        "purchase":
            if not exact_keys(args, ["role", "x", "y"]) or not token(args["role"]) or not _valid_cell(args):
                return _reply(false, "invalid_order")
            result = Session.purchase(_state, Vector2i(int(args["x"]), int(args["y"])), args["role"])
        "resupply":
            if not exact_keys(args, ["unit"]) or not token(args["unit"]):
                return _reply(false, "invalid_order")
            result = Session.resupply(_state, args["unit"])
        "deploy_camp":
            if not exact_keys(args, ["unit", "kind"]) or not token(args["unit"]) or not args["kind"] is String or args["kind"] not in ["suministros", "reconocimiento", "defensivo", "medico"]:
                return _reply(false, "invalid_order")
            if not _state.has("camp_rules"):
                return _reply(false, "illegal_order")
            result = Session.deploy_camp(_state, args["unit"], args["kind"])
        "attack_camp":
            if not exact_keys(args, ["attacker", "x", "y"]) or not token(args["attacker"]) or not _valid_cell(args):
                return _reply(false, "invalid_order")
            if Vision.enabled(_state) and not Vision.visible_cells(_state, seat).has(Vector2i(int(args["x"]), int(args["y"]))):
                return _reply(false, "illegal_order")
            result = Session.attack_camp(_state, args["attacker"], Vector2i(int(args["x"]), int(args["y"])))
        "end_turn":
            if not args.is_empty():
                return _reply(false, "invalid_order")
            result = Session.end_turn(_state)
        _:
            return _reply(false, "invalid_order")
    # No hidden-state diagnostics, full saves or combat metadata in receipts.
    if not result.get("valid", false):
        return _reply(false, "illegal_order")
    var candidate: Dictionary = result["state"]
    if Codec.encode(candidate).is_empty():
        return _reply(false, "invalid_transition")
    _state = candidate
    _revision += 1
    return _reply(true, "accepted")

func _valid_cell(args: Dictionary) -> bool:
    var size := Rules.map_size(_state["terrain"])
    return whole(args["x"], 0, size.x-1) and whole(args["y"], 0, size.y-1)

func _reply(ok: bool, code: String) -> Dictionary:
    return {"ok": ok, "code": code, "revision": _revision}

# Deliberately narrow JSON-safe initial roster projection, not a complete
# client UI contract. Unseen enemies and authoritative history never leave it.
func view_for(seat: int) -> Dictionary:
    if _state.is_empty() or seat not in [0, 1]:
        return {}
    var sight: Dictionary = {}
    var observed: Dictionary = Vision.observed_state(_state, seat, sight)
    if observed.is_empty():
        return {}
    var roster: Array = []
    for unit in observed["units"]:
        var pos: Vector2i = unit["pos"]
        roster.append({"id": unit["id"], "faction": unit["faction"], "hp": unit["hp"],
            "pos": [pos.x, pos.y], "role": unit.get("role", "line")})
    # Explicit unknown marker; do not send the real tile or conflate it with water.
    # Share the authoritative sight pass with the roster. Under fog this
    # includes the current owner of each installation, never client data.
    var visible: Dictionary = sight["visible"] if sight.has("visible") else Vision.visible_cells(_state, seat)
    var known: Dictionary = Vision.explored_from(_state, seat, visible)
    var terrain: Array = []
    var fog: Array = []
    var size := Rules.map_size(_state["terrain"])
    for y in range(size.y):
        var row: Array = []
        var mask: Array = []
        for x in range(size.x):
            var cell := Vector2i(x,y)
            row.append(_state["terrain"][y][x] if known.has(cell) else "unknown")
            mask.append("visible" if visible.has(cell) else ("explored" if known.has(cell) else "unknown"))
        terrain.append(row)
        fog.append(mask)
    var result := {"version": VERSION, "revision": _revision, "active_seat": _state["faction"],
        "winner": _state["winner"], "units": roster, "terrain":terrain, "fog":fog}
    if _state.has("economy"):
        result["own_credits"] = _state["economy"]["credits"][seat]
    return result
