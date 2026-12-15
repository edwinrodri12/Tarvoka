extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Save = preload("res://scripts/core/SaveCodec.gd")
const Supply = preload("res://scripts/core/SupplyStrategy.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")

const CASES := {
    "ew":{"facility":"artillery_depot","row":5,"existing":["mobile_aa","spg","sam","artillery","mlrs"],"replacement":"mobile_aa"},
    "transport_heli":{"facility":"airbase","row":6,"existing":["attack_heli","fighter","ucav","bomber"],"replacement":"attack_heli"},
    "landing_ship":{"facility":"shipyard","row":0,"existing":["patrol","missile_boat","corvette","frigate","submarine","destroyer","usv"],"replacement":"patrol"}
}

func _cell(x: int,y: int,side: int) -> Vector2i:
    return Vector2i(x if side == 0 else 9-x,y)

func _setup(role: String,side: int,fog: bool,relays: bool) -> Dictionary:
    var data: Dictionary = CASES[role]
    var army: Array = []
    var row: int = data["row"]
    for i in range(data["existing"].size()):
        army.append(Roles.make_unit("A%d" % i,side,_cell(i+1,row,side),data["existing"][i]))
    # No air or armor threat changes the established producer priorities.
    army.append(Roles.make_unit("X",1-side,_cell(8,4,side),"line"))
    var state: Dictionary = Session.start(army,Scenarios.terrain(3),side,fog,relays,true,true)
    for unit in state["units"]:
        if int(unit["faction"]) == side:
            unit["acted"] = true
            unit["moved"] = true
    for site in state["economy"]["sites"]:
        if int(site["owner"]) == side and site["kind"] not in ["city",data["facility"]]:
            site["owner"] = -1
    state["economy"]["credits"][side] = 5000
    assert(Economy.valid(state["economy"],state["terrain"]))
    assert(Save.decode(Save.encode(state)) == state)
    return state

func _initialize() -> void:
    var cases := 0
    for role in CASES:
        for side in [0,1]:
            for fog in [false,true]:
                for relays in [false,true]:
                    var state: Dictionary = _setup(role,side,fog,relays)
                    var before: Dictionary = state.duplicate(true)
                    var target: Vector2i = _cell(0,CASES[role]["row"],side)
                    # The human has exactly the same rights and prices.
                    var purchase: Dictionary = Session.purchase(state,target,role)
                    assert(purchase.get("valid",false) and purchase["cost"] == Economy.cost(role))
                    assert(purchase["state"]["units"].back()["role"] == role)
                    assert(Save.decode(Save.encode(purchase["state"])) == purchase["state"])
                    # The omitted role is the only not-yet-owned role at
                    # this producer. On fog or relay modes keep its
                    # established diversity priority.
                    var order: Dictionary = AI.step(state)
                    var expected: String = CASES[role]["replacement"] if not fog and not relays else role
                    assert(order.get("valid",false) and order["action"]=="produce")
                    assert(order["role"]==expected and order["factory"]==target)
                    assert(state==before)
                    assert(order["state"]==Session.purchase(state,target,expected)["state"])
                    assert(Save.decode(Save.encode(order["state"]))==order["state"])
                    cases+=1
            # If only the unimplemented transport is affordable under
            # normal AI reserves, saving credits is preferable here.
            if role=="transport_heli":
                var poor: Dictionary = _setup(role,side,false,false)
                poor["economy"]["credits"][side] = 1100
                var plan: Dictionary = Supply.assess(Observation.for_faction(poor,side),side)
                assert(Supply.can_spend_on_recruitment(poor,side,role,Economy.cost(role),plan))
                for armed in CASES[role]["existing"]:
                    assert(not Supply.can_spend_on_recruitment(poor,side,armed,Economy.cost(armed),plan))
                var frozen: Dictionary = poor.duplicate(true)
                var idle: Dictionary = AI.step(poor)
                assert(not idle.get("valid",false) and idle["state"]==frozen and poor==frozen)
                assert(Session.purchase(poor,_cell(0,6,side),role)["valid"])
                cases+=1
    assert(cases==26)
    print("PASS implemented support procurement: 26 mirrored mode and budget cases preserve human purchase rights")
    quit(0)
