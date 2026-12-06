extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Observation = preload("res://scripts/core/AIObservation.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Battle = preload("res://scripts/core/BattleActions.gd")

func _signature(order: Dictionary) -> Array:
    return [order.get("valid",false),order.get("action",""),order.get("reason",""),
        order.get("unit_id",""),order.get("destination",Vector2i(-1,-1)),
        order.get("attacker_id",""),order.get("defender_id",""),order.get("target_id","")]

func _initialize() -> void:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    for side in [0,1]:
        var start := Vector2i(2,3) if side == 0 else Vector2i(7,3)
        var forward := Vector2i.RIGHT if side == 0 else Vector2i.LEFT
        var remote := Vector2i(9,7) if side == 0 else Vector2i(0,7)
        for fog in [false,true]:
            var army: Array = [Roles.make_unit("A",side,start,"tank"),
                Roles.make_unit("X",1-side,start+forward,"tank"),
                Roles.make_unit("L",1-side,start+forward+Vector2i.DOWN,"logistics"),
                Roles.make_unit("Y",1-side,remote,"line")]
            army[0]["vision"] = 3
            var armed: Dictionary = Session.start(Logistics.equip_army(army),terrain,side,fog)
            assert(Visibility.is_unit_visible(armed,side,"X") and Visibility.is_unit_visible(armed,side,"L"))
            var dry: Dictionary = armed.duplicate(true)
            dry["units"][1]["ammo"] = 0
            dry["units"][1]["fuel"] = 0
            dry["units"][1]["reacted"] = true
            dry["units"][2]["fuel"] = 0
            dry["units"][2]["supply_ammo"] = 0
            dry["units"][2]["supply_fuel"] = 0
            dry["units"][2]["supply_used"] = true
            var snapshot: Dictionary = dry.duplicate(true)
            var a: Dictionary = Observation.for_faction(armed,side)
            var b: Dictionary = Observation.for_faction(dry,side)
            assert(a == b)
            assert(b["units"][0] == dry["units"][0])
            assert(b["units"][0].has("ammo") and b["units"][0].has("fuel"))
            var visible_count := 0
            for unit in b["units"]:
                if int(unit["faction"]) != side:
                    visible_count += 1
                    for key in Observation.PRIVATE_STOCK:
                        assert(not unit.has(key))
            assert(visible_count == (2 if fog else 3))
            assert(_signature(AI.step(dry)) == _signature(AI.step(armed)))
            # Planning does not invent ammunition: the real resolver still
            # distinguishes a capable counterattack from an exhausted one.
            var real_armed: Dictionary = Session.attack(armed,"A","X")
            var real_dry: Dictionary = Session.attack(dry,"A","X")
            assert(real_armed.get("valid",false) and real_dry.get("valid",false))
            assert(real_armed["counter_damage"] > 0 and real_dry["counter_damage"] == 0)
            assert(real_armed["damage"] == real_dry["damage"])
            assert(dry == snapshot and Codec.decode(Codec.encode(dry)) == dry)
            # Own empty stock remains a real constraint rather than being masked.
            var own_dry: Dictionary = armed.duplicate(true)
            own_dry["units"][0]["ammo"] = 0
            assert(Observation.for_faction(own_dry,side)["units"][0]["ammo"] == 0)
            assert(not Session.attack(own_dry,"A","X")["valid"])
    _check_collection_shapes(terrain)
    _check_public_exchange_stock(terrain)
    _check_summary_viewer_privacy(terrain)
    assert(Observation.for_faction({},-1).is_empty())
    print("PASS AI observation stock boundary: mirrored fog/clear, own stock intact, actual counterattack and save unchanged")
    quit(0)

# Optional systems are projected before the planner scores public objectives.
# Malformed arrays/dictionaries must not trigger an index error or return
# an unmasked copy of private enemy stock or treasury.
func _check_collection_shapes(terrain:Array)->void:
    for side in [0,1]:
        for fog in [false,true]:
            var state:Dictionary=Session.start([
                Roles.make_unit("own",side,Vector2i(3,2),"tank"),
                Roles.make_unit("opponent",1-side,Vector2i(4,2),"tank")
            ],terrain,side,fog,true,true,true)
            var snapshot:Dictionary=state.duplicate(true)
            assert(not Observation.for_faction(state,side).is_empty())
            assert(AI.step(state)["valid"])
            assert(Codec.decode(Codec.encode(state))==state)
            assert(Visibility.observed_state(state,-1).is_empty())
            assert(Visibility.observed_state(state,2).is_empty())
            var cases:Array=[]
            for system in ["economy","control"]:
                for value in [null,42,[]]:
                    var bad:Dictionary=state.duplicate(true)
                    bad[system]=value
                    cases.append(bad)
            for spec in [["credits",[]],["credits",[100]],["credits",{}],
                ["credits",[100,"100"]],["sites",null],["sites",[42]],
                ["sites",[{"pos":Vector2i(1,1),"kind":"city","owner":"0"}]],
                ["turn",[]],["next_unit",null],["modern",1]]:
                var bad:Dictionary=state.duplicate(true)
                bad["economy"][spec[0]]=spec[1]
                cases.append(bad)
            for spec in [["nodes",null],["nodes",[42]],
                ["nodes",[{"pos":[1,1],"owner":0}]],["scores",[0]],
                ["scores",[0,"0"]],["target",[]],["turns",null]]:
                var bad:Dictionary=state.duplicate(true)
                bad["control"][spec[0]]=spec[1]
                cases.append(bad)
            for bad in cases:
                var before:Dictionary=bad.duplicate(true)
                assert(Codec.encode(bad).is_empty())
                assert(Visibility.observed_state(bad,side).is_empty())
                assert(Observation.for_faction(bad,side).is_empty())
                assert(Hints.for_unit(bad,"own")["attacks"].is_empty())
                assert(not Hints.inspect_enemy(bad,"opponent",side)["valid"])
                var denied:Dictionary=AI.step(bad)
                assert(not denied["valid"] and denied["action"]=="none")
                assert(denied["state"]==before and bad==before)
                denied["state"]["units"][0]["hp"]=0
                assert(bad==before)
            var legal:Dictionary=state.duplicate(true)
            legal.erase("economy")
            legal.erase("control")
            assert(not Observation.for_faction(legal,side).is_empty())
            assert(AI.step(legal)["valid"] and state==snapshot)
    print("PASS AI observation collections: 92 malformed systems, mirrored fog/clear and no private fallback")

# A public damage forecast must not read private defender ammunition,
# even through a numeric conversion. Actual attacks remain authoritative.
func _check_public_exchange_stock(terrain:Array)->void:
    var checks:=0
    for side in [0,1]:
        for fog in [false,true]:
            var state:Dictionary=Session.start(Logistics.equip_army([
                Roles.make_unit("own",side,Vector2i(3,2),"tank"),
                Roles.make_unit("enemy",1-side,Vector2i(4,2),"tank")
            ]),terrain,side,fog)
            var expected:Dictionary=Battle.public_preview_exchange(state["units"][0],state["units"][1],terrain,{},state["units"])
            assert(expected["valid"] and expected["counter_damage"]>0)
            var hud:Dictionary=Hints.for_unit(state,"own")
            assert(hud["attacks"][Vector2i(4,2)]["counter_damage"]==expected["counter_damage"])
            for spec in [["ammo",null],["ammo",[]],["ammo",{}],["ammo","invalid"],
                ["ammo",false],["ammo",-1],["ammo",0],["ammo",100000],
                ["fuel",null],["fuel",[]],["fuel",0],["reacted",true],
                ["reacted",[]],["supply_ammo",[]],["supply_fuel",{}],["supply_used",null]]:
                var altered:Dictionary=state.duplicate(true)
                altered["units"][1][spec[0]]=spec[1]
                var before:Dictionary=altered.duplicate(true)
                var quote:Dictionary=Battle.public_preview_exchange(altered["units"][0],altered["units"][1],terrain,{},altered["units"])
                assert(quote==expected)
                assert(Hints.for_unit(altered,"own")==hud)
                assert(altered==before)
                checks+=1
            var dry:Dictionary=state.duplicate(true)
            dry["units"][1]["ammo"]=0
            dry["units"][1]["reacted"]=true
            var actual:Dictionary=Session.attack(dry,"own","enemy")
            assert(actual["valid"] and actual["counter_damage"]==0)
            assert(Hints.for_unit(dry,"own")==hud)
    assert(checks==64)
    print("PASS public exchange stock privacy: 64 private variants, HUD parity and real counterattack")

# Summary fallback is private only to the presentation viewer, even if
# the opposing side is currently active and the selection is stale.
func _check_summary_viewer_privacy(terrain:Array)->void:
    var checks:=0
    for viewer in [0,1]:
        for fog in [false,true]:
            for active in [viewer,1-viewer]:
                var state:Dictionary=Session.start(Logistics.equip_army([
                    Roles.make_unit("own",viewer,Vector2i(3,2),"tank"),
                    Roles.make_unit("enemy",1-viewer,Vector2i(4,2),"tank")
                ]),terrain,active,fog)
                var expected:Dictionary=Hints.inspect_enemy(state,"enemy",viewer)
                assert(expected["valid"])
                assert(Hints.unit_summary(state,"enemy",viewer)==expected["summary"])
                assert(Hints.unit_summary(state,"own",viewer).contains("Municion 5/5"))
                for spec in [["ammo",0],["ammo",[]],["fuel",0],["fuel",null],
                    ["acted",true],["moved",true],["reacted",true],["supply_used",{}]]:
                    var altered:Dictionary=state.duplicate(true)
                    altered["units"][1][spec[0]]=spec[1]
                    var before:Dictionary=altered.duplicate(true)
                    assert(Hints.unit_summary(altered,"enemy",viewer)==expected["summary"])
                    assert(altered==before)
                    checks+=1
                var hidden:Dictionary=state.duplicate(true)
                hidden["units"][1]["pos"]=Vector2i(9,7)
                if fog:
                    assert(Hints.unit_summary(hidden,"enemy",viewer)=="Unidad no disponible.")
                var malformed:Dictionary=state.duplicate(true)
                malformed["units"][0]["fuel"]=[]
                assert(Hints.unit_summary(malformed,"own",viewer)=="Unidad no disponible.")
                assert(Hints.unit_summary(state,"enemy",2)=="Unidad no disponible.")
    assert(checks==64)
    print("PASS unit summary viewer privacy: 64 private variants, active/opposing phase and hidden contact denial")
