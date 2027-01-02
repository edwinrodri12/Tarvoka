extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const SupplyStrategy = preload("res://scripts/core/SupplyStrategy.gd")

func _initialize() -> void:
    var comparisons := 0
    var purchases := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var before_us: Array[int] = []
        var after_us: Array[int] = []
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            for x in range(dims.x):
                row.append("plain")
            terrain.append(row)
        for side in [0,1]:
            var edge: int = 0 if side == 0 else dims.x-1
            var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
            var factory := Vector2i(edge,Scenarios.scale_y(3,dims))
            for fog in [false,true]:
                for modern in [false,true]:
                    for variant in range(6):
                        var origin: Vector2i = factory if variant == 1 else factory+forward
                        var enemy: Vector2i = factory+forward*3 if variant == 4 else Vector2i(dims.x-1-edge,dims.y-1)
                        var army: Array = [
                            Roles.make_unit("A",side,origin,"line"),
                            Roles.make_unit("X",1-side,enemy,"fighter" if modern and variant == 4 else "artillery")]
                        if variant == 4:
                            army.append(Roles.make_unit("B",side,origin+Vector2i.DOWN,"scout"))
                        var state: Dictionary = Session.start(army,terrain,side,fog,false,true,modern,variant == 5)
                        assert(state.has("economy"))
                        state["economy"]["credits"][side] = 0 if variant == 2 else 2500
                        if variant == 3:
                            for site in state["economy"]["sites"]:
                                if int(site["owner"]) == side and site["kind"] != "city":
                                    site["produced_turn"] = state["economy"]["turn"]
                        if variant == 5:
                            state["opening"]["used"] = state["opening"]["limit"]
                        var knowledge: Dictionary = Observation.for_faction(state,side)
                        var enemies: Array = []
                        for unit in knowledge["units"]:
                            if int(unit["faction"]) != side:
                                enemies.append(unit)
                        var immutable: Dictionary = state.duplicate(true)
                        var known: Dictionary = knowledge.duplicate(true)
                        var a: Dictionary
                        var b: Dictionary
                        var started: int = Time.get_ticks_usec()
                        if comparisons % 2 == 0:
                            a = reference_reinforcements(state,knowledge,enemies)
                            before_us.append(Time.get_ticks_usec()-started)
                            started = Time.get_ticks_usec()
                            b = AI._produce_reinforcements(state,knowledge,enemies)
                            after_us.append(Time.get_ticks_usec()-started)
                        else:
                            b = AI._produce_reinforcements(state,knowledge,enemies)
                            after_us.append(Time.get_ticks_usec()-started)
                            started = Time.get_ticks_usec()
                            a = reference_reinforcements(state,knowledge,enemies)
                            before_us.append(Time.get_ticks_usec()-started)
                        assert(a == b,"Production priority differs from frozen selector")
                        assert(state == immutable and knowledge == known)
                        if b.get("valid",false):
                            purchases += 1
                            var order: Dictionary = Session.purchase(state,b["factory"],b["role"])
                            assert(order.get("valid",false) and order["state"] == b["state"])
                        if variant in [2,3,5]:
                            assert(not b.get("valid",false))
                        if variant == 0:
                            assert(b.get("valid",false))
                        comparisons += 1
        assert(before_us.size() == 48 and after_us.size() == 48)
        before_us.sort()
        after_us.sort()
        print("P010_PRODUCTION_AB " + JSON.stringify({"map":"%dx%d" % [dims.x,dims.y],"samples":48,
            "baseline_median_us":(before_us[23]+before_us[24])/2.0,
            "optimized_median_us":(after_us[23]+after_us[24])/2.0,
            "baseline_p95_us":before_us[45],"optimized_p95_us":after_us[45]}))
    assert(comparisons == 144 and purchases > 0 and purchases < comparisons)
    print("PASS P0-10 production parity: %d exact comparisons, %d legal purchases" % [comparisons,purchases])
    quit(0)

# Frozen selector from parent a2a970e5d8ad8f60476fcece14874f01c543b01d.
static func reference_reinforcements(state: Dictionary, knowledge: Dictionary, enemies: Array) -> Dictionary:
    var idle := {"valid":false}
    if not knowledge.has("economy") or not knowledge.get("economy") is Dictionary:
        return idle
    var faction: int = int(state.get("faction",-1))
    var counts: Dictionary = {}
    for unit in knowledge.get("units", []):
        if int(unit.get("faction",-1)) != faction or int(unit.get("hp",0)) <= 0:
            continue
        var role: String = str(unit.get("role",""))
        counts[role] = int(counts.get(role,0)) + 1
    if bool(knowledge["economy"].get("modern", false)):
        return reference_modern(state, knowledge, enemies, counts)
    var priorities: Array[String] = []
    var seen_enemy_artillery := false
    var seen_enemy_armor := false
    for enemy in enemies:
        seen_enemy_artillery = seen_enemy_artillery or str(enemy.get("role","")) == "artillery"
        seen_enemy_armor = seen_enemy_armor or str(enemy.get("role","")) == "bulwark"
    if seen_enemy_artillery:
        priorities.append("scout")
    if seen_enemy_armor:
        priorities.append("piercer")
    var cities_to_capture := false
    var explored: Dictionary = Visibility.explored_cells(state, faction) if Visibility.enabled(state) else {}
    for site in knowledge["economy"]["sites"]:
        if site["kind"] == "city" and int(site.get("owner",-1)) != faction and (not Visibility.enabled(state) or explored.has(site["pos"])):
            cities_to_capture = true
    if cities_to_capture and int(counts.get("scout",0)) < 2:
        priorities.append("scout")
    for role in ["line","piercer","bulwark","artillery","scout"]:
        if int(counts.get(role,0)) < 2:
            priorities.append(role)
    for role in ["line","scout","piercer","bulwark","artillery"]:
        priorities.append(role)
    for site in knowledge["economy"]["sites"]:
        if site["kind"] != "factory" or int(site.get("owner",-1)) != faction:
            continue
        var factory: Vector2i = site["pos"]
        for role in priorities:
            # Legality and actual funds are independently rechecked in the
            # authoritative state. No enemy treasury or hidden site owner read.
            if Economy.can_purchase(state, factory, role):
                var bought: Dictionary = Session.purchase(state, factory, role)
                if bought.get("valid",false):
                    bought["action"] = "produce"
                    bought["factory"] = factory
                    bought["reason"] = "reinforce"
                    return bought
    return idle

# Modern factions use ALL specialist installations; purchase actions are
# still checked by the identical budget, terrain, layer and ownership rules
# used for touchscreen purchases. Only OBSERVED air/naval threats affect
# counter-unit ordering, never hidden opponents or opponent money.
static func reference_modern(state: Dictionary, knowledge: Dictionary, enemies: Array, counts: Dictionary) -> Dictionary:
    var none := {"valid":false}
    var faction: int = int(state.get("faction",-1))
    var observed_air := false
    var observed_armor := false
    for enemy in enemies:
        observed_air = observed_air or Domains.domain(enemy) == Domains.AIR
        observed_armor = observed_armor or str(enemy.get("role","")) in ["tank","ifv","apc"]
    var strategy: Dictionary = SupplyStrategy.assess(knowledge, faction)
    var priorities := {
        "factory":["line","infantry_commando","engineer","infantry_sniper","bulwark","infantry_medic","infantry_logistic"],
        "armor_plant":["tank","ifv","apc","logistics"],
        "artillery_depot":["mobile_aa","spg","sam","artillery","mlrs","ew"],
        "drone_center":["uav_recon","fpv","loitering"],
        "airbase":["attack_heli","fighter","ucav","bomber","transport_heli"],
        "shipyard":["patrol","missile_boat","corvette","frigate","submarine","destroyer","usv","landing_ship"]
    }
    # Use known logistical demand, not hidden enemy state, when deciding
    # whether to invest in the first supply truck.
    var sites: Array = knowledge["economy"]["sites"]
    if bool(strategy.get("need_truck", false)):
        priorities["armor_plant"] = ["logistics","tank","ifv","apc"]
        # The truck comes before any other purchase of the turn.
        sites = sites.filter(func(site): return site["kind"] == "armor_plant")+sites.filter(func(site): return site["kind"] != "armor_plant")
    if observed_air:
        priorities["artillery_depot"] = ["mobile_aa","sam","spg","artillery","mlrs","ew"]
        priorities["airbase"] = ["fighter","attack_heli","ucav","bomber","transport_heli"]
    if observed_armor:
        priorities["factory"] = ["infantry_commando","line","engineer","infantry_sniper","bulwark","infantry_medic","infantry_logistic"]
        priorities["drone_center"] = ["fpv","loitering","uav_recon"]
    for site in sites:
        if int(site.get("owner",-1)) != faction:
            continue
        var kind: String = str(site["kind"])
        if not priorities.has(kind):
            continue
        var candidates: Array = []
        for role in priorities[kind]:
            if int(counts.get(role,0)) < (3 if role == "line" else 1):
                candidates.append(role)
        for role in priorities[kind]:
            candidates.append(role)
        for role in candidates:
            if not SupplyStrategy.can_spend_on_recruitment(state, faction, role, Economy.cost(role), strategy):
                continue
            if not Economy.can_purchase(state, site["pos"], role):
                continue
            var order: Dictionary = Session.purchase(state,site["pos"],role)
            if order.get("valid",false):
                order["action"] = "produce"
                order["factory"] = site["pos"]
                order["reason"] = "modern_reinforce"
                return order
    return none

