extends RefCounted
class_name TarvokaLogistics

const Rules = preload("res://scripts/core/Rules.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Tape = preload("res://scripts/core/ActionTape.gd")

# Opt-in supplies for modern battles. Legacy roles and saves without ammo/fuel
# remain unchanged until a new modern battle explicitly equips them.
# Ammo is counted in attacks; fuel is counted in terrain movement-cost points.
# Zero fuel capacity denotes foot movement, not a vehicle with an empty tank.
static var CAPACITIES := {
    "line": [6, 0], "scout": [5, 0], "bulwark": [5, 0],
    "piercer": [4, 0], "artillery": [4, 0],
    "assault": [6, 0], "engineer": [3, 0],
    "apc": [3, 18], "ifv": [6, 16], "tank": [5, 14],
    "spg": [4, 12], "mlrs": [3, 10], "mobile_aa": [5, 14],
    "sam": [4, 10], "ew": [0, 14], "logistics": [0, 18],
    "uav_recon": [0, 16], "fpv": [1, 6], "loitering": [1, 8],
    "ucav": [4, 16], "attack_heli": [5, 15],
    "transport_heli": [0, 18], "fighter": [5, 18],
    "bomber": [3, 18], "patrol": [6, 20],
    "missile_boat": [4, 20], "corvette": [6, 24],
    "frigate": [7, 24], "destroyer": [7, 25],
    "submarine": [4, 22], "landing_ship": [0, 24], "usv": [1, 9],
    "infantry_commando": [6, 0], "infantry_sniper": [4, 0],
    "infantry_logistic": [3, 0], "infantry_medic": [3, 0]
}

static func ammo_capacity(role: String) -> int:
    return int(CAPACITIES.get(role, [0, 0])[0])

# Longer-lived operational tanks. New units receive three times the old
# fuel reserve; existing saved quantities remain valid and can be replenished.
static func fuel_capacity(role: String) -> int:
    return int(CAPACITIES.get(role, [0, 0])[1]) * 3

# Only motorized *land* vehicles gain road speed. Infantry (no fuel), drones,
# planes and ships retain their existing map costs. Role is public information.
static func road_fast(unit: Dictionary) -> bool:
    return str(unit.get("domain","ground")) == "ground" and fuel_capacity(str(unit.get("role",""))) > 0

# Each truck carries finite, persistent stocks. Repair/cargo operations are separate.
const TRUCK_AMMO_CAP := 16
const TRUCK_FUEL_CAP := 90
const AMMO_PRICE := 12
const FUEL_PRICE := 4
const MIN_SERVICE_PRICE := 20
const STRANDING_DAMAGE := 2

static func equip(unit: Dictionary) -> void:
    var role: String = str(unit.get("role", ""))
    if not CAPACITIES.has(role):
        return
    unit["ammo"] = ammo_capacity(role)
    # Foot infantry has ammunition but no fuel resource at all.
    # Clear stale placeholder fuel when equipping an existing foot unit.
    if fuel_capacity(role) > 0:
        unit["fuel"] = fuel_capacity(role)
    else:
        unit.erase("fuel")
    if role == "logistics":
        unit["supply_ammo"] = TRUCK_AMMO_CAP
        unit["supply_fuel"] = TRUCK_FUEL_CAP
        unit["supply_used"] = false

static func equip_army(units: Array) -> Array:
    var result: Array = units.duplicate(true)
    for unit in result:
        if unit is Dictionary:
            equip(unit)
    return result

static func valid_unit(unit: Dictionary) -> bool:
    var role: String = str(unit.get("role", ""))
    if unit.has("fuel") and not unit.has("ammo"):
        return false
    if unit.has("ammo"):
        if not CAPACITIES.has(role) or not unit["ammo"] is int:
            return false
        if unit["ammo"] < 0 or unit["ammo"] > ammo_capacity(role):
            return false
        if fuel_capacity(role) > 0:
            if not unit.has("fuel") or not unit["fuel"] is int:
                return false
            if unit["fuel"] < 0 or unit["fuel"] > fuel_capacity(role):
                return false
        # Older saved infantry may still carry a harmless zero-fuel placeholder.
        elif unit.has("fuel") and (not unit["fuel"] is int or unit["fuel"] != 0):
            return false
    # Old v1 unit saves can omit all supply fields; partial/forged cargo is never accepted.
    if unit.has("supply_ammo") or unit.has("supply_fuel") or unit.has("supply_used"):
        if role != "logistics" or not unit.has("ammo"):
            return false
        if not unit.has("supply_ammo") or not unit.has("supply_fuel") or not unit.has("supply_used"):
            return false
        if not unit["supply_ammo"] is int or not unit["supply_fuel"] is int or not unit["supply_used"] is bool:
            return false
        if unit["supply_ammo"] < 0 or unit["supply_ammo"] > TRUCK_AMMO_CAP:
            return false
        if unit["supply_fuel"] < 0 or unit["supply_fuel"] > TRUCK_FUEL_CAP:
            return false
    return true

static func can_fire(unit: Dictionary) -> bool:
    return not unit.has("ammo") or int(unit["ammo"]) > 0

static func movement_budget(unit: Dictionary) -> int:
    var budget: int = maxi(0, int(unit.get("move_points", 0)))
    if unit.has("fuel") and fuel_capacity(str(unit.get("role", ""))) > 0:
        return mini(budget, maxi(0, int(unit["fuel"])))
    return budget

static func consume_move(unit: Dictionary, path_cost: int) -> void:
    if unit.has("fuel") and fuel_capacity(str(unit.get("role", ""))) > 0:
        unit["fuel"] = maxi(0, int(unit["fuel"]) - maxi(0, path_cost))

static func consume_attack(unit: Dictionary) -> void:
    if unit.has("ammo"):
        unit["ammo"] = maxi(0, int(unit["ammo"]) - 1)

# Only aircraft and vessels use upkeep fuel; vehicles on land pay when moving.
# A craft parked at its OWN appropriate service installation does not burn fuel.
# Empty aircraft/ships suffer damage on each subsequent own turn until supplied.
static func apply_turn_upkeep(state: Dictionary) -> Dictionary:
    var result: Dictionary = state.duplicate(true)
    var side: int = int(result.get("faction", -1))
    if side not in [0, 1]:
        return result
    # Build the friendly service index lazily: land-only turns need no
    # facility scan. The authoritative board uses typed Vector2i cells.
    var service_index: Dictionary = {}
    var service_index_ready := false
    for unit in result.get("units", []):
        if not unit is Dictionary or int(unit.get("faction", -1)) != side or int(unit.get("hp", 0)) <= 0 or not unit.has("fuel"):
            continue
        # Allies burn their fuel at the end of their own turn.
        if not Commands.same(result.get("economy"),unit,Commands.active(result.get("economy"))):
            continue
        var domain: String = str(unit.get("domain", "ground"))
        if domain not in ["air", "naval"]:
            continue
        if not service_index_ready:
            service_index = _upkeep_service_index(result,side)
            service_index_ready = true
        var pos: Variant = unit.get("pos")
        var sheltered: bool
        if pos is Vector2i and not service_index["fallback"]:
            sheltered = service_index[domain].has(pos)
        else:
            sheltered = _at_friendly_service(result,unit)
        if sheltered:
            continue
        var consumption: int = 2 if str(unit.get("role", "")) == "submarine" else 1
        if int(unit["fuel"]) > 0:
            unit["fuel"] = maxi(0, int(unit["fuel"]) - consumption)
        else:
            var left: int = maxi(0, int(unit["hp"]) - STRANDING_DAMAGE)
            if Tape.listening():
                Tape.struck(unit,left)
            unit["hp"] = left
    return result

# Preserve the lightweight helper's previous Variant equality for unusual
# positions. Valid sessions never need the fallback.
static func _upkeep_service_index(state: Dictionary, side: int) -> Dictionary:
    var index: Dictionary = {"air":{},"naval":{},"fallback":false}
    if not state.get("economy") is Dictionary:
        return index
    for site in state["economy"].get("sites", []):
        if not site is Dictionary or int(site.get("owner",-1)) != side:
            continue
        var kind: String = str(site.get("kind",""))
        if kind not in ["airbase","drone_center","shipyard"]:
            continue
        var pos: Variant = site.get("pos")
        if not pos is Vector2i:
            index["fallback"] = true
            continue
        var domain: String = "naval" if kind == "shipyard" else "air"
        index[domain][pos] = true
    return index

static func _at_friendly_service(state: Dictionary, unit: Dictionary) -> bool:
    if not state.get("economy") is Dictionary:
        return false
    var domain: String = str(unit.get("domain", "ground"))
    for site in state["economy"].get("sites", []):
        if not site is Dictionary or int(site.get("owner", -1)) != int(unit.get("faction", -1)) or site.get("pos") != unit.get("pos"):
            continue
        if domain == "air" and str(site.get("kind", "")) in ["airbase", "drone_center"]:
            return true
        if domain == "naval" and str(site.get("kind", "")) == "shipyard":
            return true
    return false

static func alert(unit: Dictionary) -> String:
    # Missing/invalid private stock must never invent a visible warning.
    if not unit.has("ammo") or not valid_unit(unit):
        return ""
    var role: String = str(unit.get("role", ""))
    var messages: Array[String] = []
    var ammo_max: int = ammo_capacity(role)
    var fuel_max: int = fuel_capacity(role)
    # A one-shot platform is fully armed at one round, not low on ammo.
    if ammo_max > 0 and int(unit["ammo"]) < ammo_max and int(unit["ammo"]) <= maxi(1, ammo_max / 4):
        messages.append("MUNICIÓN AGOTADA" if int(unit["ammo"]) == 0 else "Munición baja")
    if fuel_max > 0 and int(unit["fuel"]) <= maxi(2, fuel_max / 4):
        messages.append("SIN COMBUSTIBLE" if int(unit["fuel"]) == 0 else "Combustible bajo")
    if role == "logistics" and unit.has("supply_ammo"):
        if int(unit["supply_ammo"]) <= 3 or int(unit["supply_fuel"]) <= 5:
            messages.append("Carga logística baja")
    return " | ".join(messages)

# Small helicopters and light reconnaissance drones can land briefly beside
# a truck on open ground. Fighters, bombers, UCAVs and expendable drones require
# dedicated facilities; no midair refueling or landing on water/mountains.
static func field_air_service_allowed(state: Dictionary, unit: Dictionary) -> bool:
    if str(unit.get("role", "")) not in ["attack_heli", "transport_heli", "uav_recon"]:
        return false
    var terrain: Array = state.get("terrain", [])
    var pos = unit.get("pos", null)
    if not pos is Vector2i or not Rules.valid_terrain(terrain) or not Rules.inside(pos, terrain):
        return false
    return str(terrain[pos.y][pos.x]) in ["plain", "road"]

# Source-aware quote: base stocks are unlimited but ALWAYS paid, while field
# trucks have finite ammunition/fuel and can supply only once per friendly turn.
# Partial orders are allowed when funds or truck stocks cannot cover full demand.
static func quote(state: Dictionary, unit_id: String) -> Dictionary:
    var invalid := {"valid": false}
    if not state.get("economy") is Dictionary:
        return invalid
    var economy: Dictionary = state["economy"]
    if not economy.get("modern") is bool or not economy["modern"]:
        return invalid
    if not state.get("winner",-1) is int or state.get("winner",-1) != -1 or not state.get("units") is Array:
        return invalid
    if not state.get("faction") is int:
        return invalid
    var side: int = state["faction"]
    if side not in [0, 1] or unit_id.is_empty():
        return invalid
    # Validate the ledger before indexing or debiting it. Zero credits
    # remains legal for prepaid truck deliveries; invalid types do not.
    var ledger: Variant = economy.get("credits",null)
    if not ledger is Array or ledger.size() != 2:
        return invalid
    if not ledger[side] is int or ledger[side] < 0:
        return invalid
    if not economy.get("sites") is Array or not state.get("terrain") is Array:
        return invalid
    var terrain: Array = state["terrain"]
    var bounds := Rect2i(Vector2i.ZERO,Rules.map_size(terrain))
    var recipient: Dictionary = {}
    var seen_ids: Dictionary = {}
    # resupply applies the quote by ID. Never quote an ambiguous roster:
    # a duplicate recipient/source could otherwise be changed twice.
    for unit in state["units"]:
        if not unit is Dictionary:
            return invalid
        var uid: Variant = unit.get("id",null)
        if not uid is String or uid.is_empty() or uid.length() > 64 or seen_ids.has(uid):
            return invalid
        seen_ids[uid] = true
        if uid == unit_id:
            recipient = unit
    if not _service_actor(recipient,side,terrain,bounds) or not recipient.has("ammo") or not valid_unit(recipient):
        return invalid
    var credits: int = ledger[side]
    var pos: Vector2i = recipient["pos"]
    var domain: String = str(recipient.get("domain", "ground"))
    for site in state["economy"].get("sites", []):
        if not site is Dictionary or site.get("pos") != pos or not site.get("owner") is int or site["owner"] != side:
            continue
        var kind: String = str(site.get("kind", ""))
        var appropriate: bool = (domain == "ground" and kind in ["factory", "armor_plant", "artillery_depot"])
        appropriate = appropriate or (domain == "air" and kind in ["airbase", "drone_center"])
        appropriate = appropriate or (domain == "naval" and kind == "shipyard")
        if appropriate and credits >= MIN_SERVICE_PRICE:
            return _calculate_quote(recipient, credits, "base", "", 1000, 1000)
    # A field truck can support land forces and landing-capable rotorcraft
    # or reconnaissance drones. All other aerial units need a real airbase.
    if domain != "ground" and not (domain == "air" and field_air_service_allowed(state, recipient)):
        return invalid
    var best: Dictionary = invalid
    var best_units := 0
    var best_pos := Vector2i(-1,-1)
    for truck in state["units"]:
        if not truck is Dictionary or truck.get("role") != "logistics" or truck.get("domain","ground") != "ground":
            continue
        if not _service_actor(truck,side,terrain,bounds) or bool(truck.get("supply_used", false)):
            continue
        if str(truck.get("id", "")) == unit_id:
            continue
        # Preserve the legacy default cargo contract, but never use an
        # explicitly malformed stock or a non-cell source position.
        # A pre-logistics unit may legally omit every supply field. It
        # cannot be a source: adding cargo alone creates an invalid save.
        # Equipped legacy trucks with all cargo fields absent retain the
        # historical default stock, materialized on the first delivery.
        if not truck.get("pos") is Vector2i or not truck.has("ammo") or not valid_unit(truck):
            continue
        var truck_pos: Vector2i = truck["pos"]
        if absi(pos.x - truck_pos.x) + absi(pos.y - truck_pos.y) > 1 or (pos == truck_pos and domain == "ground"):
            continue
        var proposed: Dictionary = _calculate_quote(recipient, credits, "truck", str(truck["id"]), int(truck.get("supply_ammo", TRUCK_AMMO_CAP)), int(truck.get("supply_fuel", TRUCK_FUEL_CAP)))
        var count: int = int(proposed.get("ammo", 0)) + int(proposed.get("fuel", 0))
        if not proposed.get("valid", false):
            continue
        # The amount delivered still decides first. For equal amounts use
        # the same Y-first, faction-relative X order as supply navigation.
        # A reordered save must not silently debit a different truck.
        var preferred := false
        if count == best_units:
            if truck_pos.y != best_pos.y:
                preferred = truck_pos.y < best_pos.y
            elif truck_pos.x != best_pos.x:
                preferred = truck_pos.x < best_pos.x if side == 0 else truck_pos.x > best_pos.x
            else:
                preferred = str(truck["id"]) < str(best.get("source_id",""))
        if count > best_units or preferred:
            best = proposed
            best_units = count
            best_pos = truck_pos
    return best

# Validate only transaction participants, without scanning every map cell
# or reading the opposing faction's private resource fields.
static func _service_actor(unit: Dictionary, side: int, terrain: Array, bounds: Rect2i) -> bool:
    if not unit.get("faction") is int or unit["faction"] != side:
        return false
    if not unit.get("hp") is int or unit["hp"] <= 0 or unit["hp"] > 10000:
        return false
    if not unit.get("acted") is bool or unit["acted"]:
        return false
    if not unit.get("pos") is Vector2i or not bounds.has_point(unit["pos"]):
        return false
    var pos: Vector2i = unit["pos"]
    if not terrain[pos.y] is Array or pos.x >= terrain[pos.y].size():
        return false
    if not terrain[pos.y][pos.x] is String or not unit.get("domain","ground") is String:
        return false
    return Rules.movement_cost_for(terrain[pos.y][pos.x],unit.get("domain","ground")) >= 0

static func _calculate_quote(unit: Dictionary, credits: int, source: String, source_id: String, stock_ammo: int, stock_fuel: int) -> Dictionary:
    var role: String = str(unit.get("role", ""))
    var missing: Dictionary = {
        "ammo": mini(ammo_capacity(role) - int(unit["ammo"]), stock_ammo),
        "fuel": mini(fuel_capacity(role) - int(unit.get("fuel", 0)), stock_fuel),
        "cargo_ammo": 0, "cargo_fuel": 0
    }
    if role == "logistics" and source == "base":
        missing["cargo_ammo"] = TRUCK_AMMO_CAP - int(unit.get("supply_ammo", TRUCK_AMMO_CAP))
        missing["cargo_fuel"] = TRUCK_FUEL_CAP - int(unit.get("supply_fuel", TRUCK_FUEL_CAP))
    # Truck inventories were paid when produced/loaded at a depot. Transferring
    # them uses the truck's stock and action, not a second credits charge.
    if source == "truck":
        var transferred_ammo: int = maxi(0, int(missing["ammo"]))
        var transferred_fuel: int = maxi(0, int(missing["fuel"]))
        if transferred_ammo + transferred_fuel <= 0:
            return {"valid":false}
        return {
            "valid":true, "source_kind":"truck", "source_id":source_id,
            "ammo":transferred_ammo, "fuel":transferred_fuel,
            "cargo_ammo":0, "cargo_fuel":0, "cost":0
        }
    var delivered := {"ammo":0, "fuel":0, "cargo_ammo":0, "cargo_fuel":0}
    var weighted := 0
    var order := ["ammo", "fuel", "cargo_ammo", "cargo_fuel"]
    if fuel_capacity(role) > 0 and int(unit["fuel"]) == 0:
        order = ["fuel", "ammo", "cargo_fuel", "cargo_ammo"]
    if credits < MIN_SERVICE_PRICE:
        return {"valid": false}
    # Once the minimum fee is affordable, each category is a constant-price
    # prefix of the original per-item loop. Preserve category order exactly.
    for kind in order:
        var unit_cost: int = AMMO_PRICE if kind in ["ammo", "cargo_ammo"] else FUEL_PRICE
        var affordable: int = maxi(0, (credits - weighted) / unit_cost)
        var count: int = mini(maxi(0, int(missing[kind])), affordable)
        delivered[kind] = count
        weighted += count * unit_cost
    if weighted == 0:
        return {"valid": false}
    return {
        "valid":true, "source_kind":source, "source_id":source_id,
        "ammo":int(delivered["ammo"]), "fuel":int(delivered["fuel"]),
        "cargo_ammo":int(delivered["cargo_ammo"]), "cargo_fuel":int(delivered["cargo_fuel"]),
        "cost":maxi(MIN_SERVICE_PRICE, weighted)
    }

static func can_resupply(state: Dictionary, unit_id: String) -> bool:
    return bool(quote(state, unit_id).get("valid", false))

static func resupply(state: Dictionary, unit_id: String) -> Dictionary:
    var order: Dictionary = quote(state, unit_id)
    # Quote is read-only; allocate one detached snapshot for the common path.
    var next: Dictionary = state.duplicate(true)
    if not order.get("valid", false):
        return {"valid":false, "state":next}
    var side: int = int(next["faction"])
    var found := false
    for unit in next["units"]:
        if not unit is Dictionary:
            continue
        if str(unit.get("id", "")) == unit_id:
            unit["ammo"] = int(unit["ammo"]) + int(order["ammo"])
            if unit.has("fuel"):
                unit["fuel"] = int(unit["fuel"]) + int(order["fuel"])
            if str(unit.get("role", "")) == "logistics" and order["source_kind"] == "base":
                unit["supply_ammo"] = int(unit.get("supply_ammo", TRUCK_AMMO_CAP)) + int(order["cargo_ammo"])
                unit["supply_fuel"] = int(unit.get("supply_fuel", TRUCK_FUEL_CAP)) + int(order["cargo_fuel"])
                if not unit.has("supply_used"):
                    unit["supply_used"] = false
            unit["acted"] = true
            unit["moved"] = true
            found = true
        elif order["source_kind"] == "truck" and str(unit.get("id", "")) == str(order["source_id"]):
            unit["supply_ammo"] = int(unit.get("supply_ammo", TRUCK_AMMO_CAP)) - int(order["ammo"])
            unit["supply_fuel"] = int(unit.get("supply_fuel", TRUCK_FUEL_CAP)) - int(order["fuel"])
            unit["supply_used"] = true
            unit["acted"] = true
            unit["moved"] = true
    if not found:
        # Defensive late rejection retains the untouched original state.
        return {"valid":false, "state":state.duplicate(true)}
    next["economy"]["credits"][side] -= int(order["cost"])
    return {
        "valid":true, "state":next, "unit_id":unit_id,
        "cost":int(order["cost"]), "ammo":int(order["ammo"]), "fuel":int(order["fuel"]),
        "cargo_ammo":int(order["cargo_ammo"]), "cargo_fuel":int(order["cargo_fuel"]),
        "source_kind":str(order["source_kind"]), "source_id":str(order["source_id"])
    }
