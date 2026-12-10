extends RefCounted
class_name TarvokaTacticalHints

const Rules = preload("res://scripts/core/Rules.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const BattleActions = preload("res://scripts/core/BattleActions.gd")
const TerrainTactics = preload("res://scripts/core/TerrainTactics.gd")
const Opening = preload("res://scripts/core/OpeningBalance.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const CampCombat = preload("res://scripts/core/CampCombat.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")
const CampServices = preload("res://scripts/core/CampServices.gd")
const Roster = preload("res://scripts/core/UnitRosterContract.gd")

# Public phase validation only: do not inspect hidden enemy stock to
# decide whether a player's advisory overlay should be shown.
static func _valid_order_phase(state:Dictionary)->bool:
    return state.get("units") is Array and state.get("terrain") is Array and state.get("faction") is int and state["faction"] in [0,1] and state.get("winner",-1) is int and state.get("winner",-1)==-1 and Opening.can_order(state)

# UI-only advisory information. All calculations use the same movement and
# combat rules as actual actions; this module never mutates the battle state.
static func for_unit(state: Dictionary, unit_id: String) -> Dictionary:
    var empty := {"moves": {}, "attacks": {}}
    if unit_id.is_empty() or not _valid_order_phase(state):
        return empty
    var faction:int=state["faction"]
    var fogged:bool=Visibility.enabled(state)
    var visible:Dictionary=Visibility.visible_cells(state,faction) if fogged else {}
    return _unit_hints(state,unit_id,faction,fogged,visible,true)

# Read-only batch for UI callers that need movement but no combat forecasts.
# All IDs share the same fresh sight snapshot, never a caller-supplied cache.
# _unit_hints retains the same roster/occupancy, weather and opening authority.
static func movement_for_units(state: Dictionary, unit_ids: Array[String]) -> Dictionary:
    var result: Dictionary = {}
    if unit_ids.is_empty() or not _valid_order_phase(state):
        return result
    var faction: int = state["faction"]
    var fogged: bool = Visibility.enabled(state)
    var visible: Dictionary = Visibility.visible_cells(state,faction) if fogged else {}
    for unit_id in unit_ids:
        if not unit_id.is_empty() and not result.has(unit_id):
            result[unit_id] = _unit_hints(state,unit_id,faction,fogged,visible,false)["moves"]
    return result

# Explicit per-enemy previews for a shared cell. Old callers retain the
# cell-keyed moves/attacks schema and its established default target.
# Sorting IDs makes the choice list independent of serialized army order.
static func attack_options(state:Dictionary,unit_id:String,cell:Vector2i)->Dictionary:
    return _ordered_attack_options(state,unit_id,cell)

# Only attackable, currently observed identity fields leave this helper.
# The caller never gets the observed roster, opposing stock or order flags.
static func attack_options_with_public_targets(state:Dictionary,unit_id:String,cell:Vector2i)->Dictionary:
    var targets:Dictionary={}
    var options:Dictionary=_ordered_attack_options(state,unit_id,cell,targets)
    return {"options":options,"targets":targets}

static func _ordered_attack_options(state:Dictionary,unit_id:String,cell:Vector2i,public_targets:Variant=null)->Dictionary:
    if unit_id.is_empty() or not _valid_order_phase(state):
        return {}
    var faction:int=state["faction"]
    var fogged:bool=Visibility.enabled(state)
    var visible:Dictionary=Visibility.visible_cells(state,faction) if fogged else {}
    var options:Dictionary=_unit_hints(state,unit_id,faction,fogged,visible,true,cell,public_targets)["attacks"]
    var keys:Array=options.keys()
    keys.sort()
    var ordered:Dictionary={}
    for uid in keys:
        ordered[uid]=options[uid]
    return ordered

# Private synchronous helper: only callers with a validated phase and a
# fresh sight dictionary from this exact state may reuse it. The coverage
# overlay needs endpoints, not damage/counterattack previews.
static func _unit_hints(state:Dictionary,unit_id:String,faction:int,fogged:bool,visible:Dictionary,include_attacks:bool,target_cell:Variant=null,public_targets:Variant=null) -> Dictionary:
    var empty:Dictionary={"moves":{},"attacks":{}}
    var units:Array=state["units"]
    # Nonempty sight proves the board valid. Otherwise validate explicitly,
    # including the legal no-fog and zero-sight paths, before any preview.
    if visible.is_empty() and not Rules.valid_terrain(state["terrain"]):
        return empty
    var unit: Dictionary = {}
    var occupied_by_layer: Dictionary = {}
    var ids := {}
    for candidate in units:
        if not (candidate is Dictionary):
            return empty
        var candidate_id = candidate.get("id", null)
        if not (candidate_id is String) or candidate_id.is_empty() or ids.has(candidate_id):
            return empty
        ids[candidate_id] = true
        if int(candidate.get("hp", 0)) <= 0:
            continue
        var location = candidate.get("pos", null)
        if not (location is Vector2i) or not Rules.inside(location,state.get("terrain",[])):
            return empty
        if Domains.domain(candidate).is_empty():
            return empty
        if not fogged or int(candidate.get("faction", -1)) == faction or visible.has(location):
            # One key per visible physical layer and cell. Never add
            # hidden hostile positions to the public occupancy index.
            var key:=Vector3i(location.x,location.y,1 if Domains.layer(candidate)==Domains.AIR else 0)
            if occupied_by_layer.has(key):
                return empty
            occupied_by_layer[key]=true
        if candidate_id == unit_id:
            unit = candidate
    if unit.is_empty() or not Turns.can_act(unit, faction):
        return empty
    var origin: Vector2i = unit["pos"]
    var moves: Dictionary = {}
    # A request for one attack cell never needs a movement projection.
    if target_cell==null:
        var blockers: Array[Vector2i] = []
        var transit_only: Array[Vector2i] = []
        for candidate in units:
            if int(candidate.get("hp", 0)) <= 0 or str(candidate.get("id", "")) == unit_id or Domains.layer(candidate) != Domains.layer(unit):
                continue
            if fogged and int(candidate.get("faction", -1)) != faction and not visible.has(candidate["pos"]):
                continue
            if int(candidate.get("faction", -1)) == faction:
                transit_only.append(candidate["pos"])
            else:
                blockers.append(candidate["pos"])
        if Turns.can_move(unit, faction):
            moves = Rules.reachable(origin, Logistics.movement_budget(unit), state["terrain"], blockers, Domains.domain(unit), Logistics.road_fast(unit), transit_only, Weather.from_state(state), Weather.traction(unit))
            moves.erase(origin)
        if fogged:
            for cell in moves.keys():
                if not visible.has(cell):
                    moves.erase(cell)
    elif not Rules.inside(target_cell,state["terrain"]) or (fogged and not visible.has(target_cell)):
        return empty
    var attacks: Dictionary = {}
    if not include_attacks or not Logistics.can_fire(unit):
        return {"moves": moves, "attacks": attacks}
    # Match Session.attack on malformed camp authority; keep legal movement
    # hints and the no-camp fast path unchanged.
    if (state.has("camps") or state.has(Camps.RULES_FIELD)) and not Camps.valid(state):
        return {"moves": moves, "attacks": attacks}
    # No observed snapshot is needed unless a visible, in-range enemy
    # exists. Build once at the first eligible exchange, retaining the
    # same public authority and the original enemy iteration order.
    var observed:Dictionary={}
    for enemy in units:
        if int(enemy.get("hp", 0)) <= 0 or int(enemy.get("faction", -1)) == faction:
            continue
        var enemy_pos: Vector2i = enemy["pos"]
        if target_cell!=null and enemy_pos!=target_cell:
            continue
        if fogged and not visible.has(enemy_pos):
            continue
        if not Turns.in_attack_range(unit, enemy):
            continue
        if observed.is_empty():
            observed=Visibility.observed_state(state,faction)
            # Malformed public objectives still deny all combat previews.
            if observed.is_empty():
                return {"moves":moves,"attacks":attacks}
        var public_identity:Dictionary={}
        if public_targets is Dictionary:
            for contact in observed["units"]:
                if contact is Dictionary and contact.get("id") is String and contact["id"]==enemy["id"] and contact.get("faction") is int and contact["faction"]==1-faction and contact.get("hp") is int and contact["hp"]>0 and contact.get("pos") is Vector2i and contact["pos"]==enemy_pos and (not contact.has("role") or (contact["role"] is String and Roles.valid(contact["role"]))):
                    public_identity={"id":contact["id"],"faction":contact["faction"],"hp":contact["hp"],"pos":contact["pos"],"domain":Domains.domain(contact)}
                    if contact.has("role"):
                        public_identity["role"]=contact["role"]
                    break
            if public_identity.is_empty():
                continue
        var result: Dictionary = BattleActions.public_preview_exchange(unit, enemy, state["terrain"],state.get("economy",{}),observed["units"],observed.get("camps",[]))
        if result.get("valid", false):
            var key:Variant=enemy_pos if target_cell==null else enemy["id"]
            if public_targets is Dictionary:
                public_targets[key]=public_identity
            attacks[key] = {
                "id": str(enemy["id"]), "damage": int(result["damage"]),
                "counter_damage": int(result["counter_damage"]),
                "terrain_attack_bonus":int(result["terrain_attack_bonus"]),
                "terrain_defense_cover":int(result["terrain_defense_cover"]),
                "flanked":bool(result["flanked"]),
                "defeated": bool(result["defeated"])
            }
    return {"moves": moves, "attacks": attacks}

# Explicit scenario-only camp order. A regular tap retains the existing
# unit/movement target; callers must choose this separate intent.
static func camp_intent(state:Dictionary,unit_id:String,cell:Vector2i) -> Dictionary:
    if not state.has(Camps.RULES_FIELD) or unit_id.is_empty() or not state.get("units") is Array:
        return {}
    if not state.get("faction") is int or state["faction"] not in [0,1] or not state.get("winner",-1) is int or state.get("winner",-1)!=-1:
        return {}
    for unit in state["units"]:
        if not unit is Dictionary or not unit.get("id") is String or unit["id"]!=unit_id:
            continue
        if not unit.get("pos") is Vector2i:
            return {}
        # Delegate the complete validation to the relevant authoritative
        # quote. Never coerce malformed unit fields before those checks.
        if unit["pos"]==cell:
            if not unit.get("role") is String:
                return {}
            var kind:String=Camps.kind_for(unit["role"])
            if kind.is_empty():
                return {}
            var quote: Dictionary=Camps.deployment_quote(state,unit_id,kind)
            if not quote.get("valid",false):
                return {}
            return {"kind":"deploy_camp","unit_id":unit_id,"cell":cell,"target_id":kind,
                "details":{"cost":int(quote["cost"])}}
        var quote: Dictionary=CampCombat.quote(state,unit_id,cell)
        if quote.get("valid",false):
            return {"kind":"attack_camp","unit_id":unit_id,"cell":cell,"target_id":str(quote["camp_kind"]),"details":quote}
        return {}
    return {}

# Only the active player's own occupying unit receives a private service
# forecast. Enemy previews and normal battles remain unchanged.
static func camp_service_summary(state:Dictionary,unit_id:String,viewer:int) -> String:
    if viewer not in [0,1] or unit_id.is_empty() or not state.get("faction") is int or state["faction"]!=viewer or not state.get(Camps.RULES_FIELD) is Dictionary:
        return ""
    # A unit outside a friendly service camp cannot receive a service bill.
    # This is only an early negative filter: all possible quotes still pass
    # the full authoritative validation and sequential budget calculation.
    var camps:Variant=state.get("camps",[])
    if not camps is Array or camps.is_empty() or not state.get("units") is Array:
        return ""
    var service_cells:Dictionary={}
    for camp in camps:
        if camp is Dictionary and camp.get("owner") is int and camp["owner"]==viewer and camp.get("kind") is String and camp["kind"] in ["medico","suministros"] and camp.get("pos") is Vector2i:
            service_cells[camp["pos"]]=true
    if service_cells.is_empty():
        return ""
    var possible:bool=false
    for unit in state["units"]:
        if unit is Dictionary and unit.get("id") is String and unit["id"]==unit_id:
            possible=unit.get("faction") is int and unit["faction"]==viewer and unit.get("hp") is int and unit["hp"]>0 and Domains.domain(unit)==Domains.GROUND and unit.get("pos") is Vector2i and service_cells.has(unit["pos"])
            break
    if not possible:
        return ""
    var rules:Dictionary=state[Camps.RULES_FIELD]
    if not rules.get("medical") is Dictionary:
        return ""
    var plan:Dictionary=CampServices.authoritative_plan(state,viewer,rules["medical"])
    var service:Dictionary=plan["quotes"].get(unit_id,{})
    if service.is_empty():
        return ""
    var additions:PackedStringArray=[]
    if int(service["hp"])>0:
        additions.append("+%d PV" % int(service["hp"]))
    if int(service["ammo"])>0:
        additions.append("+%d mun." % int(service["ammo"]))
    if int(service["fuel"])>0:
        additions.append("+%d comb." % int(service["fuel"]))
    return "Fin de turno: %s · %d cr." % [", ".join(additions),int(service["cost"])]

# Separate structure selector, preserving the legacy moves/attacks schema.
# Only actual legal visible hostile camp targets appear. No hidden targets,
# no substitution of an occupied camp for the ordinary unit target.
static func camp_targets(state:Dictionary,unit_id:String) -> Dictionary:
    return CampCombat.quotes(state,unit_id)

# Display-only union of the weapon footprint from every available legal
# movement endpoint plus the current cell. Attack remains a SEPARATE action:
# highlighting a tile never authorizes a remote shot or a move+shot in one tap.
# Respect actual map boundaries, weapon minimum range, target domain and fog.
static func _weapon_footprint(terrain: Array, origins: Array[Vector2i], low: int, high: int, targets: Array, fogged: bool, visible: Dictionary, first_only:bool=false) -> Dictionary:
    var coverage: Dictionary = {}
    var dimensions: Vector2i = Rules.map_size(terrain)
    var ground:bool=Domains.GROUND in targets
    var naval:bool=Domains.NAVAL in targets
    var all_tiles:bool=Domains.AIR in targets or (ground and naval)
    if not all_tiles and not ground and not naval:
        return coverage
    # Retain the original origin/dx/dy insertion order. Clip the diamond
    # before entering its inner loop and do not re-evaluate covered cells.
    var repeated:bool=origins.size()>1
    for origin in origins:
        var from_x:int=maxi(-high,-origin.x)
        var to_x:int=mini(high,dimensions.x-1-origin.x)
        for dx in range(from_x,to_x+1):
            var horizontal:int=absi(dx)
            var vertical:int=high-horizontal
            var inner:int=maxi(0,low-horizontal)
            var from_y:int=maxi(-vertical,-origin.y)
            var to_y:int=mini(vertical,dimensions.y-1-origin.y)
            for dy in range(from_y,to_y+1):
                if absi(dy)<inner:
                    continue
                var cell:Vector2i=origin+Vector2i(dx,dy)
                if repeated and coverage.has(cell):
                    continue
                if fogged and not visible.has(cell):
                    continue
                if not all_tiles:
                    var water:bool=str(terrain[cell.y][cell.x])=="water"
                    if (water and not naval) or (not water and not ground):
                        continue
                coverage[cell]=true
                if first_only:
                    return coverage
    return coverage

# Weapon THREAT from anywhere this friendly unit can legally end movement
# this turn. A unit that already moved can only shoot from its actual cell.
# Only visible destinations are offered as movement endpoints in fog.
static func friendly_weapon_coverage(state: Dictionary, unit_id: String) -> Dictionary:
    return _friendly_weapon_coverage(state,unit_id,false)

# The private summary only tests existence. Preserve the public full-map
# API and validation; an origin witness makes movement projection redundant.
static func _friendly_weapon_coverage(state:Dictionary,unit_id:String,first_only:bool,shared_sight:Variant=null,shared_moves:Variant=null)->Dictionary:
    var coverage: Dictionary = {}
    if unit_id.is_empty() or not _valid_order_phase(state):
        return coverage
    var faction:int=state["faction"]
    var firing: Dictionary = {}
    for unit in state["units"]:
        if unit is Dictionary and str(unit.get("id","")) == unit_id:
            firing = unit
            break
    if firing.is_empty() or not Turns.can_act(firing,faction) or not Logistics.can_fire(firing):
        return coverage
    var targets: Array = Domains.targets(firing)
    if int(firing.get("attack",0)) <= 0 or targets.is_empty():
        return coverage
    var low: int = int(firing.get("attack_min_range",1))
    var high: int = int(firing.get("attack_range",1))
    if low < 1 or high < low or high > 8:
        return coverage
    var terrain: Array = state["terrain"]
    if not Rules.valid_terrain(terrain):
        return coverage
    var origin: Vector2i = firing.get("pos", Vector2i(-1,-1))
    if not Rules.inside(origin,terrain):
        return coverage
    var positions: Array[Vector2i] = [origin]
    var fogged: bool = Visibility.enabled(state)
    # Shared inputs are private, synchronous and from this exact phase.
    var visible:Dictionary=shared_sight if shared_sight is Dictionary else (Visibility.visible_cells(state,faction) if fogged else {})
    if first_only:
        var witness:Dictionary=_weapon_footprint(terrain,positions,low,high,targets,fogged,visible,true)
        if not witness.is_empty():
            return witness
    if Turns.can_move(firing,faction):
        var movement:Dictionary=shared_moves if shared_moves is Dictionary else _unit_hints(state,unit_id,faction,fogged,visible,false)["moves"]
        for endpoint in movement:
            positions.append(endpoint)
    return _weapon_footprint(terrain,positions,low,high,targets,fogged,visible,first_only)

# Explain movement costs without implying combat bonuses from terrain:
# terrain currently affects path cost; combat cover belongs to the unit.
static func terrain_name(kind: String) -> String:
    match kind:
        "plain":
            return "Llanura"
        "forest":
            return "Bosque"
        "road":
            return "Camino"
        "mountain":
            return "Montana"
        "water":
            return "Agua"
        _:
            return "Desconocido"

static func unit_summary(state: Dictionary, unit_id: String, viewer:int=-1) -> String:
    if unit_id.is_empty() or not state.get("units") is Array:
        return "Toca una unidad azul para ver su alcance."
    if not state.get("faction") is int or state["faction"] not in [0,1]:
        return "Unidad no disponible."
    if viewer==-1:
        viewer=state["faction"]
    if viewer not in [0,1] or not state.get("terrain") is Array or not Rules.valid_terrain(state["terrain"]):
        return "Unidad no disponible."
    # Selection can outlive the active phase. The presentation viewer,
    # not the side currently taking orders, owns the private stock view.
    var selected:Dictionary={}
    for candidate in state["units"]:
        if not candidate is Dictionary or candidate.get("id")!=unit_id:
            continue
        if not selected.is_empty():
            return "Unidad no disponible."
        selected=candidate
    if selected.is_empty() or not selected.get("faction") is int or selected["faction"] not in [0,1]:
        return "Unidad no disponible."
    if selected["faction"]!=viewer:
        var intel:Dictionary=inspect_enemy(state,unit_id,viewer)
        return intel["summary"] if intel["valid"] else "Unidad no disponible."
    if not Roster.valid_fields(selected):
        return "Unidad no disponible."
    for unit in [selected]:
        var hints:Dictionary={"moves":{},"attacks":{}}
        var shared_sight:Dictionary={}
        if _valid_order_phase(state):
            var active_side:int=state["faction"]
            var fogged:bool=Visibility.enabled(state)
            shared_sight=Visibility.visible_cells(state,active_side) if fogged else {}
            hints=_unit_hints(state,unit_id,active_side,fogged,shared_sight,true)
        var availability: String = "Actuo" if bool(unit.get("acted", false)) else ("Movio; puede atacar" if bool(unit.get("moved", false)) else "Disponible")
        var text: String = "%s | Vida %d | Ataque %d | Defensa %d | Movimiento %d | %s | %d destinos / %d objetivos" % [
            unit_id, int(unit.get("hp", 0)), int(unit.get("attack", 0)),
            int(unit.get("defense", 0)), int(unit.get("move_points", 0)),
            availability, hints["moves"].size(), hints["attacks"].size()
        ]
        text += " | Alcance ataque %d-%d" % [int(unit.get("attack_min_range", 1)), int(unit.get("attack_range", 1))]
        text += " | Clima: %s" % Weather.label(Weather.from_state(state))
        var weapon_area: Dictionary = _friendly_weapon_coverage(state,unit_id,true,shared_sight,hints["moves"])
        if not weapon_area.is_empty():
            text += "\nAzul: movimiento legal | Naranja: cobertura del arma tras mover o desde esta casilla | Rojo: objetivo atacable ahora."
        elif int(unit.get("attack",0)) <= 0 or Domains.targets(unit).is_empty():
            text += "\nSin armamento ofensivo."
        elif not Logistics.can_fire(unit):
            text += "\nArma sin municion: no puede disparar."
        elif bool(unit.get("acted",false)):
            text += "\nYa actuo: no puede volver a disparar este turno."
        if unit.has("ammo"):
            var role_key: String = str(unit.get("role", ""))
            text += " | Municion %d/%d" % [int(unit["ammo"]), Logistics.ammo_capacity(role_key)]
            if Logistics.fuel_capacity(role_key) > 0:
                text += " | Combustible %d/%d" % [int(unit["fuel"]), Logistics.fuel_capacity(role_key)]
            else:
                text += " | A pie: no necesita combustible"
            if role_key == "logistics":
                text += " | Carga del camion: municion %d/%d, combustible %d/%d" % [
                    int(unit.get("supply_ammo", Logistics.TRUCK_AMMO_CAP)), Logistics.TRUCK_AMMO_CAP,
                    int(unit.get("supply_fuel", Logistics.TRUCK_FUEL_CAP)), Logistics.TRUCK_FUEL_CAP
                ]
            var warning: String = Logistics.alert(unit)
            if not warning.is_empty():
                text += "\nATENCION: " + warning
            var supply_order: Dictionary = Logistics.quote(state, unit_id)
            if not supply_order.get("valid", false) and (Logistics.ammo_capacity(role_key) > 0 or Logistics.fuel_capacity(role_key) > 0):
                if Logistics.field_air_service_allowed(state, unit):
                    text += "\nRecarga: base aerea o camion logistico cercano sobre terreno plano/carretera."
                elif Domains.domain(unit) == Domains.GROUND:
                    text += "\nRecarga: instalacion aliada compatible o camion logistico adyacente."
                else:
                    text += "\nRecarga: instalacion aerea o naval compatible."
            if supply_order.get("valid", false):
                var additions: String = "+%d municion" % int(supply_order["ammo"])
                if Logistics.fuel_capacity(role_key) > 0:
                    additions += ", +%d combustible" % int(supply_order["fuel"])
                text += "\nRecarga desde %s: %s (%s)" % [
                    "camion" if str(supply_order["source_kind"]) == "truck" else "base",
                    additions,
                    "sin costo" if int(supply_order["cost"]) == 0 else "-%d creditos" % int(supply_order["cost"])
                ]
                if int(supply_order["cargo_ammo"]) + int(supply_order["cargo_fuel"]) > 0:
                    text += " | Carga camion: +%d municion, +%d combustible" % [
                        int(supply_order["cargo_ammo"]), int(supply_order["cargo_fuel"])
                    ]
        if unit.has("domain") or unit.has("target_domains"):
            text += " | Dominio: %s | Objetivos: %s" % [Domains.domain(unit), ", ".join(Domains.targets(unit))]
        if Visibility.enabled(state):
            text += " | Vision %d" % int(unit.get("vision", Visibility.DEFAULT_VISION))
        # The selected unit already passed viewer ownership and the
        # terrain was validated at entry. No additional sight scan is
        # needed for its own tile, even during the opposing phase.
        var location=unit.get("pos",null)
        if location is Vector2i and Rules.inside(location,state["terrain"]):
            var terrain:Array=state["terrain"]
            var kind: String = str(terrain[location.y][location.x])
            var entry_half: int = Rules.entry_cost_half(kind, Domains.domain(unit),
                Logistics.road_fast(unit),Weather.from_state(state),Weather.traction(unit))
            if entry_half >= 0:
                var role: String = Roles.label(str(unit.get("role", ""))) if unit.has("role") else ("Explorador" if int(unit.get("vision", Visibility.DEFAULT_VISION)) >= 5 else "Soldado")
                var cost_label: String = str(entry_half / 2) if entry_half % 2 == 0 else "%.1f" % (float(entry_half) / 2.0)
                text += "\nRol: %s | Terreno: %s (entrar cuesta %s) | Cobertura unidad: %d" % [
                    role, terrain_name(kind), cost_label, int(unit.get("cover", 0))
                ]
                if kind == "road" and Logistics.road_fast(unit) and Weather.penalty(Weather.from_state(state),kind,Weather.traction(unit)) == 0:
                    text += " | Vehiculo motorizado: 2 casillas por punto en carretera despejada"
                text += "\n" + TerrainTactics.defensive_description(unit,terrain,state.get("economy",{}))
        if Roles.valid(str(unit.get("role", ""))):
            text += "\n" + Roles.counter_description(str(unit["role"]))
        if not hints["attacks"].is_empty():
            var damages: PackedStringArray = []
            for target in hints["attacks"].values():
                var retaliates: int = int(target.get("counter_damage",0))
                damages.append("%s: -%d%s" % [str(target["id"]), int(target["damage"]),
                    " (posible respuesta hasta -%d propia)" % retaliates if retaliates > 0 else " (sin respuesta prevista)"])
            text += " | Danio estimado " + ", ".join(damages)
        var camp_service:String=camp_service_summary(state,unit_id,viewer)
        if not camp_service.is_empty():
            text += "\n" + camp_service
        return text
    return "Unidad no disponible."


# Enemy intelligence is a READ-ONLY UI preview, not an order or a promise
# that an opponent can move/attack this turn. Use the player's legal sight:
# never reveal an enemy in fog, remembered contacts or unexplored terrain.
# Static movement points intentionally avoid disclosing current fuel, ammo,
# hidden orders or whether the enemy already moved this phase.
static func inspect_enemy(state: Dictionary, enemy_id: String, viewer: int = 0) -> Dictionary:
    var empty: Dictionary = {"valid":false, "moves":{}, "attacks":{}, "summary":""}
    if enemy_id.is_empty() or viewer not in [0,1] or not state.get("units") is Array or not state.get("terrain") is Array:
        return empty
    var fogged: bool = Visibility.enabled(state)
    var sight: Dictionary={}
    var observed: Dictionary=Visibility.observed_state(state,viewer,sight)
    var visible: Dictionary=sight.get("visible",{})
    return _inspect_enemy_observed(state,enemy_id,viewer,fogged,visible,observed)

# Read-only batch: share the exact fresh observation and sight across
# requested IDs. No caller-supplied visibility or observed-state cache.
# Each receipt has the same schema and order as the single inspection.
static func inspect_enemies(state: Dictionary, enemy_ids: Array[String], viewer: int = 0) -> Dictionary:
    var result: Dictionary={}
    if enemy_ids.is_empty() or viewer not in [0,1] or not state.get("units") is Array or not state.get("terrain") is Array:
        return result
    var fogged: bool=Visibility.enabled(state)
    var sight: Dictionary={}
    var observed: Dictionary=Visibility.observed_state(state,viewer,sight)
    var visible: Dictionary=sight.get("visible",{})
    for enemy_id in enemy_ids:
        if enemy_id.is_empty() or result.has(enemy_id):
            continue
        result[enemy_id]=_inspect_enemy_observed(state,enemy_id,viewer,fogged,visible,observed)
    return result

static func _inspect_enemy_observed(state: Dictionary, enemy_id: String, viewer: int,
        fogged: bool, visible: Dictionary, observed: Dictionary) -> Dictionary:
    var empty: Dictionary={"valid":false,"moves":{},"attacks":{},"summary":""}
    var enemy: Dictionary = {}
    for candidate in observed.get("units",[]):
        if not candidate is Dictionary:
            continue
        if str(candidate.get("id","")) == enemy_id and int(candidate.get("faction",-1)) != viewer and int(candidate.get("hp",0)) > 0:
            enemy = candidate
            break
    if enemy.is_empty():
        return empty
    var origin: Vector2i = enemy["pos"]
    if not Rules.inside(origin,state.get("terrain",[])) or (fogged and not visible.has(origin)):
        return empty
    var blockers: Array[Vector2i] = []
    var transit_only: Array[Vector2i] = []
    for unit in observed.get("units",[]):
        if not unit is Dictionary or int(unit.get("hp",0)) <= 0 or unit["pos"] == origin:
            continue
        if Domains.layer(unit) != Domains.layer(enemy):
            continue
        if int(unit.get("faction", -1)) == int(enemy.get("faction", -1)):
            transit_only.append(unit["pos"])
        else:
            blockers.append(unit["pos"])
    var base_move: int = maxi(0,int(enemy.get("move_points",0)))
    var moves: Dictionary = Rules.reachable(origin, base_move, observed["terrain"], blockers, Domains.domain(enemy), Logistics.road_fast(enemy), transit_only, Weather.from_state(state), Weather.traction(enemy))
    moves.erase(origin)
    if fogged:
        for cell in moves.keys():
            if not visible.has(cell):
                moves.erase(cell)
    var attacks: Dictionary = {}
    var targets: Array = Domains.targets(enemy)
    var armed: bool = int(enemy.get("attack",0)) > 0 and not targets.is_empty()
    var minimum: int = int(enemy.get("attack_min_range",1))
    var maximum: int = int(enemy.get("attack_range",1))
    if armed and minimum >= 1 and maximum >= minimum and maximum <= 8:
        var positions: Array[Vector2i] = [origin]
        # Enemy movement is theoretical: never inspect its real fuel, ammo,
        # already-used actions or hidden blockers. Only observed endpoints.
        for endpoint in moves:
            positions.append(endpoint)
        attacks = _weapon_footprint(observed["terrain"],positions,minimum,maximum,targets,fogged,visible)
    var role: String = str(enemy.get("role",""))
    var label: String = Roles.label(role) if Roles.valid(role) else "Soldado"
    var description: String = "%s | Enemigo %s | Vida %d | Ataque %d | Defensa %d" % [
        label, enemy_id, int(enemy.get("hp",0)), int(enemy.get("attack",0)), int(enemy.get("defense",0))
    ]
    description += "\nMovimiento: %d puntos | Vision: %d | Dominio: %s" % [
        base_move, int(enemy.get("vision",Visibility.DEFAULT_VISION)), Domains.domain(enemy)
    ]
    if armed:
        description += "\nAlcance de ataque: %d-%d casillas | Ataca: %s" % [minimum,maximum,", ".join(targets)]
    else:
        description += "\nSin ataque convencional"
    if Logistics.road_fast(enemy):
        description += "\nMovilidad de carretera: 2 casillas por punto (vehiculo motorizado)"
    description += "\nAzul: movimiento posible | Naranja: amenaza teorica tras mover y atacar."
    if fogged:
        description += " Solo area visible."
    description += "\n" + TerrainTactics.defensive_description(enemy,observed["terrain"],observed.get("economy",{}))
    description += "\nEstimaciones teoricas: no revelan combustible, municion ni acciones restantes."
    return {"valid":true, "moves":moves, "attacks":attacks, "summary":description, "id":enemy_id}
