extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _map() -> Array:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    return terrain

func _unit(id: String, side: int, pos: Vector2i, hp: int, attack: int) -> Dictionary:
    return {"id":id,"faction":side,"pos":pos,"hp":hp,"attack":attack,
        "move_points":3,"defense":0,"cover":0,"vision":4,"acted":false}

func _signature(order: Dictionary) -> Array:
    return [order.get("valid",false),order.get("action",""),order.get("reason",""),
        order.get("unit_id",""),order.get("destination",Vector2i(-1,-1)),
        order.get("attacker_id",""),order.get("defender_id","")]

func _defend(state: Dictionary) -> Dictionary:
    var knowledge: Dictionary = Visibility.observed_state(state,0)
    var friends: Array = []
    var enemies: Array = []
    var occupied: Array[Vector2i] = []
    for unit in knowledge["units"]:
        occupied.append(unit["pos"])
        if unit["faction"] == 0:
            friends.append(unit)
        else:
            enemies.append(unit)
    return AI._defend_relay(state,knowledge,friends,enemies,occupied)

func _initialize() -> void:
    for fog in [false,true]:
        var army: Array = [_unit("A",0,Vector2i(3,3),2,2),
            _unit("X",1,Vector2i(4,3),10,5),_unit("B",0,Vector2i(1,3),10,3)]
        # A legacy unit can carry stock only with a recognized role.
        # Preserve its original tactical stats and make both variants saveable.
        army[1]["role"] = "line"
        Logistics.equip(army[1])
        army[1]["ammo"] = 0
        var dry: Dictionary = Session.start(army,_map(),0,fog)
        var armed: Dictionary = dry.duplicate(true)
        armed["units"][1]["ammo"] = 5
        armed["units"][1]["reacted"] = true
        assert(Codec.decode(Codec.encode(dry))==dry)
        assert(Codec.decode(Codec.encode(armed))==armed)
        var before: Dictionary = dry.duplicate(true)
        var retreat: Dictionary = AI.step(dry)
        assert(retreat.get("reason","") == "retreat")
        assert(_signature(retreat) == _signature(AI.step(armed)))
        assert(Session.move(dry,"A",retreat["destination"])["state"] == retreat["state"])
        assert(dry == before)

        var defenders: Array = [_unit("A",0,Vector2i(3,2),10,1),
            Roles.make_unit("X",1,Vector2i(6,2),"tank")]
        var empty: Dictionary = Session.start(defenders,_map(),0,fog,true)
        empty["control"]["nodes"][0]["owner"] = 0
        Logistics.equip(empty["units"][1])
        empty["units"][1]["fuel"] = 0
        var full: Dictionary = empty.duplicate(true)
        full["units"][1]["fuel"] = 20
        assert(Codec.decode(Codec.encode(empty))==empty)
        assert(Codec.decode(Codec.encode(full))==full)
        assert(Visibility.is_unit_visible(empty,0,"X"))
        var guard: Dictionary = _defend(empty)
        assert(guard.get("valid",false) and guard["reason"] == "defend_relay")
        assert(guard["destination"] == Vector2i(4,2))
        assert(_signature(guard) == _signature(_defend(full)))
        assert(Session.move(empty,"A",guard["destination"])["state"] == guard["state"])
        # Actual own resources must still constrain authoritative movement.
        var own_empty: Dictionary = empty.duplicate(true)
        var own:Dictionary=own_empty["units"][0]
        own["role"] = "tank"
        own["domain"] = "ground"
        own["target_domains"] = ["ground"]
        Logistics.equip(own)
        own["fuel"] = 0
        assert(Codec.decode(Codec.encode(own_empty))==own_empty)
        assert(not _defend(own_empty).get("valid",false))
    print("PASS AI public threat resources: private enemy ammo/fuel invariant, own fuel enforced, legal orders in fog and clear")
    quit(0)
