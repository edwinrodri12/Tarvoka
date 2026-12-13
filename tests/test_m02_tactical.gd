extends SceneTree
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Art = preload("res://scripts/ui/M02MissileBoatV1.gd")
const Actions = preload("res://scripts/ui/M02BattleActionsV1.gd")
var failures: int = 0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("M02 TACTICAL: "+label)

func unit(id: String,cell: Vector2i,hp: int,faction: int=0) -> Dictionary:
    return {"id":id,"role":"missile_boat","domain":"naval","target_domains":["naval"],"pos":cell,"hp":hp,"faction":faction}

func make_scene(units: Array,cells: Dictionary) -> Node3D:
    var scene := Node3D.new()
    scene.set_meta("visual_only",true)
    scene.set_meta("public_cells",cells)
    scene.set_meta("viewer",0)
    var state: Dictionary={"units":units}
    var counters: Dictionary=Terrain._make_units(scene,state,cells,"",0)
    scene.set_meta("units",counters)
    var controller := Actions.new()
    controller.name="M02_AccionesBatalla"
    scene.add_child(controller)
    root.add_child(scene)
    controller.set_process(false)
    return scene

func _run() -> void:
    var cells: Dictionary={}
    for x in range(14):
        for y in range(2):
            cells[Vector2i(x,y)]={"kind":"water","seen":true,"visible":true}
    cells[Vector2i(13,1)]={"kind":"water","seen":true,"visible":false}
    var fleet: Array=[]
    for i in range(10):
        fleet.append(unit("boat%d"%i,Vector2i(i,0),8 if i==0 else 2))
    fleet.append(unit("hidden",Vector2i(13,1),8,1))
    fleet.append(unit("dead",Vector2i(12,1),0,1))
    var scene:=make_scene(fleet,cells)
    var counters: Dictionary=scene.get_meta("units")
    check(counters.get("m02_visible")==10 and counters.get("m02_lod8")==8,"ten real boats, eight detailed")
    for i in range(10):
        var actor:=Actions.public_actor(scene,"boat%d"%i)
        check(Art.has_model(actor),"real model "+str(i))
        if actor!=null:
            check(int(actor.get_meta("m02_lod"))==(8 if i<8 else 6),"bounded LOD")
            check(int(actor.get_meta("m02_damage"))==(0 if i==0 else 3),"living damage")
            check(actor.scale.is_equal_approx(Vector3.ONE*0.46),"cell-safe scale")
    check(scene.get_node_or_null("Unidad3D_hidden")==null and scene.get_node_or_null("Unidad3D_dead")==null,"no hidden/dead allocation")
    scene.free()

    var before: Dictionary={"units":[unit("a",Vector2i(0,0),8),unit("b",Vector2i(2,0),8,1),unit("hidden",Vector2i(13,1),8,1)]}
    var old:=make_scene(before["units"],cells)
    var move_order: Dictionary={"kind":"move","unit_id":"a","cell":Vector2i(1,0)}
    var captured:=Actions.capture(old,before,move_order,0)
    var moved: Dictionary={"units":[unit("a",Vector2i(1,0),8),unit("b",Vector2i(2,0),8,1)]}
    var snapshot:=moved.duplicate(true)
    var effects:=Actions.collect(captured,moved,old)
    check(effects["actions"].size()==1 and effects["actions"][0]["translate"],"confirmed adjacent water move")
    var long_order: Dictionary={"kind":"move","unit_id":"a","cell":Vector2i(4,0)}
    var long_capture:=Actions.capture(old,before,long_order,0)
    var long_result:=Actions.collect(long_capture,{"units":[unit("a",Vector2i(4,0),8)]},old)
    check(long_result["actions"].size()==1 and not long_result["actions"][0]["translate"],"unknown multi-cell route never interpolated")
    var unchanged_result:=Actions.collect(captured,before,old)
    check(unchanged_result["actions"].is_empty(),"uncommitted destination does not animate")
    old.free()
    scene=make_scene(moved["units"],cells)
    var controller:=scene.get_node("M02_AccionesBatalla") as Actions
    var actor:=Actions.public_actor(scene,"a")
    var final_position:=actor.position
    check(controller.play(effects["actions"][0]),"play move")
    check(not controller.play(effects["actions"][0]),"duplicate rejected")
    controller.advance(0.0)
    check(is_equal_approx(actor.position.x,final_position.x-Terrain.CELL),"canonical source")
    controller.advance(0.4)
    check(actor.position.x<final_position.x and actor.get_node("WaterFX/Wake").visible,"moving wake")
    controller.advance(0.5)
    check(actor.position.is_equal_approx(final_position) and not actor.get_node("WaterFX/Wake").visible,"clean move completion")
    check(moved==snapshot,"state unchanged by visual playback")

    var attack: Dictionary={"kind":"attack","unit_id":"a","target_id":"b","cell":Vector2i(2,0)}
    captured=Actions.capture(scene,moved,attack,0)
    var damaged: Dictionary={"units":[unit("a",Vector2i(1,0),6),unit("b",Vector2i(2,0),3,1)]}
    effects=Actions.collect(captured,damaged,scene)
    check(effects["actions"].size()==3 and effects["wrecks"].is_empty(),"attack and two damage reactions")
    scene.free()
    scene=make_scene(damaged["units"],cells)
    controller=scene.get_node("M02_AccionesBatalla") as Actions
    for action in effects["actions"]:
        check(controller.play(action),"play confirmed participant")
    actor=Actions.public_actor(scene,"a")
    var enemy:=Actions.public_actor(scene,"b")
    controller.advance(5.0)
    check(actor.get_node("Body/Damage/ActionFlash").visible and enemy.get_node("Body/Damage/ImpactFlash").visible,"slow frame preserves flash")
    controller.advance(5.0)
    controller.advance(5.0)
    check(actor.get_node("Body/Damage/ImpactFlash").visible,"counter-hit waits behind attack")
    controller.advance(5.0)
    check(int(actor.get_meta("m02_damage"))==1 and int(enemy.get_meta("m02_damage"))==2,"damage survives restoration")

    captured=Actions.capture(scene,damaged,attack,0)
    var defeated: Dictionary={"units":[unit("a",Vector2i(1,0),6),unit("b",Vector2i(2,0),0,1)]}
    effects=Actions.collect(captured,defeated,scene)
    check(effects["wrecks"].size()==1 and scene.get_node_or_null("Unidad3D_b")==null,"detached actual defeated model")
    scene.free()
    scene=make_scene(defeated["units"],cells)
    controller=scene.get_node("M02_AccionesBatalla") as Actions
    if effects["wrecks"].size()==1:
        var wreck: Node3D=effects["wrecks"][0]["actor"]
        check(controller.play_wreck(effects["wrecks"][0]),"adopt public wreck")
        check(wreck.has_meta(Actions.WRECK) and not wreck.has_meta("cell") and scene.get_node_or_null("Unidad3D_b")==null,"wreck not tactical actor")
        controller.advance(5.0)
        check(wreck.get_node("WaterFX/Disturbance").visible,"slow frame preserves sinking")
        var phase_transform: Transform3D=wreck.get_node("Body").transform
        var carried:=controller.take_wrecks(defeated,defeated)
        check(carried.size()==1 and wreck.get_parent()==null,"same-match carry")
        scene.free()
        scene=make_scene(defeated["units"],cells)
        controller=scene.get_node("M02_AccionesBatalla") as Actions
        if carried.size()==1:
            check(controller.resume_wreck(carried[0]),"resume verified wreck")
            check(wreck.get_node("Body").transform.is_equal_approx(phase_transform),"preserved sinking phase")
            controller.advance(5.0)
            check(wreck.get_parent()==null,"expired wreck removed")
        else:
            if is_instance_valid(wreck) and wreck.get_parent()==null:
                wreck.free()
    var hidden_order: Dictionary={"kind":"attack","unit_id":"a","target_id":"hidden","cell":Vector2i(13,1)}
    var hidden_prior: Dictionary={"units":[unit("a",Vector2i(1,0),6),unit("hidden",Vector2i(13,1),8,1)]}
    captured=Actions.capture(scene,hidden_prior,hidden_order,0)
    check(captured.get("participants",{}).has("a") and not captured["participants"].has("hidden"),"visible attacker but no hidden target receipt")
    scene.free()
    if failures==0:
        print("PASS M02 TACTICAL: fleet LOD, public receipts, movement, combat, wreck cleanup")
    quit(0 if failures==0 else 1)
