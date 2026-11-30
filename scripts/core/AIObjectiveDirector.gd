extends RefCounted

# Caller-owned per-phase memory. A reservation records an actual successful
# move, not a speculative assignment. Physical occupancy takes precedence.
const MAX_OBJECTIVES := 3
const COMMITMENT_BONUS := 800

static func choose(candidates: Array, previous: Dictionary, occupied: Dictionary, side: int) -> Dictionary:
    var reserved: Dictionary = {}
    for id in previous:
        reserved[previous[id]] = id
    var ordered: Array = candidates.duplicate(true)
    ordered.sort_custom(func(a,b):
        var sa: int = int(a["score"]) + (COMMITMENT_BONUS if previous.get(a["unit_id"]) == a["target"] else 0)
        var sb: int = int(b["score"]) + (COMMITMENT_BONUS if previous.get(b["unit_id"]) == b["target"] else 0)
        if reserved.has(a["target"]) and reserved[a["target"]] != a["unit_id"]:
            sa -= COMMITMENT_BONUS * 2
        if reserved.has(b["target"]) and reserved[b["target"]] != b["unit_id"]:
            sb -= COMMITMENT_BONUS * 2
        if sa != sb:
            return sa > sb
        var ax: int = a["destination"].x if side == 0 else -a["destination"].x
        var bx: int = b["destination"].x if side == 0 else -b["destination"].x
        if ax != bx:
            return ax < bx
        if a["destination"].y != b["destination"].y:
            return a["destination"].y < b["destination"].y
        return int(a["ordinal"]) < int(b["ordinal"]))
    var selected: Dictionary = {}
    # Actual physical capturers cannot be displaced by a mere proposal.
    for candidate in ordered:
        if not occupied.has(candidate["target"]):
            selected = candidate
            break
    # A full three-slot plan must not prevent other useful legal moves.
    # Replanning may replace a nonphysical commitment rather than idle.
    return selected

static func confirmed(previous: Dictionary, unit_id: String, target: Vector2i) -> Dictionary:
    var result: Dictionary = {}
    result[unit_id] = target
    # Preserve the newest successful move, then up to two older unique goals.
    for id in previous:
        if result.size() >= MAX_OBJECTIVES:
            break
        if id != unit_id and previous[id] is Vector2i and not previous[id] in result.values():
            result[id] = previous[id]
    return result
