extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Vision = preload("res://scripts/core/Visibility.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Sites = preload("res://scripts/ui/SiteOverlayData.gd")

func _initialize() -> void:
    var terrain: Array = Scenarios.terrain(0)
    var roles: Array = Roles.experimental_armies(true)
    var classic: Dictionary = Session.start(roles, terrain)
    assert(not classic.has("economy"))
    assert(Codec.decode(Codec.encode(classic)) == classic)
    for map_id in range(Scenarios.LABELS.size()):
        var current: Dictionary = Session.start(roles, Scenarios.terrain(map_id), 0, false, false, true)
        assert(current.has("economy"))
        assert(Economy.valid(current["economy"], current["terrain"]))
        assert(current["economy"]["credits"] == [300,300])
        assert(current["economy"]["sites"].size() == 6)
        assert(Economy.income_for(current["economy"],0) == 100)
        assert(Economy.income_for(current["economy"],1) == 100)
        assert(Codec.decode(Codec.encode(current)) == current)
        assert(not Session.purchase(classic,Vector2i(0,3),"line")["valid"])
        assert(Economy.cost("scout") < Economy.cost("artillery"))

    var untouched: Dictionary = Session.start(roles, terrain, 0, false, false, true)
    var frozen: Dictionary = untouched.duplicate(true)
    assert(not Session.purchase(untouched,Vector2i(9,3),"line")["valid"]) # opponent factory
    assert(not Session.purchase(untouched,Vector2i(0,3),"bad_role")["valid"])
    assert(not Session.purchase(untouched,Vector2i(2,1),"line")["valid"]) # city is not a factory
    assert(not Session.purchase(untouched,Vector2i(0,3),"artillery")["valid"]) # insufficient credits
    assert(untouched == frozen)

    var bought: Dictionary = Session.purchase(untouched,Vector2i(0,3),"scout")
    assert(bought["valid"] and bought["cost"] == 150)
    assert(bought["state"]["economy"]["credits"] == [150,300])
    assert(bought["state"]["units"].size() == roles.size() + 1)
    var recruit: Dictionary = bought["state"]["units"].back()
    assert(recruit["role"] == "scout" and recruit["pos"] == Vector2i(0,3))
    assert(recruit["acted"] and recruit["moved"])
    assert(not Session.move(bought["state"],recruit["id"],Vector2i(0,2))["valid"])
    assert(not Session.purchase(bought["state"],Vector2i(0,3),"scout")["valid"]) # occupied, once/turn
    assert(Codec.decode(Codec.encode(bought["state"])) == bought["state"])
    assert(untouched == frozen)

    # Begin-turn income exactly once, independent of whether purchase occurred.
    var red: Dictionary = Session.end_turn(untouched)["state"]
    assert(red["faction"] == 1)
    assert(red["economy"]["turn"] == 1)
    assert(red["economy"]["credits"] == [300,400])
    var blue: Dictionary = Session.end_turn(red)["state"]
    assert(blue["faction"] == 0 and blue["economy"]["turn"] == 2)
    assert(blue["economy"]["credits"] == [400,400])
    assert(Codec.decode(Codec.encode(blue)) == blue)

    # Capture a neutral city with a guard (Edwin, 21-dic: by points). A
    # healthy guard takes half of the 20 points at the end of each of its
    # side's phases, so the city changes hands at the end of its SECOND
    # phase there. The capturing side is paid on its NEXT turn.
    var capturers: Array = [
        Roles.make_unit("A",0,Vector2i(3,4),"line"),
        Roles.make_unit("X",1,Vector2i(8,3),"line")
    ]
    var city: Dictionary = Session.start(capturers, terrain, 0, false, false, true)
    assert(city["economy"]["sites"][2]["owner"] == -1)
    var halfway: Dictionary = Session.end_turn(city)["state"]
    assert(halfway["economy"]["sites"][2]["owner"] == -1)
    assert(halfway["economy"]["sites"][2]["capture"] == {"side":0,"left":10,"unit":"A"})
    assert(Codec.decode(Codec.encode(halfway)) == halfway)
    var waiting: Dictionary = Session.end_turn(halfway)["state"]
    assert(waiting["economy"]["sites"][2]["capture"]["left"] == 10) # rival phase: no change
    var captured: Dictionary = Session.end_turn(waiting)["state"]
    assert(captured["economy"]["sites"][2]["owner"] == 0)
    assert(not captured["economy"]["sites"][2].has("capture"))
    assert(captured["economy"]["credits"] == [400,500])
    assert(Economy.income_for(captured["economy"],0) == 200)
    var paid: Dictionary = Session.end_turn(captured)["state"]
    assert(paid["economy"]["credits"] == [600,500])
    assert(Codec.decode(Codec.encode(paid)) == paid)

    # A heavy artillery platform may stand in a city but cannot capture it.
    capturers[0] = Roles.make_unit("A",0,Vector2i(3,4),"artillery")
    city = Session.start(capturers,terrain,0,false,false,true)
    assert(Session.end_turn(city)["state"]["economy"]["sites"][2]["owner"] == -1)

    # An enemy guard can seize a factory. Only its new owner can use it on
    # a subsequent owning phase; no ability to buy during another turn.
    capturers[0] = Roles.make_unit("A",0,Vector2i(9,3),"line")
    city = Session.start(capturers,terrain,0,false,false,true)
    captured = Session.end_turn(Session.end_turn(Session.end_turn(city)["state"])["state"])["state"]
    assert(captured["economy"]["sites"][5]["owner"] == 0)
    assert(not Session.purchase(captured,Vector2i(9,3),"scout")["valid"])
    paid = Session.end_turn(captured)["state"]
    # Still occupied by the guard; no ghost production through the defender.
    assert(not Session.purchase(paid,Vector2i(9,3),"scout")["valid"])

    # Under fog, a remote city's current owner and opponent's treasury
    # must not be fed into planning as privileged information.
    var fog: Dictionary = Session.start(roles, terrain,0,true,false,true)
    var masked: Dictionary = Vision.observed_state(fog,0)
    assert(masked["economy"]["credits"][0] == 300)
    assert(masked["economy"]["credits"][1] == -1)
    assert(masked["economy"]["sites"][1]["owner"] == -2)
    assert(fog["economy"]["sites"][1]["owner"] == 1)
    assert(Codec.decode(Codec.encode(fog)) == fog)

    # Invalid economy saves cannot create money out of negative balances
    # or smuggle a site into water/duplicate ownership.
    var bad: Dictionary = untouched.duplicate(true)
    bad["economy"]["credits"][0] = -1
    assert(Codec.encode(bad).is_empty())
    bad = untouched.duplicate(true)
    bad["economy"]["sites"][0]["owner"] = 4
    assert(Codec.encode(bad).is_empty())
    bad = untouched.duplicate(true)
    bad["economy"]["sites"][0]["pos"] = bad["economy"]["sites"][1]["pos"]
    assert(Codec.encode(bad).is_empty())
    bad = untouched.duplicate(true)
    bad["economy"]["turn"] = -1
    assert(Codec.encode(bad).is_empty())
    bad = untouched.duplicate(true)
    bad["economy"]["sites"][4]["produced_turn"] = 99
    assert(Codec.encode(bad).is_empty())
    var encoded: String = Codec.encode(untouched)
    var malformed: Dictionary = JSON.parse_string(encoded)
    malformed["economy"]["credits"][0] = "free"
    assert(Codec.decode(JSON.stringify(malformed)).is_empty())
    malformed = JSON.parse_string(encoded)
    malformed["economy"]["sites"][0]["pos"] = [99,0]
    assert(Codec.decode(JSON.stringify(malformed)).is_empty())
    _check_purchase_serial_authority()
    _check_purchase_roster_types()
    _check_capture_index_parity()
    _check_batch_purchase()
    print("PASS urban economy: capture, exact income, factory purchases, ownership, fog privacy, JSON v1 compatibility")
    quit(0)

# The HUD availability check and the transaction must agree, even near
# the persistent ID limit or when a malformed roster reaches the API.
func _check_purchase_serial_authority() -> void:
    var checked := 0
    for side in [0,1]:
        for modern in [false,true]:
            var factory := Vector2i(0 if side == 0 else 9,3)
            var recruit: String = "infantry_logistic" if modern else "scout" # Scouts are not sold in modern matches.
            var units: Array = [
                Roles.make_unit("A",side,Vector2i(1 if side == 0 else 8,2),"line"),
                Roles.make_unit("X",1-side,Vector2i(8 if side == 0 else 1,2),"line")
            ]
            var base: Dictionary = Session.start(units,Scenarios.terrain(0),side,false,false,true,modern)
            var clean: Dictionary = base.duplicate(true)
            assert(Economy.can_purchase(base,factory,recruit))
            assert(Economy.can_purchase_any(base,factory,["invalid",recruit,"line"]))
            var first: Dictionary = Session.purchase(base,factory,recruit)
            assert(first["valid"] and first["unit_id"] == "N1" and base == clean)
            assert(not Economy.can_purchase_any(first["state"],factory,["line",recruit]))
            for kind in ["duplicate","dead_duplicate","empty_id","numeric_id","missing_id","not_dictionary","exhausted_serial","last_serial_collision","invalid_economy","invalid_terrain"]:
                var bad: Dictionary = clean.duplicate(true)
                match kind:
                    "duplicate":
                        bad["units"][1]["id"] = "A"
                    "dead_duplicate":
                        var dead: Dictionary = bad["units"][0].duplicate(true)
                        dead["hp"] = 0
                        bad["units"].append(dead)
                    "empty_id":
                        bad["units"][1]["id"] = ""
                    "numeric_id":
                        bad["units"][1]["id"] = 123
                    "missing_id":
                        bad["units"][1].erase("id")
                    "not_dictionary":
                        bad["units"].append(null)
                    "exhausted_serial":
                        bad["economy"]["next_unit"] = 99999
                    "last_serial_collision":
                        bad["economy"]["next_unit"] = 99998
                        bad["units"][0]["id"] = "N99998"
                    "invalid_economy":
                        bad["economy"] = []
                    "invalid_terrain":
                        bad["terrain"] = "bad"
                var frozen: Dictionary = bad.duplicate(true)
                assert(not Economy.can_purchase(bad,factory,recruit))
                assert(not Economy.can_purchase_any(bad,factory,[recruit,"line","invalid"]))
                assert(_legacy_purchase_serial(bad,factory,recruit)==-1)
                var denied: Dictionary = Economy.purchase(bad,factory,recruit)
                assert(not denied["valid"] and denied["state"] == frozen and bad == frozen)
                denied["state"]["units"][0]["hp"] = 99
                assert(bad == frozen)
                checked += 1
            # Dead IDs are reserved too: a new unit must not reuse N1.
            var collision: Dictionary = clean.duplicate(true)
            var corpse: Dictionary = collision["units"][0].duplicate(true)
            corpse["hp"] = 0
            corpse["id"] = "N1"
            collision["units"].append(corpse)
            assert(Economy.can_purchase(collision,factory,recruit))
            var skipped: Dictionary = Session.purchase(collision,factory,recruit)
            assert(skipped["valid"] and skipped["unit_id"] == "N2")
            assert(skipped["state"]["economy"]["next_unit"] == 3)
            assert(Codec.decode(Codec.encode(skipped["state"])) == skipped["state"])
            var last: Dictionary = clean.duplicate(true)
            last["economy"]["next_unit"] = 99998
            assert(Economy.can_purchase(last,factory,recruit))
            var final: Dictionary = Session.purchase(last,factory,recruit)
            assert(final["valid"] and final["unit_id"] == "N99998")
            assert(final["state"]["economy"]["next_unit"] == 99999)
            assert(Codec.decode(Codec.encode(final["state"])) == final["state"])
    assert(checked == 40)
    print("PASS purchase serial authority: 40 invalid states, 8 collision and boundary purchases")

# Availability and execution share the same typed occupancy authority.
# No payment or serial advance may occur on a malformed active roster.
func _check_purchase_roster_types() -> void:
    var checked := 0
    for side in [0,1]:
        for modern in [false,true]:
            var edge: int = 0 if side == 0 else 9
            var dx: int = 1 if side == 0 else -1
            var factory := Vector2i(edge,3)
            var recruit: String = "infantry_logistic" if modern else "scout"
            var base: Dictionary = Session.start([
                Roles.make_unit("A",side,Vector2i(edge+dx,2),"line"),
                Roles.make_unit("E",1-side,Vector2i(9-edge-dx,2),"line")
            ],Scenarios.terrain(0),side,false,false,true,modern)
            var original: Dictionary = base.duplicate(true)
            for kind in ["missing_faction","string_faction","float_faction","bool_faction","missing_winner","string_winner","float_winner","long_id","missing_hp","negative_hp","fractional_hp","boolean_hp","large_hp","missing_unit_faction","string_unit_faction","invalid_unit_faction","missing_position","array_position","outside_position","negative_position","invalid_domain"]:
                var bad: Dictionary = base.duplicate(true)
                match kind:
                    "missing_faction": bad.erase("faction")
                    "string_faction": bad["faction"] = str(side)
                    "float_faction": bad["faction"] = float(side)
                    "bool_faction": bad["faction"] = bool(side)
                    "missing_winner": bad.erase("winner")
                    "string_winner": bad["winner"] = "-1"
                    "float_winner": bad["winner"] = -1.0
                    "long_id": bad["units"][0]["id"] = "x".repeat(65)
                    "missing_hp": bad["units"][0].erase("hp")
                    "negative_hp": bad["units"][0]["hp"] = -1
                    "fractional_hp": bad["units"][0]["hp"] = 0.5
                    "boolean_hp": bad["units"][0]["hp"] = false
                    "large_hp": bad["units"][0]["hp"] = 10001
                    "missing_unit_faction": bad["units"][0].erase("faction")
                    "string_unit_faction": bad["units"][0]["faction"] = str(side)
                    "invalid_unit_faction": bad["units"][0]["faction"] = 2
                    "missing_position": bad["units"][0].erase("pos")
                    "array_position": bad["units"][0]["pos"] = [edge,3]
                    "outside_position": bad["units"][0]["pos"] = Vector2i(10,3)
                    "negative_position": bad["units"][0]["pos"] = Vector2i(-1,3)
                    "invalid_domain": bad["units"][0]["domain"] = "invalid"
                var frozen: Dictionary = bad.duplicate(true)
                assert(not Economy.can_purchase(bad,factory,recruit),kind)
                assert(not Economy.can_purchase_any(bad,factory,[recruit,"line","invalid"]),kind)
                assert(_legacy_purchase_serial(bad,factory,recruit)==-1,kind)
                var denied: Dictionary = Economy.purchase(bad,factory,recruit)
                assert(not denied["valid"] and denied["state"] == frozen and bad == frozen)
                denied["state"]["economy"]["credits"][side] = 0
                assert(bad == frozen)
                checked += 1
            assert(base == original and Economy.can_purchase(base,factory,"line"))
            var corpse: Dictionary = Roles.make_unit("x".repeat(64),side,factory,"line")
            corpse["hp"] = 0
            base["units"].append(corpse)
            assert(Economy.can_purchase(base,factory,recruit))
            var bought: Dictionary = Session.purchase(base,factory,recruit)
            assert(bought["valid"] and bought["unit_id"] == "N1")
            assert(Codec.decode(Codec.encode(bought["state"])) == bought["state"])
    assert(checked == 84)
    print("PASS purchase roster types: 84 malformed states rejected, four legal boundary purchases")

# Frozen former nested traversal. Use only the old public capture predicate;
# compare the complete detached result, not just the number of captured sites.
func _reference_finish_capture(state: Dictionary) -> Dictionary:
    var next: Dictionary = state.duplicate(true)
    if not next.has("economy") or not Economy.valid(next["economy"], next.get("terrain", [])):
        return next
    var side: int = int(next.get("faction", -1))
    if side not in [0,1]:
        return next
    # Plain reference of the points rule (Edwin, 21-dic).
    for site in next["economy"]["sites"]:
        if site.has("capture"):
            var kept := false
            for unit in next.get("units", []):
                if unit is Dictionary and Economy.can_capture(unit) and str(unit.get("id","")) == str(site["capture"]["unit"]) \
                        and int(unit.get("faction",-1)) == int(site["capture"]["side"]) and unit.get("pos") == site["pos"]:
                    kept = true
            if not kept or int(site["owner"]) == int(site["capture"]["side"]):
                site.erase("capture")
        if int(site["owner"]) == side:
            continue
        for unit in next.get("units", []):
            if unit is Dictionary and int(unit.get("faction",-1)) == side and Economy.can_capture(unit) and unit.get("pos") == site["pos"]:
                var left: int = Economy.CAPTURE_POINTS
                if site.has("capture") and str(site["capture"]["unit"]) == str(unit.get("id","")):
                    left = int(site["capture"]["left"])
                left -= Economy.capture_strength(unit)
                if left <= 0:
                    site["owner"] = side
                    site.erase("capture")
                else:
                    site["capture"] = {"side":side,"left":left,"unit":str(unit.get("id",""))}
                break
    next["economy"]["turn"] = int(next["economy"]["turn"]) + 1
    return next

func _check_capture_index_parity() -> void:
    var checked := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var terrain: Array = []
        for y in range(dims.y):
            var row: Array = []
            row.resize(dims.x)
            row.fill("plain")
            terrain.append(row)
        terrain[0][0] = "water"
        terrain[0][dims.x-1] = "water"
        var baseline_ticks: Array[float] = []
        var indexed_ticks: Array[float] = []
        for modern in [false,true]:
            var economy: Dictionary = Economy.create(terrain,modern)
            assert(economy["sites"].size() == (16 if modern else 6))
            for side in [0,1]:
                for fog in [false,true]:
                    for pattern in range(4):
                        var army: Array = []
                        var occupied: Dictionary = {}
                        for i in range(economy["sites"].size()):
                            var site: Dictionary = economy["sites"][i]
                            var pos: Vector2i = site["pos"]
                            var faction: int = 1-side if pattern == 3 else side
                            var role: String = "line"
                            if pattern == 1:
                                role = ["line","scout","artillery","bulwark"][i%4]
                            elif pattern == 2:
                                role = "artillery"
                            if site["kind"] == "shipyard":
                                role = "patrol"
                            var unit: Dictionary = Roles.make_unit("S%d"%i,faction,pos,role)
                            if pattern == 1 and i%5 == 0:
                                unit["hp"] = 0
                            army.append(unit)
                            occupied[pos] = true
                        var desired: int = 48 if dims.x == 10 else (128 if dims.x == 24 else 256)
                        for y in range(dims.y):
                            for x in range(dims.x):
                                var pos := Vector2i(x,y)
                                if army.size() >= desired or occupied.has(pos) or terrain[y][x] == "water":
                                    continue
                                var id: int = army.size()
                                army.append(Roles.make_unit("F%d"%id,id%2,pos,"line" if id%3 == 0 else "artillery"))
                        assert(army.size() == desired)
                        var initial: Dictionary = Session.start(army,terrain,side,fog,false,true,modern)
                        for reversed in [false,true]:
                            var state: Dictionary = initial.duplicate(true)
                            if reversed:
                                state["units"].reverse()
                                state["economy"]["sites"].reverse()
                            var original: Dictionary = state.duplicate(true)
                            var expected: Dictionary = {}
                            var actual: Dictionary = {}
                            var old_us := 0
                            var new_us := 0
                            for arm in ([0,1,1,0] if checked%2 == 0 else [1,0,0,1]):
                                var started: int = Time.get_ticks_usec()
                                if arm == 0:
                                    expected = _reference_finish_capture(state)
                                    old_us += Time.get_ticks_usec()-started
                                else:
                                    actual = Economy.finish_turn(state)
                                    new_us += Time.get_ticks_usec()-started
                            baseline_ticks.append(old_us/2.0)
                            indexed_ticks.append(new_us/2.0)
                            assert(actual == expected and state == original)
                            assert(actual["economy"]["turn"] == 1)
                            assert(actual["economy"]["credits"] == state["economy"]["credits"])
                            var phase: Dictionary = Session.end_turn(state)
                            assert(phase["valid"] and phase["state"]["faction"] == 1-side)
                            var paid: Dictionary = Economy.begin_turn({"economy":expected["economy"],"faction":1-side})
                            assert(phase["state"]["economy"] == paid["economy"])
                            assert(Codec.decode(Codec.encode(phase["state"])) == phase["state"])
                            actual["economy"]["sites"][0]["owner"] = 99
                            actual["units"][0]["hp"] = -1
                            assert(state == original and expected["economy"]["sites"][0]["owner"] != 99)
                            checked += 1
        assert(baseline_ticks.size() == 64 and indexed_ticks.size() == 64)
        baseline_ticks.sort()
        indexed_ticks.sort()
        print("URBAN_CAPTURE_AB " + JSON.stringify({"map":"%dx%d"%[dims.x,dims.y],"samples":64,"units":48 if dims.x == 10 else (128 if dims.x == 24 else 256),
            "baseline_median_us":(baseline_ticks[31]+baseline_ticks[32])/2.0,"indexed_median_us":(indexed_ticks[31]+indexed_ticks[32])/2.0,
            "baseline_p95_us":baseline_ticks[60],"indexed_p95_us":indexed_ticks[60]}))
    assert(checked == 192)
    print("PASS urban capture index: 192 exact phases, 48/128/256 units, income and save parity")

# Frozen authority from main d93541b7. Test only; no production caller.
static func _legacy_purchase_serial(state: Dictionary, factory_pos: Vector2i, role: String) -> int:
    if not state.get("economy") is Dictionary or not state.get("terrain") is Array or not state.get("units") is Array:
        return -1
    if not state.get("faction") is int or not state.get("winner") is int:
        return -1
    var faction: int = state["faction"]
    if faction not in [0,1] or state["winner"] != -1 or not Rules.inside(factory_pos,state["terrain"]):
        return -1
    if Economy.cost(role) <= 0 or state["units"].size() >= Economy.MAX_UNITS:
        return -1
    if not Economy.valid(state["economy"], state["terrain"]):
        return -1
    if int(state["economy"]["credits"][faction]) < Economy.cost(role):
        return -1
    var modern: bool = bool(state["economy"].get("modern", false))
    var producer: String = Economy.producer_for(role, modern)
    if producer.is_empty() or (modern and role in Roles.RETIRED):
        return -1
    var site: Dictionary = Economy.site_at(state["economy"], factory_pos)
    if site.is_empty() or str(site["kind"]) != producer:
        return -1
    if int(site["owner"]) != faction or int(site["produced_turn"]) == int(state["economy"]["turn"]):
        return -1
    var probe: Dictionary = Roles.make_unit("PROBE", faction, factory_pos, role)
    if probe.is_empty():
        return -1
    var domain: String = Domains.domain(probe)
    if Rules.movement_cost_for(str(state["terrain"][factory_pos.y][factory_pos.x]), domain) < 0:
        return -1
    var layer: String = Domains.layer(probe)
    var existing: Dictionary = {}
    var bounds := Rect2i(Vector2i.ZERO,Rules.map_size(state["terrain"]))
    for unit in state["units"]:
        if not unit is Dictionary:
            return -1
        var uid: Variant = unit.get("id",null)
        if not uid is String or uid.is_empty() or uid.length() > 64 or existing.has(uid):
            return -1
        # Occupancy is authoritative only for typed, bounded roster cells.
        # Coercing a malformed HP or position can hide an existing unit.
        if not unit.get("hp") is int or unit["hp"] < 0 or unit["hp"] > 10000:
            return -1
        if not unit.get("faction") is int or unit["faction"] not in [0,1]:
            return -1
        if not unit.get("pos") is Vector2i or not bounds.has_point(unit["pos"]):
            return -1
        if unit.has("domain") and not Domains.valid_domain(unit["domain"]):
            return -1
        existing[uid] = true
        if unit["hp"] > 0 and Domains.layer(unit) == layer and unit["pos"] == factory_pos:
            return -1
    var serial: int = int(state["economy"]["next_unit"])
    while serial < 99999 and existing.has("N%d" % serial):
        serial += 1
    return serial if serial < 99999 else -1

static func _legacy_factory_status(state:Dictionary,site:Dictionary,viewer:int,modern:bool)->String:
    var economy:Dictionary=state["economy"]
    if int(site.get("produced_turn",-1))==int(economy.get("turn",-2)):
        return "used"
    if int(state.get("winner",-1))!=-1 or int(state.get("faction",-1))!=viewer:
        return "wait"
    var roles:Array=Roles.catalog(modern)
    var min_cost:int=9999999
    var has_role:bool=false
    for role_id in roles:
        var role:String=str(role_id)
        if Economy.producer_for(role,modern)!=str(site.get("kind","")):
            continue
        has_role=true
        min_cost=mini(min_cost,Economy.cost(role))
        if _legacy_purchase_serial(state,site["pos"],role)>=1:
            return "ready"
    if not has_role:
        return "blocked"
    var funds:Array=economy.get("credits",[])
    return "funds" if funds.size()>viewer and int(funds[viewer])<min_cost else "blocked"

func _median(samples:Array[float])->float:
    samples.sort()
    return (samples[samples.size()/2-1]+samples[samples.size()/2])*0.5

func _check_batch_purchase()->void:
    var singles:int=0
    var batches:int=0
    var pairs:int=0
    var all_roles:Array=Roles.ORDER.duplicate()
    all_roles.append_array(Arsenal.ORDER)
    all_roles.append("invalid")
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        var dense:int=48 if dims.x==10 else (128 if dims.x==24 else 248)
        var terrain:Array=[]
        for y in range(dims.y):
            var row:Array=[]
            for x in range(dims.x):
                row.append("water" if y==0 else "plain")
            terrain.append(row)
        var base_economy:Dictionary=Economy.create(terrain,true)
        assert(not base_economy.is_empty() and base_economy["sites"].size()==16)
        var forbidden:Dictionary={}
        for site in base_economy["sites"]:
            forbidden[site["pos"]]=true
        var army:Array=[]
        for y in range(1,dims.y):
            for x in range(dims.x):
                var cell:=Vector2i(x,y)
                if forbidden.has(cell) or army.size()>=dense:
                    continue
                army.append(Roles.make_unit("U%d"%army.size(),army.size()%2,cell,"line"))
        assert(army.size()==dense)
        var baseline_times:Array[float]=[]
        var batch_times:Array[float]=[]
        for side in [0,1]:
            var base:Dictionary=Session.start(army,terrain,side,true,true,true,true)
            var sites:Array=base["economy"]["sites"].filter(func(site):return site["owner"]==side and site["kind"]!="city")
            assert(sites.size()==6)
            for mode in range(10):
                var state:Dictionary=base.duplicate(true)
                match mode:
                    1: state["economy"]["credits"][side]=0
                    2: state["economy"]["next_unit"]=99999
                    3: state["economy"]["next_unit"]=99998
                    4: state["units"][0]["id"]="N99998"; state["economy"]["next_unit"]=99998
                    5:
                        for site in sites:
                            state["units"].append(Roles.make_unit("B%d"%state["units"].size(),side,site["pos"],"line"))
                    6:
                        for site in sites:
                            state["units"].append(Roles.make_unit("B%d"%state["units"].size(),side,site["pos"],"fighter"))
                    7: state["winner"]=1-side
                    8:
                        for site in state["economy"]["sites"]:
                            if site["owner"]==side and site["kind"]!="city":
                                site["produced_turn"]=state["economy"]["turn"]
                    9:
                        for site in state["economy"]["sites"]:
                            if site["owner"]==side and site["kind"]!="city":
                                site["owner"]=1-side
                var frozen:Dictionary=state.duplicate(true)
                for original_site in sites:
                    var pos:Vector2i=original_site["pos"]
                    var site:Dictionary=Economy.site_at(state["economy"],pos)
                    var any:bool=false
                    var candidates:Array=[]
                    for role in all_roles:
                        var expected:int=_legacy_purchase_serial(state,pos,role)
                        assert(Economy._purchase_serial(state,pos,role)==expected)
                        any=any or expected>=1
                        if Economy.producer_for(role,true)==site["kind"] and role not in Roles.RETIRED:
                            candidates.append(role)
                        singles+=1
                    assert(Economy.can_purchase_any(state,pos,all_roles)==any)
                    assert(Economy.can_purchase_any(state,pos,[])==false)
                    assert(Economy.can_purchase_any(state,pos,[null,1,"invalid"])==false)
                    assert(Sites._own_factory_status(state,site,side,true)==_legacy_factory_status(state,site,side,true))
                    batches+=1
                assert(state==frozen)
                if mode in [0,1,2,5,6]:
                    for repeat in range(4):
                        var before:int=0
                        var after:int=0
                        for arm in ([0,1,1,0] if repeat%2==0 else [1,0,0,1]):
                            var started:int=Time.get_ticks_usec()
                            var statuses:Array=[]
                            for site in sites:
                                statuses.append(_legacy_factory_status(state,site,side,true) if arm==0 else Sites._own_factory_status(state,site,side,true))
                            if arm==0:
                                before+=Time.get_ticks_usec()-started
                            else:
                                after+=Time.get_ticks_usec()-started
                            assert(statuses.size()==6)
                        baseline_times.append(before/2.0)
                        batch_times.append(after/2.0)
                        pairs+=1
        print("PURCHASE_ANY_AB "+JSON.stringify({"map":str(dims),"units":dense,"pairs":baseline_times.size(),"reference_median_us":_median(baseline_times),"batch_median_us":_median(batch_times)}))
    assert(batches==360 and singles==batches*all_roles.size() and pairs==120)
    print("PASS batch purchase authority: 360 factory states, exact single serials and HUD statuses, 120 paired samples")
