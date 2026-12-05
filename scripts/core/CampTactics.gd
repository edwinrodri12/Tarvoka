extends RefCounted
class_name TarvokaCampTactics

# Battlefield data, independent from the 3D gallery. No default construction
# prices, structural HP or recon radius: those require a final balance table.
# Experimental callers must provide an explicit authoritative profile.
const Rules = preload("res://scripts/core/Rules.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")

const BUILDERS := {
    "engineer": "defensivo",
    "infantry_engineer": "defensivo",
    "infantry_sniper": "reconocimiento",
    "infantry_logistic": "suministros",
    "infantry_medic": "medico"
}
const KINDS := ["defensivo", "reconocimiento", "suministros", "medico"]
const MAX_PER_SIDE := 3
const DEFENSE_BONUS := 2
const MAX_HP := 10000
const MAX_VISION := 8
const MAX_CREDITS := 100000
const RULES_FIELD := "camp_rules"

static func kind_for(role: String) -> String:
    return str(BUILDERS.get(role, ""))

static func _reserved(state: Dictionary, pos: Vector2i) -> bool:
    for key in ["economy", "control"]:
        var system: Variant = state.get(key, {})
        if not system is Dictionary:
            continue
        var locations: Variant = system.get("sites" if key == "economy" else "nodes", [])
        if not locations is Array:
            continue
        for site in locations:
            if site is Dictionary and site.get("pos", null) == pos:
                return true
    return false

# Rules are optional scenario data, never a UI-supplied price. No default
# profiles are shipped here. A validated policy is immutable once attached.
static func valid_rules(rules:Variant) -> bool:
    if not rules is Dictionary or rules.size()!=2 or not rules.get("construction") is Dictionary or not rules.get("medical") is Dictionary:
        return false
    var table: Dictionary=rules["construction"]
    var medical: Dictionary=rules["medical"]
    if table.size()!=KINDS.size() or medical.size()!=2:
        return false
    for kind in KINDS:
        if not table.get(kind) is Dictionary:
            return false
        var profile: Dictionary=table[kind]
        if not _valid_profile(kind,profile) or profile.size() not in [2,3]:
            return false
        for key in profile:
            if key not in ["cost","hp","vision"]:
                return false
    return medical.get("medical_hp") is int and medical.get("medical_cost") is int and int(medical["medical_hp"])>0 and int(medical["medical_hp"])<=MAX_HP and int(medical["medical_cost"])>0 and int(medical["medical_cost"])<=MAX_CREDITS

# Shared local public-entry contract for fog, observation and renderers.
# Callers validate optional scenario profiles once; no whole-map scan or
# hidden economy/ownership checks. Independent of the replaceable LOS engine.
static func valid_public_entry(camp:Variant,terrain:Array,profiles:Dictionary={}) -> bool:
    if not camp is Dictionary or camp.size()!=6 or not camp.get("kind") is String or camp["kind"] not in KINDS:
        return false
    if not camp.get("owner") is int or camp["owner"] not in [0,1]:
        return false
    if not camp.get("hp") is int or not camp.get("max_hp") is int or camp["hp"]<=0 or camp["hp"]>camp["max_hp"] or camp["max_hp"]>MAX_HP:
        return false
    if not camp.get("pos") is Vector2i or terrain.is_empty():
        return false
    var center:Vector2i=camp["pos"]
    if not Rules.inside(center,terrain) or not terrain[center.y] is Array or center.x>=terrain[center.y].size():
        return false
    var tile:Variant=terrain[center.y][center.x]
    if not tile is String or Rules.movement_cost(tile)<0 or not camp.get("vision") is int:
        return false
    if not profiles.is_empty():
        var profile:Dictionary=profiles[camp["kind"]]
        if camp["max_hp"]!=profile["hp"] or camp["vision"]!=profile.get("vision",0):
            return false
    return camp["vision"]>=1 and camp["vision"]<=MAX_VISION if camp["kind"]=="reconocimiento" else camp["vision"]==0

# Read-only public roster. An ambiguous cell never grants sight or a
# model, including when one sibling is malformed. Independent valid
# cells remain visible; no hidden economy or ownership scan.
static func public_entries(state:Dictionary)->Array:
    var entries:Variant=state.get("camps",[])
    if not entries is Array or entries.is_empty() or not state.get("terrain") is Array:
        return []
    var terrain:Array=state["terrain"]
    # Reject unsupported boards consistently with the public map overlay.
    if not Rules.supported_size(Rules.map_size(terrain)):
        return []
    var profiles:Dictionary={}
    if state.has(RULES_FIELD):
        if not valid_rules(state[RULES_FIELD]):
            return []
        profiles=state[RULES_FIELD]["construction"]
    var counts:Dictionary={}
    for entry in entries:
        if entry is Dictionary and entry.get("pos") is Vector2i:
            var cell:Vector2i=entry["pos"]
            counts[cell]=int(counts.get(cell,0))+1
    var result:Array=[]
    for entry in entries:
        if valid_public_entry(entry,terrain,profiles) and counts[entry["pos"]]==1:
            result.append(entry)
    return result

static func configure(state:Dictionary,rules:Dictionary) -> Dictionary:
    var denied: Dictionary={"valid":false,"state":state.duplicate(true)}
    if not valid_rules(rules) or not valid(state):
        return denied
    if state.has(RULES_FIELD):
        return {"valid":state[RULES_FIELD]==rules,"state":state.duplicate(true)}
    if not state.get("camps",[]).is_empty():
        return denied
    var next: Dictionary=state.duplicate(true)
    next[RULES_FIELD]=rules.duplicate(true)
    return {"valid":true,"state":next}

static func valid(state: Dictionary) -> bool:
    if state.has(RULES_FIELD) and not valid_rules(state[RULES_FIELD]):
        return false
    if not state.has("camps"):
        return true
    var camps: Variant = state["camps"]
    var terrain: Variant = state.get("terrain", [])
    if not camps is Array or not terrain is Array or not Rules.valid_terrain(terrain):
        return false
    if camps.size() > MAX_PER_SIDE * 2:
        return false
    var cells: Dictionary = {}
    var counts: Array[int] = [0, 0]
    for entry in camps:
        if not entry is Dictionary or entry.size() != 6:
            return false
        if not entry.get("kind") is String or entry["kind"] not in KINDS:
            return false
        if not entry.get("owner") is int or entry["owner"] not in [0, 1]:
            return false
        if not entry.get("pos") is Vector2i:
            return false
        var pos: Vector2i = entry["pos"]
        if not Rules.inside(pos, terrain) or cells.has(pos) or _reserved(state, pos):
            return false
        if Rules.movement_cost_for(str(terrain[pos.y][pos.x]), Domains.GROUND) < 0:
            return false
        if not entry.get("hp") is int or not entry.get("max_hp") is int:
            return false
        if entry["hp"] <= 0 or entry["hp"] > entry["max_hp"] or entry["max_hp"] > MAX_HP:
            return false
        if not entry.get("vision") is int:
            return false
        if entry["kind"] == "reconocimiento":
            if entry["vision"] < 1 or entry["vision"] > MAX_VISION:
                return false
        elif entry["vision"] != 0:
            return false
        if state.has(RULES_FIELD):
            var profile: Dictionary=state[RULES_FIELD]["construction"][entry["kind"]]
            if int(entry["max_hp"])!=int(profile["hp"]) or int(entry["vision"])!=int(profile.get("vision",0)):
                return false
        cells[pos] = true
        var owner: int = int(entry["owner"])
        counts[owner] += 1
        if counts[owner] > MAX_PER_SIDE:
            return false
    return true

static func _valid_profile(kind: String, profile: Dictionary) -> bool:
    if kind not in KINDS:
        return false
    if not profile.get("cost") is int or not profile.get("hp") is int:
        return false
    if profile["cost"] < 1 or profile["cost"] > MAX_CREDITS or profile["hp"] < 1 or profile["hp"] > MAX_HP:
        return false
    var vision: Variant = profile.get("vision", 0)
    if not vision is int:
        return false
    return vision >= 1 and vision <= MAX_VISION if kind == "reconocimiento" else vision == 0

# Construction refreshes fog for the complete army after spending money.
# Validate the fields used by that refresh and the layer occupancy contract,
# without rejecting optional legacy stats or requiring unfinished profiles.
static func _validated_builder(units:Array,terrain:Array,builder_id:String)->Dictionary:
    if builder_id.is_empty() or units.size()>256:
        return {}
    var ids:Dictionary={}
    var occupied:Dictionary={}
    var builder:Dictionary={}
    for unit in units:
        if not unit is Dictionary or not unit.get("id") is String or unit["id"].is_empty() or unit["id"].length()>64 or ids.has(unit["id"]):
            return {}
        ids[unit["id"]]=true
        if not unit.get("hp") is int or unit["hp"]<0 or unit["hp"]>MAX_HP or not unit.get("faction") is int or unit["faction"] not in [0,1]:
            return {}
        if not unit.get("pos") is Vector2i or not Rules.inside(unit["pos"],terrain) or Domains.domain(unit).is_empty():
            return {}
        # Match the portable roster contract before spending credits.
        # All units persist through construction and fog refresh, not
        # just the engineer. Legacy omissions remain valid.
        if not unit.get("acted") is bool or (unit.has("moved") and not unit["moved"] is bool) or (unit.has("reacted") and not unit["reacted"] is bool):
            return {}
        if unit.has("role") and (not unit["role"] is String or not Roles.valid(unit["role"])):
            return {}
        if unit.has("target_domains") and not Domains.valid_targets(unit["target_domains"]):
            return {}
        if not Logistics.valid_unit(unit):
            return {}
        var role:String=str(unit.get("role",""))
        if Arsenal.valid(role):
            var profile:Dictionary=Arsenal.profile(role)
            if unit.get("domain")!=profile["domain"] or unit.get("target_domains")!=profile["target_domains"]:
                return {}
        if unit.has("attack_range") and (not unit["attack_range"] is int or unit["attack_range"]<1 or unit["attack_range"]>8):
            return {}
        if unit.has("attack_min_range") and (not unit["attack_min_range"] is int or unit["attack_min_range"]<1 or unit["attack_min_range"]>int(unit.get("attack_range",1))):
            return {}
        for stat in ["move_points","attack","defense","cover"]:
            if not unit.get(stat) is int or unit[stat]<0 or unit[stat]>MAX_HP:
                return {}
        if unit.has("vision") and (not unit["vision"] is int or unit["vision"]<1 or unit["vision"]>MAX_VISION):
            return {}
        if unit["hp"]>0:
            var cell:Vector2i=unit["pos"]
            var key:=Vector3i(cell.x,cell.y,1 if Domains.layer(unit)==Domains.AIR else 0)
            if occupied.has(key) or Rules.movement_cost_for(terrain[cell.y][cell.x],Domains.domain(unit))<0:
                return {}
            occupied[key]=true
        if unit["id"]==builder_id:
            builder=unit
    if builder.is_empty():
        return {}
    return builder

# Caller supplies a scenario-owned profile, not a UI-provided price.
# Building consumes the active specialist's action and credits, not the
# specialist itself. Placement is exactly its current ground tile.
static func deployment_quote(state: Dictionary, builder_id: String, kind: String,
        profile: Dictionary = {}) -> Dictionary:
    var denied := {"valid": false}
    # Match BattleSession and structural combat before offering a build.
    if not valid(state):
        return denied
    if state.has(RULES_FIELD):
        var authoritative: Dictionary=state[RULES_FIELD]["construction"].get(kind,{})
        if not profile.is_empty() and profile!=authoritative:
            return denied
        profile=authoritative
    if not _valid_profile(kind,profile):
        return denied
    if not state.get("terrain") is Array:
        return denied
    var side: Variant = state.get("faction", -1)
    if not side is int or side not in [0, 1] or not state.get("winner", -1) is int or state.get("winner", -1) != -1 or not state.get("units") is Array:
        return denied
    if not Opening.can_order(state):
        return denied
    var economy: Variant = state.get("economy", {})
    # A balance alone is not an authoritative economy. Reuse the same
    # structural validator as scenario configuration and paid services;
    # it also validates terrain, so no separate full map scan is needed here.
    if not economy is Dictionary or not Economy.valid(economy, state["terrain"]):
        return denied
    # Relay positions reserve construction tiles. A malformed optional
    # objective cannot silently erase that restriction. Observations remain
    # untouched: only authoritative deployment checks the relay contract.
    if state.has("control") and (not state["control"] is Dictionary or not Relays.valid(state["control"], state["terrain"])):
        return denied
    if economy["credits"][side] < profile["cost"]:
        return denied
    var builder:Dictionary=_validated_builder(state["units"],state["terrain"],builder_id)
    if builder.is_empty() or not Turns.can_act(builder,int(side)):
        return denied
    if not builder.get("role") is String or kind_for(builder["role"])!=kind or Domains.domain(builder)!=Domains.GROUND:
        return denied
    var pos: Variant = builder.get("pos", null)
    if not pos is Vector2i or not Rules.inside(pos, state["terrain"]) or _reserved(state, pos):
        return denied
    # Only the camp array and top-level view are copied. Validation reads all
    # shared terrain/economy/units without modifying them.
    var entry: Dictionary = {
        "kind": kind, "owner": int(side), "pos": pos,
        "hp": int(profile["hp"]), "max_hp": int(profile["hp"]),
        "vision": int(profile.get("vision", 0))
    }
    var projected: Dictionary = state.duplicate(false)
    var proposed: Array = state.get("camps", []).duplicate(false)
    proposed.append(entry)
    projected["camps"] = proposed
    if not valid(projected):
        return denied
    return {"valid": true, "camp_pos": pos, "camp_kind": kind,
        "cost": int(profile["cost"]), "hp": int(profile["hp"]),
        "vision": int(profile.get("vision", 0)), "owner": int(side)}

static func deploy(state: Dictionary, builder_id: String, kind: String,
        profile: Dictionary = {}) -> Dictionary:
    var quote: Dictionary = deployment_quote(state, builder_id, kind, profile)
    # Preserve the detached result contract for both success and rejection.
    var next: Dictionary = state.duplicate(true)
    if not quote.get("valid", false):
        return {"valid": false, "state": next}
    var side: int = int(quote["owner"])
    if not next.has("camps"):
        next["camps"] = []
    next["camps"].append({
        "kind": kind, "owner": side, "pos": quote["camp_pos"],
        "hp": int(quote["hp"]), "max_hp": int(quote["hp"]),
        "vision": int(quote["vision"])
    })
    next["economy"]["credits"][side] -= int(quote["cost"])
    for unit in next["units"]:
        if unit is Dictionary and unit.get("id", "") == builder_id:
            unit["acted"] = true
            break
    return {"valid": true, "state": next, "camp_pos": quote["camp_pos"], "camp_kind": kind}

static func defensive_cover(attacker: Dictionary, defender: Dictionary, camps: Array) -> int:
    if Domains.domain(attacker) != Domains.GROUND or Domains.domain(defender) != Domains.GROUND:
        return 0
    if not defender.get("hp") is int or defender["hp"]<=0 or not defender.get("faction") is int or defender["faction"] not in [0,1] or not defender.get("pos") is Vector2i:
        return 0
    # This hot path also accepts the already masked AI observation. Check
    # the complete local entry without coercion or a second map scan.
    for camp in camps:
        if not camp is Dictionary or camp.size()!=6 or not camp.get("kind") is String or camp["kind"]!="defensivo":
            continue
        if not camp.get("owner") is int or camp["owner"]!=defender["faction"] or not camp.get("pos") is Vector2i or camp["pos"]!=defender["pos"]:
            continue
        if not camp.get("hp") is int or not camp.get("max_hp") is int or camp["hp"]<=0 or camp["hp"]>camp["max_hp"] or camp["max_hp"]>MAX_HP:
            continue
        if not camp.get("vision") is int or camp["vision"]!=0:
            continue
        return DEFENSE_BONUS
    return 0
