extends RefCounted

# Experimental coordinator. Only receives public/observed candidate routes
# and a caller-owned plan; never queries the authoritative battlefield.
# No persistent state in this class, no extra actions or resources.
const MAX_OBJECTIVES := 3
const COMMITMENT_BONUS := 800

static func choose(candidates: Array, previous: Dictionary, locked: Dictionary, side: int) -> Dictionary:
    var ordered: Array = candidates.duplicate(true)
    ordered.sort_custom(func(a,b):
        var score_a: int = int(a["score"]) + (COMMITMENT_BONUS if previous.get(a["unit_id"]) == a["target"] else 0)
        var score_b: int = int(b["score"]) + (COMMITMENT_BONUS if previous.get(b["unit_id"]) == b["target"] else 0)
        if score_a != score_b:
            return score_a > score_b
        var ax: int = a["destination"].x if side == 0 else -a["destination"].x
        var bx: int = b["destination"].x if side == 0 else -b["destination"].x
        if ax != bx:
            return ax < bx
        if a["destination"].y != b["destination"].y:
            return a["destination"].y < b["destination"].y
        # Preserve the deterministic caller order for exact ties.
        return int(a["ordinal"]) < int(b["ordinal"]))
    var plan: Dictionary = locked.duplicate()
    var claimed: Dictionary = {}
    for target in plan.values():
        claimed[target] = true
    var selected: Dictionary = {}
    for candidate in ordered:
        if plan.size() >= MAX_OBJECTIVES:
            break
        var id: String = str(candidate["unit_id"])
        var target: Vector2i = candidate["target"]
        if plan.has(id) or claimed.has(target):
            continue
        plan[id] = target
        claimed[target] = true
        if selected.is_empty():
            selected = candidate
    return {"selected":selected,"plan":plan}
