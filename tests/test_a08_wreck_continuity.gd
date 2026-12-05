extends SceneTree
const Continuity=preload("res://scripts/ui/A08WreckContinuity.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
var failures:int=0
var assertions:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    assertions+=1
    if not ok:
        failures+=1
        push_error("A08 continuity: "+label)

func fixture() -> Dictionary:
    var tiles:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain")
        tiles.append(row)
    var enemy:Dictionary=Roles.make_unit("A08-E",1,Vector2i(7,6),"bomber")
    enemy["hp"]=1
    return Session.start([Roles.make_unit("A07-K",0,Vector2i(6,6),"fighter"),enemy,
        Roles.make_unit("G01-F",1,Vector2i(9,7),"line")],tiles,0,false,false,false,false,false)

func mutate(state:Dictionary,key:String,value:Variant) -> Dictionary:
    var result:Dictionary=state.duplicate(true)
    for unit in result["units"]:
        if unit.get("id")=="A08-E":
            unit[key]=value
    return result

func _run() -> void:
    var before:Dictionary=fixture()
    var result:Dictionary=Session.attack(before,"A07-K","A08-E")
    var defeated:Dictionary=result.get("state",{})
    check(not defeated.is_empty(),"real engine defeat receipt")
    if defeated.is_empty():
        quit(1)
        return
    var found:bool=false
    for unit in defeated.get("units",[]):
        if unit.get("id")=="A08-E" and unit.get("hp")==0:
            found=true
    check(found,"retained authoritative zero hp")
    check(is_equal_approx(Continuity.LIFE,Terrain.BomberWrecks.LIFE),"duration contract")
    var receipt:Dictionary={"unit_id":"A08-E","faction":1,"cell":Vector2i(7,6),
        "viewer":0,"origin":Vector3(7,2.45,6),"elapsed":0.0,"a08_adopted_once":true}
    var snapshot:Dictionary=defeated.duplicate(true)
    var receipt_copy:Dictionary=receipt.duplicate(true)
    check(Continuity.can_carry(receipt,defeated,defeated,0,0),"same defeated public state")
    check(not Continuity.can_carry(receipt,before,defeated,0,0),"living previous state cannot carry")
    check(not Continuity.can_carry(receipt,defeated,mutate(defeated,"hp",1),0,0),"revived unit")
    check(not Continuity.can_carry(receipt,defeated,mutate(defeated,"pos",Vector2i(8,6)),0,0),"moved record")
    check(not Continuity.can_carry(receipt,defeated,mutate(defeated,"role","fighter"),0,0),"changed role")
    check(not Continuity.can_carry(receipt,defeated,mutate(defeated,"faction",0),0,0),"changed faction")
    check(not Continuity.can_carry(receipt,defeated,mutate(defeated,"hp",0.0),0,0),"malformed HP")
    var duplicate:Dictionary=defeated.duplicate(true)
    for unit in defeated["units"]:
        if unit.get("id")=="A08-E":
            duplicate["units"].append(unit.duplicate(true))
    check(not Continuity.can_carry(receipt,defeated,duplicate,0,0),"ambiguous unit id")
    var removed:Dictionary=defeated.duplicate(true)
    removed["units"]=removed["units"].filter(func(unit):return unit.get("id")!="A08-E")
    check(not Continuity.can_carry(receipt,defeated,removed,0,0),"missing defeated record")
    var changed_map:Dictionary=defeated.duplicate(true)
    changed_map["terrain"][0][0]="forest"
    check(not Continuity.can_carry(receipt,defeated,changed_map,0,0),"different map")
    check(not Continuity.can_carry(receipt,defeated,defeated,0,1),"changed viewer")
    var fog:Dictionary=defeated.duplicate(true)
    fog["fog_enabled"]=true
    for unit in fog["units"]:
        if unit.get("faction")==0 and unit.get("hp",0)>0:
            unit["pos"]=Vector2i(0,0)
    check(not Visibility.visible_cells(fog,0).has(receipt["cell"]),"fixture truly hidden")
    check(not Continuity.can_carry(receipt,defeated,fog,0,0),"new fog denies carry")
    check(not Continuity.can_carry(receipt,fog,defeated,0,0),"previous fog denies carry")
    for bad in [-0.01,2.0,INF,NAN,"0"]:
        var invalid:Dictionary=receipt.duplicate(true)
        invalid["elapsed"]=bad
        check(not Continuity.can_carry(invalid,defeated,defeated,0,0),"invalid or expired timer")
    var unadopted:Dictionary=receipt.duplicate(true)
    unadopted.erase("a08_adopted_once")
    check(not Continuity.can_carry(unadopted,defeated,defeated,0,0),"not previously adopted")
    check(defeated==snapshot and receipt==receipt_copy,"eligibility never mutates inputs")
    # Use the real existing visual controller to verify transfer of the
    # same mesh and timer. This is not a claim that the shared map bridge
    # has been wired yet; that belongs to the coordinated integration.
    var model:Node3D=Art.build(1,6)
    var original_id:int=model.get_instance_id()
    receipt["model"]=model
    var driver:=Terrain.BomberWrecks.new()
    root.add_child(driver)
    check(driver.adopt(receipt,0.23),"real native wreck adopted")
    driver.set_process(false)
    check(model.visible and Art.stage(model)==0 and (model.get_node("Effects/Impact") as Node3D).visible,"initial visible impact uses actual prior stage")
    driver.advance(0.10)
    check(model.visible and Art.stage(model)==0,"lead-in remains visible")
    var early:Array[Dictionary]=driver.take_for_refresh()
    check(early.size()==1 and early[0].get("prior_stage")==0,"prior damage retained across transfer")
    driver.free()
    driver=Terrain.BomberWrecks.new()
    root.add_child(driver)
    check(driver.adopt(early[0],0.23),"readopt during initial impact")
    driver.set_process(false)
    check(model.visible and Art.stage(model)==0,"early transfer never flashes missing or destroyed")
    driver.advance(0.60)
    check(model.visible and Art.stage(model)==4,"confirmed fall becomes destroyed stage")
    var carried:Array[Dictionary]=driver.take_for_refresh()
    check(carried.size()==1 and float(carried[0]["elapsed"])>=0.70,"timer survives detach")
    driver.free()
    if carried.size()!=1:
        model.free()
        quit(1)
        return
    check(Continuity.can_carry(carried[0],defeated,defeated,0,0),"real detached receipt eligible")
    var replacement:=Terrain.BomberWrecks.new()
    root.add_child(replacement)
    check(replacement.adopt(carried[0],0.23),"same mesh readopted")
    replacement.set_process(false)
    check(model.get_instance_id()==original_id and model.get_parent()==replacement,"identity retained")
    check(not model.has_meta("cell") and model.has_meta("tarvoka_a08_crash_visual_only"),"no selectable identity")
    replacement.advance(1.31)
    await process_frame
    check(not is_instance_valid(model),"remaining lifetime enforced")
    check(defeated==snapshot,"controller transfer never mutates game state")
    if failures==0:
        print("PASS A08 WRECK CONTINUITY: ",assertions," checks, real controller transfer")
    quit(0 if failures==0 else 1)
