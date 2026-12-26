extends SceneTree

const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Progress = preload("res://scripts/core/FacilityProgression.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    for side in [0,1]:
        for fog in [false,true]:
            _verify(side,fog)
    print("PASS barracks progression: 4 mirrored cases; workshop purchase, barracks queue, engineer unlock and camp, sniper III, save and legacy")
    quit(0)

func _verify(side: int, fog: bool) -> void:
    var terrain: Array = Scenarios.terrain(0)
    var factory := Vector2i(0 if side == 0 else 9,3)
    var armor := factory + Vector2i(0,-2)
    var formation: Array = Roles.modern_armies(true)
    var standard: Dictionary = Session.start(formation,terrain,side,fog,false,true,true,true)
    var new_rules: Dictionary = Session.start(formation,terrain,side,fog,false,true,true,true,"clear",false,true)
    # Retired infantry is not sold anywhere since 24-dic.
    assert(not Economy.can_purchase(standard,armor,"piercer") and not Economy.can_purchase(standard,factory,"piercer"))
    assert(Economy.can_purchase(standard,armor,"apc") and not Economy.can_purchase(standard,factory,"apc"))
    assert(Economy.can_purchase(standard,factory,"engineer"))
    assert(Economy.can_purchase(new_rules,armor,"logistics"))
    assert(not Economy.can_purchase_any(new_rules,factory,["piercer","engineer","assault","infantry_sniper","logistics"]))
    assert(not Economy.can_purchase(new_rules,factory,"engineer"))
    assert(not Session.purchase(new_rules,factory,"engineer")["valid"])

    var low: Dictionary = new_rules.duplicate(true)
    low["economy"]["credits"] = [400,400]
    var bought: Dictionary = Session.purchase(low,armor,"logistics")
    assert(bought["valid"] and bought["cost"] == 300)
    var unit: Dictionary = bought["state"]["units"].back()
    assert(unit["role"] == "logistics" and unit["hp"] == 8 and unit["attack"] == 0)
    assert(bought["state"]["economy"]["credits"][side] == 100)
    assert(bought["state"]["economy"]["credits"][1-side] == 400)
    assert(not Session.upgrade_facility(bought["state"],armor)["valid"])
    assert(Codec.decode(Codec.encode(bought["state"])) == bought["state"])
    var upgrade: Dictionary = Session.upgrade_facility(low,factory)
    assert(upgrade["valid"] and upgrade["tier"] == "II" and upgrade["cost"] == 250)
    assert(upgrade["state"]["economy"]["credits"][side] == 150)
    assert(not Session.purchase(upgrade["state"],factory,"line")["valid"])
    assert(not Session.purchase(upgrade["state"],factory,"engineer")["valid"])
    var phase: Dictionary = Session.end_turn(upgrade["state"])
    assert(phase["valid"])
    phase = Session.end_turn(phase["state"])
    assert(phase["valid"])
    var available: Dictionary = phase["state"]
    assert(available["economy"]["credits"][side] == 400)
    assert(not Economy.can_purchase(available,factory,"infantry_sniper"))
    var elite: Dictionary = Session.upgrade_facility(available,factory)
    assert(elite.valid and elite.tier=="III" and elite.cost==400)
    assert(not Session.purchase(elite.state,factory,"infantry_sniper").valid)
    var recruited:Dictionary=Session.end_turn(Session.end_turn(elite.state).state).state
    assert(Economy.site_at(recruited.economy,factory)[Progress.TIER]=="III")
    assert(not Session.upgrade_facility(recruited,factory).valid)
    assert(Codec.decode(Codec.encode(recruited))==recruited)
    assert(Codec.decode(Codec.encode(available)) == available)
    var sufficient: Dictionary = new_rules.duplicate(true)
    var progress: Dictionary = Session.upgrade_facility(sufficient,factory)
    var end: Dictionary = Session.end_turn(progress["state"])
    end = Session.end_turn(end["state"])
    assert(end["valid"] and Economy.can_purchase(end["state"],factory,"engineer"))
    var tier3:Dictionary=Session.upgrade_facility(end.state,factory)
    var next:Dictionary=Session.end_turn(Session.end_turn(tier3.state).state).state
    assert(Session.purchase(next,factory,"infantry_sniper").valid and not Session.purchase(next,factory,"assault").valid)
    var engineer: Dictionary = Session.purchase(end["state"],factory,"engineer")
    assert(engineer["valid"] and Camps.kind_for(engineer["state"]["units"].back()["role"]) == "defensivo")
    var encamped: Dictionary = engineer["state"]
    var engineer_id: String = encamped["units"].back()["id"]
    encamped = Session.end_turn(Session.end_turn(encamped)["state"])["state"]
    var rules := {"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    var setup: Dictionary = Session.configure_camps(encamped,rules)
    assert(setup["valid"])
    var moved: Dictionary = Session.move(setup["state"],engineer_id,factory+Vector2i(0,1))
    assert(moved["valid"])
    var opening_bank: int = moved["state"]["economy"]["credits"][side]
    var built: Dictionary = Session.deploy_camp(moved["state"],engineer_id,"defensivo")
    assert(built["valid"] and built["state"]["economy"]["credits"][side] == opening_bank-80)
    assert(Codec.decode(Codec.encode(built["state"])) == built["state"])
    var invalid: Dictionary = end["state"].duplicate(true)
    Economy.site_at(invalid["economy"],factory)[Progress.TIER] = "IV"
    assert(Codec.encode(invalid).is_empty())
