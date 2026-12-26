extends SceneTree

const Logistics = preload("res://scripts/core/Logistics.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const TacticalHints = preload("res://scripts/core/TacticalHints.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Turns = preload("res://scripts/core/Turns.gd")

func _initialize() -> void:
    var roster: Array = Roles.ORDER.duplicate()
    roster.append_array(Arsenal.ORDER)
    assert(roster.size() == 36 and Logistics.CAPACITIES.size() == 36)
    for role in roster:
        assert(Logistics.CAPACITIES.has(role))
        assert(Logistics.ammo_capacity(role) >= 0)
        assert(Logistics.fuel_capacity(role) >= 0)
    assert(Logistics.fuel_capacity("line") == 0)
    assert(Logistics.ammo_capacity("uav_recon") == 0)
    assert(Logistics.ammo_capacity("tank") > 0 and Logistics.fuel_capacity("tank") >= 40)
    assert(Logistics.fuel_capacity("attack_heli") >= 45 and Logistics.fuel_capacity("frigate") >= 70)
    assert(Logistics.TRUCK_FUEL_CAP >= 80)

    var map: Array = Scenarios.terrain(0)
    var classic: Dictionary = Session.start(Roles.experimental_armies(),map,0,false,false,true)
    assert(not classic["units"][0].has("ammo") and not classic["units"][0].has("fuel"))
    assert(Codec.decode(Codec.encode(classic)) == classic)
    var modern: Dictionary = Session.start(Roles.modern_armies(true),map,0,false,false,true,true)
    for unit in modern["units"]:
        assert(unit.has("ammo"))
        assert(unit.has("fuel") == (Logistics.fuel_capacity(str(unit.get("role", ""))) > 0))
        assert(Logistics.valid_unit(unit))
    assert(Codec.decode(Codec.encode(modern)) == modern)

    # All seven foot infantry roles use movement points, not fuel; they still
    # consume ammunition and may replenish ammunition from supply vehicles.
    for foot_role in ["line", "scout", "bulwark", "piercer", "artillery", "assault", "engineer"]:
        var infantry: Dictionary = Roles.make_unit("I", 0, Vector2i(1,2), foot_role)
        var rival: Dictionary = Roles.make_unit("E", 1, Vector2i(8,4), "line")
        var walking: Dictionary = Session.start([infantry, rival], map, 0, false, false, true, true)
        var walker: Dictionary = walking["units"][0]
        assert(walker.has("ammo") and not walker.has("fuel"))
        assert(Logistics.movement_budget(walker) == int(walker["move_points"]))
        assert(Logistics.valid_unit(walker))
        var step: Dictionary = Session.move(walking, "I", Vector2i(2,2))
        assert(step["valid"] and not step["state"]["units"][0].has("fuel"))
        assert(Codec.decode(Codec.encode(step["state"])) == step["state"])
        # Legacy saves with fuel=0 remain readable, but forged fuel cannot be added.
        var old_walking: Dictionary = walking.duplicate(true)
        old_walking["units"][0]["fuel"] = 0
        assert(Logistics.valid_unit(old_walking["units"][0]))
        assert(Codec.decode(Codec.encode(old_walking)) == old_walking)
        old_walking["units"][0]["fuel"] = 1
        assert(not Logistics.valid_unit(old_walking["units"][0]))
        assert(Codec.encode(old_walking).is_empty())

    # A tank with one fuel point may traverse one plain, but not two.
    var tank: Dictionary = Roles.make_unit("T",0,Vector2i(1,2),"tank")
    var enemy: Dictionary = Roles.make_unit("E",1,Vector2i(8,4),"line")
    var travel: Dictionary = Session.start([tank,enemy],map,0,false,false,true,true)
    travel["units"][0]["fuel"] = 1
    var unchanged: Dictionary = travel.duplicate(true)
    assert(not Session.move(travel,"T",Vector2i(3,2))["valid"])
    assert(travel == unchanged)
    var moved: Dictionary = Session.move(travel,"T",Vector2i(2,2))
    assert(moved["valid"] and moved["state"]["units"][0]["fuel"] == 0)
    assert(moved["state"]["units"][0]["pos"] == Vector2i(2,2))
    assert(not Session.move(moved["state"],"T",Vector2i(3,2))["valid"])
    assert(TacticalHints.for_unit(moved["state"],"T")["moves"].is_empty())
    assert(Codec.decode(Codec.encode(moved["state"])) == moved["state"])

    # Ammunition depletes on real attacks, not previews or failed orders.
    enemy = Roles.make_unit("E",1,Vector2i(2,2),"line")
    enemy["hp"] = 100
    var combat: Dictionary = Session.start([tank,enemy],map,0,false,false,true,true)
    var starting_ammo: int = int(combat["units"][0]["ammo"])
    assert(TacticalHints.for_unit(combat,"T")["attacks"].size() == 1)
    for i in range(starting_ammo):
        var before: Dictionary = combat.duplicate(true)
        var shot: Dictionary = Session.attack(combat,"T","E")
        assert(shot["valid"])
        assert(shot["state"]["units"][0]["ammo"] == starting_ammo - i - 1)
        assert(combat == before)
        combat = shot["state"]
        combat["units"] = Turns.begin_turn(combat["units"],0)
    assert(combat["units"][0]["ammo"] == 0)
    assert(not Session.attack(combat,"T","E")["valid"])
    assert(TacticalHints.for_unit(combat,"T")["attacks"].is_empty())
    assert(Codec.decode(Codec.encode(combat)) == combat)

    # Full paid restoration at a friendly matching base uses one action.
    tank = Roles.make_unit("T",0,Vector2i(0,1),"tank")
    enemy = Roles.make_unit("E",1,Vector2i(8,4),"line")
    var base: Dictionary = Session.start([tank,enemy],map,0,false,false,true,true)
    base["units"][0]["ammo"] = 1
    base["units"][0]["fuel"] = 2
    var expected_cost: int = (Logistics.ammo_capacity("tank") - 1) * 12 + (Logistics.fuel_capacity("tank") - 2) * 4
    assert(Logistics.can_resupply(base,"T"))
    var supplied: Dictionary = Session.resupply(base,"T")
    assert(supplied["valid"] and supplied["cost"] == expected_cost)
    assert(supplied["state"]["units"][0]["ammo"] == Logistics.ammo_capacity("tank"))
    assert(supplied["state"]["units"][0]["fuel"] == Logistics.fuel_capacity("tank"))
    assert(supplied["state"]["units"][0]["acted"] and supplied["state"]["units"][0]["moved"])
    assert(supplied["state"]["economy"]["credits"][0] == 2500 - expected_cost)
    assert(not Session.resupply(supplied["state"],"T")["valid"])
    assert(Codec.decode(Codec.encode(supplied["state"])) == supplied["state"])

    # No enemy resupply, no free refills, no unknown-resource saves.
    var broke: Dictionary = base.duplicate(true)
    broke["economy"]["credits"][0] = 0
    assert(not Session.resupply(broke,"T")["valid"])
    var displaced: Dictionary = base.duplicate(true)
    displaced["units"][0]["pos"] = Vector2i(1,2)
    assert(not Session.resupply(displaced,"T")["valid"])
    var corrupted: Dictionary = base.duplicate(true)
    corrupted["units"][0]["ammo"] = 999
    assert(Codec.encode(corrupted).is_empty())
    corrupted = base.duplicate(true)
    corrupted["units"][0].erase("fuel")
    assert(Codec.encode(corrupted).is_empty())

    # Mobile logistics restores ground vehicles on adjacent tiles.
    tank = Roles.make_unit("T",0,Vector2i(1,2),"tank")
    var truck: Dictionary = Roles.make_unit("L",0,Vector2i(2,2),"logistics")
    var field: Dictionary = Session.start([tank,truck,enemy],map,0,false,false,true,true)
    field["units"][0]["fuel"] = 0
    assert(Logistics.can_resupply(field,"T"))
    assert(Session.resupply(field,"T")["valid"])

    # A foot soldier without fuel can still reload ammunition next to a truck.
    var foot: Dictionary = Roles.make_unit("I",0,Vector2i(1,2),"assault")
    var foot_field: Dictionary = Session.start([foot, truck, enemy],map,0,false,false,true,true)
    foot_field["units"][0]["ammo"] = 0
    assert(Logistics.can_resupply(foot_field,"I"))
    var rearmed: Dictionary = Session.resupply(foot_field,"I")
    assert(rearmed["valid"] and int(rearmed["fuel"]) == 0 and int(rearmed["ammo"]) > 0)
    assert(not rearmed["state"]["units"][0].has("fuel"))
    assert(rearmed["state"]["units"][0]["ammo"] > 0)
    assert(Codec.decode(Codec.encode(rearmed["state"])) == rearmed["state"])

    # Aerial units require their own appropriate facility for refueling.
    var helicopter: Dictionary = Roles.make_unit("H",0,Vector2i(0,6),"attack_heli")
    var air: Dictionary = Session.start([helicopter,enemy],map,0,false,false,true,true)
    air["units"][0]["fuel"] = 0
    assert(Logistics.can_resupply(air,"H"))
    assert(Session.resupply(air,"H")["valid"])

    _check_resupply_identity()
    _check_resupply_ledger()
    _check_resupply_participants()
    _check_deterministic_sources()
    _check_stock_alerts()
    print("PASS logistics: 36 capacities, legacy saves, fuel paths, ammo depletion, paid base and truck resupply, no cheating")
    quit(0)

# Supply transactions must never apply one quote to several units with
# the same ID, including dead units and units of the opposing faction.
func _check_resupply_identity() -> void:
    var map: Array = Scenarios.terrain(0)
    var checked := 0
    for side in [0,1]:
        var x: int = 1 if side == 0 else 8
        var direction: int = 1 if side == 0 else -1
        var army: Array = [
            Roles.make_unit("T",side,Vector2i(x,2),"tank"),
            Roles.make_unit("L",side,Vector2i(x+direction,2),"logistics"),
            Roles.make_unit("E",1-side,Vector2i(x,6),"line")
        ]
        var state: Dictionary = Session.start(army,map,side,false,false,true,true)
        state["units"][0]["ammo"] = 0
        state["units"][0]["fuel"] = 0
        var clean: Dictionary = state.duplicate(true)
        var quote: Dictionary = Logistics.quote(state,"T")
        assert(quote["valid"] and quote["source_id"] == "L" and quote["cost"] == 0)
        var supplied: Dictionary = Session.resupply(state,"T")
        assert(supplied["valid"] and state == clean)
        assert(supplied["state"]["units"][0]["ammo"] + supplied["state"]["units"][1]["supply_ammo"] == clean["units"][1]["supply_ammo"])
        assert(supplied["state"]["units"][0]["fuel"] + supplied["state"]["units"][1]["supply_fuel"] == clean["units"][1]["supply_fuel"])
        assert(Codec.decode(Codec.encode(supplied["state"])) == supplied["state"])
        for kind in ["recipient","source","enemy_recipient","dead_source","unrelated","empty_id","numeric_id","non_dictionary","bad_recipient_position","bad_source_position","negative_stock","excess_stock","partial_stock","wrong_stock_type"]:
            var bad: Dictionary = clean.duplicate(true)
            match kind:
                "recipient":
                    var duplicate: Dictionary = bad["units"][0].duplicate(true)
                    duplicate["pos"] = Vector2i(x,4)
                    bad["units"].append(duplicate)
                "source":
                    var duplicate: Dictionary = bad["units"][1].duplicate(true)
                    duplicate["pos"] = Vector2i(x,3)
                    bad["units"].append(duplicate)
                "enemy_recipient":
                    bad["units"][2]["id"] = "T"
                "dead_source":
                    var duplicate: Dictionary = bad["units"][1].duplicate(true)
                    duplicate["hp"] = 0
                    bad["units"].append(duplicate)
                "unrelated":
                    bad["units"].append(bad["units"][2].duplicate(true))
                "empty_id":
                    bad["units"][2]["id"] = ""
                "numeric_id":
                    bad["units"][2]["id"] = 99
                "non_dictionary":
                    bad["units"].append(null)
                "bad_recipient_position":
                    bad["units"][0]["pos"] = [x,2]
                "bad_source_position":
                    bad["units"][1]["pos"] = [x+direction,2]
                "negative_stock":
                    bad["units"][1]["supply_ammo"] = -1
                "excess_stock":
                    bad["units"][1]["supply_fuel"] = Logistics.TRUCK_FUEL_CAP+1
                "partial_stock":
                    bad["units"][1].erase("supply_fuel")
                "wrong_stock_type":
                    bad["units"][1]["supply_ammo"] = "16"
            var frozen: Dictionary = bad.duplicate(true)
            assert(not Logistics.quote(bad,"T")["valid"])
            var denied: Dictionary = Session.resupply(bad,"T")
            assert(not denied["valid"] and denied["state"] == frozen and bad == frozen)
            denied["state"]["units"][0]["ammo"] = 99
            assert(bad == frozen)
            checked += 1
    assert(checked == 28)
    print("PASS resupply identity: 28 malformed rosters rejected, mirrored stock conservation")

# Both paid depots and prepaid trucks require a well-formed active ledger.
# Invalid quotes are inert; a rejected transaction returns a detached copy.
func _check_resupply_ledger() -> void:
    var map: Array = Scenarios.terrain(0)
    var checked := 0
    for side in [0,1]:
        var edge: int = 0 if side == 0 else 9
        var dx: int = 1 if side == 0 else -1
        for at_base in [false,true]:
            var pos := Vector2i(edge,1) if at_base else Vector2i(edge+dx,2)
            var army: Array = [
                Roles.make_unit("T",side,pos,"tank"),
                Roles.make_unit("L",side,pos+Vector2i(dx,0),"logistics"),
                Roles.make_unit("E",1-side,Vector2i(edge+dx,6),"line")
            ]
            var state: Dictionary = Session.start(army,map,side,false,false,true,true)
            state["units"][0]["ammo"] = 0
            state["units"][0]["fuel"] = 0
            var original: Dictionary = state.duplicate(true)
            var valid_quote: Dictionary = Logistics.quote(state,"T")
            assert(valid_quote["valid"] and valid_quote["source_kind"] == ("base" if at_base else "truck"))
            for kind in ["missing_ledger","null_ledger","object_ledger","short_ledger","long_ledger","negative_credit","fractional_credit","string_credit","boolean_credit","missing_sites","object_sites","invalid_modern","invalid_faction","invalid_winner"]:
                var bad: Dictionary = state.duplicate(true)
                match kind:
                    "missing_ledger":
                        bad["economy"].erase("credits")
                    "null_ledger":
                        bad["economy"]["credits"] = null
                    "object_ledger":
                        bad["economy"]["credits"] = {"0":2500,"1":2500}
                    "short_ledger":
                        bad["economy"]["credits"] = [2500]
                    "long_ledger":
                        bad["economy"]["credits"] = [2500,2500,2500]
                    "negative_credit":
                        bad["economy"]["credits"][side] = -1
                    "fractional_credit":
                        bad["economy"]["credits"][side] = 2500.5
                    "string_credit":
                        bad["economy"]["credits"][side] = "2500"
                    "boolean_credit":
                        bad["economy"]["credits"][side] = true
                    "missing_sites":
                        bad["economy"].erase("sites")
                    "object_sites":
                        bad["economy"]["sites"] = {}
                    "invalid_modern":
                        bad["economy"]["modern"] = "true"
                    "invalid_faction":
                        bad["faction"] = str(side)
                    "invalid_winner":
                        bad["winner"] = "-1"
                var frozen: Dictionary = bad.duplicate(true)
                assert(not Logistics.quote(bad,"T")["valid"],kind)
                var denied: Dictionary = Logistics.resupply(bad,"T")
                assert(not denied["valid"] and denied["state"] == frozen and bad == frozen)
                denied["state"]["units"][0]["ammo"] = 99
                assert(bad == frozen)
                checked += 1
            assert(state == original)
            state["economy"]["credits"][side] = 0
            var free_quote: Dictionary = Logistics.quote(state,"T")
            assert(free_quote["valid"] and free_quote["cost"] == 0)
            var supplied: Dictionary = Session.resupply(state,"T")
            assert(supplied["valid"] and supplied["source_kind"] == "truck" and supplied["cost"] == 0)
            assert(supplied["state"]["economy"]["credits"][side] == 0)
            assert(Codec.decode(Codec.encode(supplied["state"])) == supplied["state"])
    assert(checked == 56)
    print("PASS logistics ledger authority: 56 malformed transactions rejected, four zero-credit field deliveries")

# A supply quote must not treat invalid cells or coerced actor fields
# as authority. Shared air/surface occupancy remains legitimate.
func _check_resupply_participants() -> void:
    var checked := 0
    for side in [0,1]:
        var edge: int = 0 if side == 0 else 9
        var dx: int = 1 if side == 0 else -1
        var pos := Vector2i(edge+2*dx,2)
        for fog in [false,true]:
            var map: Array = []
            for y in range(8):
                var row: Array = []
                row.resize(10)
                row.fill("plain")
                map.append(row)
            var army: Array = [
                Roles.make_unit("T",side,pos,"tank"),
                Roles.make_unit("L",side,pos+Vector2i(dx,0),"logistics"),
                Roles.make_unit("E",1-side,Vector2i(9-edge-dx,6),"line")
            ]
            var state: Dictionary = Session.start(army,map,side,fog,false,true,true)
            state["units"][0]["ammo"] = 0
            state["units"][0]["fuel"] = 0
            assert(Logistics.quote(state,"T")["valid"])
            for kind in ["recipient_side","recipient_hp","recipient_acted","recipient_domain","source_side","source_hp","source_acted","source_domain","outside_pair","negative_pair","source_water","recipient_water","shared_surface","long_id","missing_terrain","invalid_row"]:
                var bad: Dictionary = state.duplicate(true)
                match kind:
                    "recipient_side": bad["units"][0]["faction"] = str(side)
                    "recipient_hp": bad["units"][0]["hp"] = 1.5
                    "recipient_acted": bad["units"][0]["acted"] = 0
                    "recipient_domain": bad["units"][0]["domain"] = 1
                    "source_side": bad["units"][1]["faction"] = str(side)
                    "source_hp": bad["units"][1]["hp"] = 1.5
                    "source_acted": bad["units"][1]["acted"] = 0
                    "source_domain": bad["units"][1]["domain"] = "air"
                    "outside_pair":
                        bad["units"][0]["pos"] = Vector2i(10,2)
                        bad["units"][1]["pos"] = Vector2i(11,2)
                    "negative_pair":
                        bad["units"][0]["pos"] = Vector2i(-1,2)
                        bad["units"][1]["pos"] = Vector2i(-2,2)
                    "source_water": bad["terrain"][pos.y][pos.x+dx] = "water"
                    "recipient_water": bad["terrain"][pos.y][pos.x] = "water"
                    "shared_surface": bad["units"][1]["pos"] = pos
                    "long_id": bad["units"][2]["id"] = "x".repeat(65)
                    "missing_terrain": bad.erase("terrain")
                    "invalid_row": bad["terrain"][pos.y] = null
                var frozen: Dictionary = bad.duplicate(true)
                assert(not Logistics.quote(bad,"T")["valid"],kind)
                var denied: Dictionary = Logistics.resupply(bad,"T")
                assert(not denied["valid"] and denied["state"] == frozen and bad == frozen)
                denied["state"]["units"][0]["ammo"] = 99
                assert(bad == frozen)
                checked += 1
            var field: Dictionary = Session.start([
                Roles.make_unit("H",side,pos,"attack_heli"),
                Roles.make_unit("L",side,pos,"logistics"),
                army[2]
            ],map,side,fog,false,true,true)
            field["units"][0]["ammo"] = 0
            field["units"][0]["fuel"] = 0
            var service: Dictionary = Session.resupply(field,"H")
            assert(service["valid"] and service["source_kind"] == "truck")
            assert(Codec.decode(Codec.encode(service["state"])) == service["state"])
            var base: Dictionary = Session.start([
                Roles.make_unit("T",side,Vector2i(edge,1),"tank"),
                army[2]
            ],map,side,fog,false,true,true)
            base["units"][0]["ammo"] = 0
            base["units"][0]["fuel"] = 0
            assert(Logistics.quote(base,"T")["valid"])
            for site in base["economy"]["sites"]:
                if site["pos"] == Vector2i(edge,1):
                    site["owner"] = str(side)
            var frozen_base: Dictionary = base.duplicate(true)
            assert(not Logistics.quote(base,"T")["valid"])
            assert(not Logistics.resupply(base,"T")["valid"] and base == frozen_base)
            checked += 1
    assert(checked == 68)
    print("PASS logistics participant authority: 68 invalid transactions rejected and four shared-plane deliveries")

# Equal deliveries select a stable source, not the first serialized unit.
# Stronger stock still wins; an unavailable source is never charged.
func _check_deterministic_sources() -> void:
    var checked := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var map: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("plain")
            map.append(row)
        for side in [0,1]:
            var dx: int = 1 if side == 0 else -1
            var pos := Vector2i(2 if side == 0 else dims.x-3,3)
            for fog in [false,true]:
                for role in ["line","tank","attack_heli"]:
                    var layouts: Array = [
                        [Vector2i.UP,Vector2i.DOWN],
                        [Vector2i(-dx,0),Vector2i(dx,0)]
                    ]
                    if role == "attack_heli":
                        layouts.append([Vector2i.ZERO,Vector2i.DOWN])
                    for layout in layouts:
                        for mode in ["equal","stronger","unavailable","legacy"]:
                            var state: Dictionary = Session.start([
                                Roles.make_unit("T",side,pos,role),
                                Roles.make_unit("Z",side,pos+layout[0],"logistics"),
                                Roles.make_unit("A",side,pos+layout[1],"logistics"),
                                Roles.make_unit("E",1-side,Vector2i(dims.x-1 if side == 0 else 0,0),"line")
                            ],map,side,fog,false,true,true)
                            state["units"][0]["ammo"] = 0
                            if state["units"][0].has("fuel"):
                                state["units"][0]["fuel"] = 0
                            state["economy"]["credits"][side] = 0
                            match mode:
                                "stronger":
                                    state["units"][1]["supply_ammo"] = 1
                                    state["units"][1]["supply_fuel"] = 1
                                "unavailable":
                                    state["units"][1]["acted"] = true
                                "legacy":
                                    state["units"][1].erase("supply_ammo")
                                    state["units"][1].erase("supply_fuel")
                                    state["units"][1].erase("supply_used")
                            state = Codec.decode(Codec.encode(state))
                            assert(not state.is_empty())
                            var expected_id: String = "A" if mode in ["stronger","unavailable"] else "Z"
                            var expected_quote: Dictionary = {
                                "valid":true,"source_kind":"truck","source_id":expected_id,
                                "ammo":Logistics.ammo_capacity(role),"fuel":Logistics.fuel_capacity(role),
                                "cargo_ammo":0,"cargo_fuel":0,"cost":0
                            }
                            for reversed in [false,true]:
                                var ordered: Dictionary = state.duplicate(true)
                                if reversed:
                                    ordered["units"].reverse()
                                var frozen: Dictionary = ordered.duplicate(true)
                                assert(Logistics.quote(ordered,"T") == expected_quote,str([dims,side,fog,role,layout,mode,reversed]))
                                var result: Dictionary = Session.resupply(ordered,"T")
                                assert(result["valid"] and result["source_id"] == expected_id and result["cost"] == 0)
                                assert(ordered == frozen)
                                var next: Dictionary = result["state"]
                                assert(next["economy"]["credits"][side] == 0)
                                assert(Codec.decode(Codec.encode(next)) == next)
                                for i in range(ordered["units"].size()):
                                    var before: Dictionary = ordered["units"][i]
                                    var after: Dictionary = next["units"][i]
                                    assert(after["id"] == before["id"])
                                    if before["id"] == expected_id:
                                        assert(after["supply_ammo"] == int(before.get("supply_ammo",Logistics.TRUCK_AMMO_CAP))-expected_quote["ammo"])
                                        assert(after["supply_fuel"] == int(before.get("supply_fuel",Logistics.TRUCK_FUEL_CAP))-expected_quote["fuel"])
                                        assert(after["acted"] and after["moved"] and after["supply_used"])
                                    elif before["id"] == "T":
                                        assert(after["ammo"] == expected_quote["ammo"])
                                        assert(int(after.get("fuel",0)) == expected_quote["fuel"])
                                        assert(after["acted"] and after["moved"])
                                    else:
                                        assert(after == before)
                                checked += 1
    assert(checked == 672)
    print("PASS deterministic supply sources: 672 mirrored transactions, stable stock debit and save parity")

# Warnings are derived from the actual equipped capacity, not from a
# minimum threshold that mistakes a full one-shot magazine for depletion.
func _check_stock_alerts() -> void:
    var roles_checked := 0
    var invalid_checked := 0
    for role in Logistics.CAPACITIES:
        var unit: Dictionary = Roles.make_unit("U",0,Vector2i(1,1),role)
        Logistics.equip(unit)
        var full: Dictionary = unit.duplicate(true)
        var ammo_cap: int = Logistics.ammo_capacity(role)
        var fuel_cap: int = Logistics.fuel_capacity(role)
        assert(Logistics.alert(unit).is_empty(),role)
        if ammo_cap > 0:
            unit["ammo"] = 0
            assert(Logistics.alert(unit) == "MUNICIÓN AGOTADA")
            if ammo_cap > 1:
                var threshold: int = maxi(1,ammo_cap/4)
                unit["ammo"] = threshold
                assert(Logistics.alert(unit) == "Munición baja")
                unit["ammo"] = threshold+1
                assert(Logistics.alert(unit).is_empty())
            unit = full.duplicate(true)
        if fuel_cap > 0:
            unit["fuel"] = 0
            assert(Logistics.alert(unit) == "SIN COMBUSTIBLE")
            var threshold: int = maxi(2,fuel_cap/4)
            unit["fuel"] = threshold
            assert(Logistics.alert(unit) == "Combustible bajo")
            unit["fuel"] = threshold+1
            assert(Logistics.alert(unit).is_empty())
            unit = full.duplicate(true)
        if role == "logistics":
            unit["supply_ammo"] = 3
            assert(Logistics.alert(unit) == "Carga logística baja")
            unit["supply_ammo"] = 4
            unit["supply_fuel"] = 5
            assert(Logistics.alert(unit) == "Carga logística baja")
            unit["supply_fuel"] = 6
            assert(Logistics.alert(unit).is_empty())
            unit = full.duplicate(true)
        for value in [-1,ammo_cap+1,"0",null]:
            var bad: Dictionary = full.duplicate(true)
            bad["ammo"] = value
            var frozen: Dictionary = bad.duplicate(true)
            assert(Logistics.alert(bad).is_empty() and bad == frozen)
            invalid_checked += 1
        var legacy: Dictionary = Roles.make_unit("U",0,Vector2i(1,1),role)
        assert(Logistics.alert(legacy).is_empty())
        assert(unit == full)
        roles_checked += 1
    assert(roles_checked == 36 and invalid_checked == 144)
    var summaries := 0
    for side in [0,1]:
        var pos := Vector2i(2 if side == 0 else 7,3)
        for role in ["fpv","loitering","usv"]:
            var map: Array = []
            for y in range(8):
                var row: Array = []
                row.resize(10)
                row.fill("plain")
                map.append(row)
            if role == "usv":
                map[pos.y][pos.x] = "water"
            for fog in [false,true]:
                var state: Dictionary = Session.start([
                    Roles.make_unit("D",side,pos,role),
                    Roles.make_unit("E",1-side,pos+Vector2i.DOWN,"line")
                ],map,side,fog,false,true,true)
                assert(Codec.decode(Codec.encode(state)) == state)
                for phase in [side,1-side]:
                    var full: Dictionary = state.duplicate(true)
                    full["faction"] = phase
                    var frozen: Dictionary = full.duplicate(true)
                    var text: String = TacticalHints.unit_summary(full,"D",side)
                    assert(text.contains("Munición 1/1") and not text.contains("ATENCIÓN:"),text)
                    assert(full == frozen)
                    var depleted: Dictionary = full.duplicate(true)
                    depleted["units"][0]["ammo"] = 0
                    frozen = depleted.duplicate(true)
                    text = TacticalHints.unit_summary(depleted,"D",side)
                    assert(text.contains("Munición 0/1") and text.contains("ATENCIÓN: MUNICIÓN AGOTADA"),text)
                    assert(depleted == frozen)
                    var public_full: String = TacticalHints.unit_summary(full,"D",1-side)
                    var public_empty: String = TacticalHints.unit_summary(depleted,"D",1-side)
                    assert(public_full == public_empty and not public_full.contains("| Munición ") and not public_full.contains("ATENCIÓN:"))
                    summaries += 2
    assert(summaries == 48)
    print("PASS logistics stock alerts: 32 full capacities, 128 malformed stocks, 48 own HUD summaries and enemy privacy")
