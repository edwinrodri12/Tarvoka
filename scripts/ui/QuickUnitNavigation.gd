extends RefCounted
class_name TarvokaQuickUnitNavigation

# Read-only navigation queue for actual friendly units. Never guesses enemy
# positions, alters movement, spends resources or changes turn bookkeeping.
# Always derive from the full army, not the capped 24-row alert drawer.
const Rules = preload("res://scripts/core/Rules.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")

# 0 about to be lost, 1 damaged, 2 well. The lightest drones leave the workshop
# with two or three points: a unit with all its life is never a warning.
static func wounds(unit: Dictionary) -> int:
    var hp: int = int(unit.get("hp",0))
    var role: String = str(unit.get("role",""))
    var profile: Dictionary = Roles.PROFILES[role] if Roles.PROFILES.has(role) else Roles.Arsenal.profile(role)
    if hp > 5 or (not profile.is_empty() and hp >= int(profile.get("hp",0))):
        return 2
    return 0 if hp <= 3 else 1

static func critical(unit: Dictionary, supply: String) -> bool:
    return wounds(unit) == 0 or supply.contains("AGOTADA") or supply.contains("SIN COMBUSTIBLE")

# The number on the flag of the full screen: own units about to be lost, or
# without ammunition or fuel. The panel behind the flag lists them.
static func in_need(state: Dictionary, viewer: int) -> int:
    var count := 0
    for unit in public_friendly_rows(state,viewer):
        count += int(critical(unit,Logistics.alert(unit)))
    return count

static func _compare(a: Dictionary, b: Dictionary) -> bool:
    if int(a["priority"]) != int(b["priority"]):
        return int(a["priority"]) < int(b["priority"])
    var first: Vector2i = a["pos"]
    var second: Vector2i = b["pos"]
    if first.y != second.y:
        return first.y < second.y
    if first.x != second.x:
        return first.x < second.x
    return str(a["id"]) < str(b["id"])

# Identity must be unique across the entire roster, including destroyed
# or hostile entries. Otherwise an ID-based engine lookup may select a
# different unit from the one presented by a navigation shortcut.
# Internal typed records are NOT a visibility grant. Callers must still
# apply the owning-side and current-sight boundary before showing facts.
static func confirmed_living_rows(state: Dictionary) -> Array[Dictionary]:
    var rows: Array[Dictionary] = []
    if not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not state.get("units") is Array:
        return rows
    var ids: Dictionary = {}
    for unit in state["units"]:
        if unit is Dictionary and unit.get("id") is String and not unit["id"].is_empty():
            ids[unit["id"]] = int(ids.get(unit["id"],0))+1
    for unit in state["units"]:
        if not unit is Dictionary or not unit.get("id") is String or unit["id"].is_empty() or ids.get(unit["id"],0)!=1 or not unit.get("faction") is int or unit["faction"] not in [0,1] or not unit.get("hp") is int or unit["hp"]<=0 or not unit.get("pos") is Vector2i or not Rules.inside(unit["pos"],state["terrain"]):
            continue
        rows.append(unit)
    return rows

static func public_friendly_rows(state: Dictionary, viewer: int) -> Array[Dictionary]:
    var rows: Array[Dictionary] = []
    if viewer not in [0,1]:
        return rows
    # Allied commands look after their own armies.
    var economy: Variant = state.get("economy")
    var command: int = Commands.in_hand(economy,viewer)
    for unit in confirmed_living_rows(state):
        if unit["faction"] == viewer and Commands.same(economy,unit,command):
            rows.append(unit)
    return rows

static func queues(state: Dictionary, viewer: int = 0, vs_ai: bool = false) -> Dictionary:
    var empty := {"ready":[],"attention":[],"valid":false}
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]) or not state.get("units") is Array:
        return empty
    if not state.get("winner") is int or state["winner"] != -1 or not state.get("faction") is int or state["faction"] != viewer:
        return empty
    if vs_ai and viewer != 0:
        return empty
    var available: Array[Dictionary] = []
    var needs_attention: Array[Dictionary] = []
    var may_order: bool = Opening.can_order(state)
    for unit in public_friendly_rows(state,viewer):
        var pos: Vector2i = unit["pos"]
        var id: String = unit["id"]
        # Preserve optional legacy moved, but do not advertise an action
        # when a persisted flag has an explicitly invalid type.
        if may_order and unit.get("moved",false) is bool and unit.get("acted") is bool and Turns.can_act(unit,viewer):
            available.append({"id":id,"pos":pos,"priority":0})
        var supply: String = Logistics.alert(unit)
        if wounds(unit) < 2 or not supply.is_empty():
            var severity := 0 if critical(unit,supply) else 1
            needs_attention.append({"id":id,"pos":pos,"priority":severity})
    available.sort_custom(_compare)
    needs_attention.sort_custom(_compare)
    return {"ready":available,"attention":needs_attention,"valid":true}

static func next_unit(queues_data: Dictionary, mode: String, current_id: String = "") -> Dictionary:
    if not queues_data.get("valid") is bool or not queues_data["valid"] or mode not in ["ready","attention"] or not queues_data.get(mode) is Array:
        return {}
    var candidates: Array = queues_data.get(mode,[])
    if candidates.is_empty():
        return {}
    var seen: Dictionary = {}
    for candidate in candidates:
        if not candidate is Dictionary or not candidate.get("id") is String or candidate["id"].is_empty() or not candidate.get("pos") is Vector2i or not candidate.get("priority") is int:
            return {}
        var pos: Vector2i = candidate["pos"]
        if pos.x < 0 or pos.y < 0 or seen.has(candidate["id"]):
            return {}
        seen[candidate["id"]] = true
    var index := -1
    for i in range(candidates.size()):
        if str(candidates[i].get("id","")) == current_id:
            index = i
            break
    var next_index: int = (index+1)%candidates.size()
    var result: Dictionary = candidates[next_index].duplicate()
    result["index"] = next_index+1
    result["total"] = candidates.size()
    return result
