extends SceneTree
const Session=preload("res://scripts/core/BattleSession.gd")
const Services=preload("res://scripts/core/CampServices.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Logistics=preload("res://scripts/core/Logistics.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const Camps=preload("res://scripts/core/CampTactics.gd")

func _camp(kind:String,cell:Vector2i,side:int=0) -> Dictionary:
    return {"kind":kind,"pos":cell,"owner":side,"hp":5,"max_hp":5,"vision":0}

func _initialize() -> void:
    var map: Array=[]
    for y in range(8):
        var row: Array=[]
        row.resize(10)
        row.fill("plain")
        map.append(row)
    var units: Array=[
        Roles.make_unit("tank",0,Vector2i(3,2),"tank"),
        Roles.make_unit("guard",0,Vector2i(6,2),"line"),
        Roles.make_unit("near",0,Vector2i(3,3),"line"),
        Roles.make_unit("foe",1,Vector2i(7,5),"tank")
    ]
    var state: Dictionary=Session.start(units,map,0,false,false,true,true)
    assert(state.has("economy"))
    state["camps"]=[_camp("suministros",Vector2i(3,2)),_camp("medico",Vector2i(6,2))]
    assert(Camps.valid(state))
    state["units"][0]["ammo"]-=2
    state["units"][0]["fuel"]-=4
    state["units"][1]["hp"]-=3
    state["units"][2]["ammo"]-=2
    state["units"][2]["hp"]-=3
    state["units"][1]["acted"]=true
    var original: Dictionary=state.duplicate(true)
    var policy: Dictionary={"medical_hp":2,"medical_cost":40}
    assert(Services.valid_policy(policy))
    assert(not Services.valid_policy({"medical_hp":0,"medical_cost":0}))
    assert(not Services.quote(state,state["camps"][0],state["units"][2],policy)["valid"])
    assert(not Services.quote(state,state["camps"][1],state["units"][0],policy)["valid"])
    var result: Dictionary=Services.apply_end_turn(state,policy)
    assert(state==original)
    assert(result["units"][0]["ammo"]==Logistics.ammo_capacity("tank"))
    assert(result["units"][0]["fuel"]==Logistics.fuel_capacity("tank"))
    assert(result["units"][1]["hp"]==9)
    assert(result["units"][2]==original["units"][2])
    assert(result["economy"]["credits"][0]==original["economy"]["credits"][0]-80)
    assert(result["economy"]["credits"][1]==original["economy"]["credits"][1])
    assert(result["economy"]["sites"]==original["economy"]["sites"])
    assert(Codec.decode(Codec.encode(result))==result)
    var end: Dictionary=Session.end_turn(state,policy)
    assert(end["valid"] and end["state"]["units"][1]["hp"]==9)
    var legacy: Dictionary=Session.end_turn(state)
    assert(legacy["state"]["units"][1]["hp"]==7)
    assert(legacy["state"]["units"][0]["ammo"]==original["units"][0]["ammo"])
    var poor: Dictionary=state.duplicate(true)
    poor["economy"]["credits"][0]=20
    var limited: Dictionary=Services.apply_end_turn(poor,policy)
    assert(limited["economy"]["credits"][0]==0)
    assert(limited["units"][0]["ammo"]==poor["units"][0]["ammo"]+1)
    assert(limited["units"][0]["fuel"]==poor["units"][0]["fuel"]+2)
    assert(limited["units"][1]["hp"]==7)
    var enemy: Dictionary=state.duplicate(true)
    enemy["camps"][0]["owner"]=1
    assert(not Services.quote(enemy,enemy["camps"][0],enemy["units"][0],policy)["valid"])
    var vehicle: Dictionary=state.duplicate(true)
    vehicle["units"][0]["pos"]=Vector2i(6,2)
    vehicle["units"][1]["pos"]=Vector2i(3,2)
    vehicle["units"][0]["hp"]-=3
    assert(not Services.quote(vehicle,vehicle["camps"][1],vehicle["units"][0],policy)["valid"])
    var invalid: Dictionary=Services.apply_end_turn(state,{})
    assert(invalid==original)
    print("PASS camp services: exact occupancy, paid supply, infantry medicine, budget, save and explicit turn policy")
    quit(0)
