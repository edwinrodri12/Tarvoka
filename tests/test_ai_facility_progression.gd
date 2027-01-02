extends SceneTree

const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    for side in [0,1]:
        for fog in [false,true]:
            var scenario := _setup(side,fog,"uav_recon",true)
            var state: Dictionary = scenario.state
            var cell: Vector2i = scenario.cell
            var original: Dictionary = state.duplicate(true)
            assert(Visibility.is_unit_visible(state,side,"B"))
            var order := AI.step(state)
            assert(order.get("action") == "upgrade" and order.get("cell") == cell)
            assert(order["cost"] == 550 and order["state"]["economy"]["credits"][side] == 2450)
            assert(state == original)
            assert(not Economy.can_purchase(order["state"],cell,"sam"))
            var resumed: Dictionary = Session.end_turn(Session.end_turn(order["state"])["state"])["state"]
            _limit(resumed,cell)
            var recruit := AI.step(resumed)
            assert(recruit.get("action") == "produce" and recruit["state"]["units"].back()["role"] == "sam")

            var poor: Dictionary = state.duplicate(true)
            poor["economy"]["credits"][side] = 550 + Economy.cost("sam") - 1
            var fallback:=AI.step(poor)
            assert(fallback.get("action")=="produce" and fallback.state.units.back().role=="mobile_aa")
            var danger:=_setup(side,fog,"attack_heli",true)
            var urgent:=AI.step(danger.state)
            assert(urgent.get("action")=="produce" and urgent.state.units.back().role=="mobile_aa")
            var vanilla := _setup(side,fog,"uav_recon",false)
            assert(AI.step(vanilla.state).get("action") != "upgrade")
            var armor := _setup(side,fog,"tank",true,true)
            assert(Visibility.is_unit_visible(armor.state,side,"B"))
            var counter := AI.step(armor.state)
            # Against armour the barracks improves to train commandos.
            assert(counter.get("action") == "upgrade" and counter["cell"] == armor.cell and counter["cost"] == 250)
            var trained: Dictionary = Session.end_turn(Session.end_turn(counter["state"])["state"])["state"]
            _limit(trained,armor.cell)
            var commando := AI.step(trained)
            assert(commando.get("action") == "produce" and commando["state"]["units"].back()["role"] == "infantry_commando" and commando["cost"] == 400)
            var camp_fixture := _setup(side,fog,"uav_recon",true,true)
            var camps: Dictionary = Session.configure_camps(camp_fixture.state,{"construction":{
                "defensivo":{"cost":80,"hp":7},"reconocimiento":{"cost":70,"hp":5,"vision":2},
                "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
                "medical":{"medical_hp":2,"medical_cost":40}})
            assert(camps["valid"])
            var camp_armor: Dictionary = Session.configure_camps(armor.state,camps["state"]["camp_rules"])
            assert(camp_armor["valid"])
            assert(AI.step(camp_armor["state"]).get("action") == "upgrade")
            var investments := AI.step(camps["state"])
            assert(investments.get("action") == "upgrade" and investments["cost"] == 250)
            var next: Dictionary = Session.end_turn(Session.end_turn(investments["state"])["state"])["state"]
            _limit(next,camp_fixture.cell)
            var builder := AI.step(next)
            assert(builder.get("action") == "produce" and builder["state"]["units"].back()["role"] == "engineer")

        var hidden := _setup(side,true,"uav_recon",true,false,true)
        assert(not Visibility.is_unit_visible(hidden.state,side,"B"))
        assert(AI.step(hidden.state).get("action") != "upgrade")
    print("PASS AI facility: 4 mirrored configurations, visible counters, depot and barracks upgrades and purchases, low funds, legacy and 2 hidden threats")
    quit(0)

func _setup(side: int, fog: bool, enemy: String, progression: bool, barracks: bool = false, hidden: bool = false) -> Dictionary:
    var edge := 0 if side == 0 else 9
    var nearby := 1 if side == 0 else 8
    var target := 2 if side == 0 else 7
    if hidden:
        target = 9 - nearby
    var units := [Roles.make_unit("A",side,Vector2i(nearby,3),"line"),
        Roles.make_unit("C",side,Vector2i(nearby,4),"line"),
        Roles.make_unit("B",1-side,Vector2i(target,3),enemy)]
    var state := Session.start(units,Scenarios.terrain(0),side,fog,false,true,true,false,"clear",false,progression)
    state["economy"]["credits"] = [3000,3000]
    var cell := Vector2i(edge,3 if barracks else 5)
    _limit(state,cell)
    return {"state":state,"cell":cell}

func _limit(state: Dictionary, cell: Vector2i) -> void:
    for unit in state["units"]:
        if unit["faction"] == state["faction"]:
            unit["acted"] = true
    for site in state["economy"]["sites"]:
        if site["pos"] != cell and site["kind"] != "city":
            site["owner"] = -1
