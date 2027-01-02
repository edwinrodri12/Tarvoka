extends SceneTree
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Art = preload("res://scripts/ui/M06SubmarineV1.gd")
const Actions = preload("res://scripts/ui/M06BattleActionsV1.gd")
var failures: int = 0

func _initialize() -> void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("M06 TACTICAL: "+label)

func unit(id: String,cell: Vector2i,hp: int,faction: int=0) -> Dictionary:
    return {"id":id,"role":"submarine","domain":"naval","target_domains":["naval"],"pos":cell,"hp":hp,"faction":faction}

func make_scene(units: Array,cells: Dictionary) -> Node3D:
    var scene := Node3D.new()
    scene.set_meta("visual_only",true)
    scene.set_meta("public_cells",cells)
    scene.set_meta("viewer",0)
    var state: Dictionary={"units":units}
    var counters: Dictionary=Terrain._make_units(scene,state,cells,"",0)
    scene.set_meta("units",counters)
    var controller := Actions.new()
    controller.name="M06_AccionesBatalla"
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
        fleet.append(unit("boat%d"%i,Vector2i(i,0),12 if i==0 else 2))
    fleet.append(unit("hidden",Vector2i(13,1),8,1))
    fleet.append(unit("dead",Vector2i(12,1),0,1))
    var scene:=make_scene(fleet,cells)
    var counters: Dictionary=scene.get_meta("units")
    check(counters.get("m06_visible")==10 and counters.get("m06_lod8")==8,"ten real boats, eight detailed")
    for i in range(10):
        var actor:=Actions.public_actor(scene,"boat%d"%i)
        check(Art.has_model(actor),"real model "+str(i))
        if actor!=null:
            check(int(actor.get_meta("m06_lod"))==(8 if i<8 else 6),"bounded LOD")
            check(int(actor.get_meta("m06_damage"))==(0 if i==0 else 3),"living damage")
            check(actor.scale.is_equal_approx(Vector3.ONE*0.39),"cell-safe scale")
    check(scene.get_node_or_null("Unidad3D_hidden")==null and scene.get_node_or_null("Unidad3D_dead")==null,"no hidden/dead allocation")
    var fleet_controller:=scene.get_node("M06_AccionesBatalla") as Actions
    var first_damaged:=Actions.public_actor(scene,"boat1")
    var last_damaged:=Actions.public_actor(scene,"boat9")
    var first_smoke:=first_damaged.get_node("Body/Damage/Smoke/Puff_0") as Node3D
    var last_smoke:=last_damaged.get_node("Body/Damage/Smoke/Puff_0") as Node3D
    var first_rest:=first_smoke.transform
    var last_rest:=last_smoke.transform
    fleet_controller.advance_ambient(0.125)
    check(not first_smoke.transform.is_equal_approx(first_rest) and last_smoke.transform.is_equal_approx(last_rest),"ambient batch capped at eight")
    fleet_controller.advance_ambient(0.125)
    check(not last_smoke.transform.is_equal_approx(last_rest),"round robin reaches ninth damaged boat")
    var ambient_action: Dictionary={"id":"boat1","kind":"attack","cell":Vector2i(1,0),"faction":0}
    check(fleet_controller.play(ambient_action),"active actor owns its smoke phase")
    fleet_controller.advance(0.30)
    var action_smoke:=first_smoke.transform
    fleet_controller.advance_ambient(0.125)
    fleet_controller.advance_ambient(0.125)
    check(first_smoke.transform.is_equal_approx(action_smoke),"ambient never overwrites action phase")
    first_damaged.free()
    fleet_controller.advance_ambient(0.125)
    fleet_controller.advance(0.5)
    scene.free()

    var before: Dictionary={"faction":0,"units":[unit("a",Vector2i(0,0),8),unit("b",Vector2i(2,0),8,1),unit("hidden",Vector2i(13,1),8,1)]}
    var old:=make_scene(before["units"],cells)
    var move_order: Dictionary={"kind":"move","unit_id":"a","cell":Vector2i(1,0)}
    var captured:=Actions.capture(old,before,move_order,0)
    var moved: Dictionary={"faction":0,"units":[unit("a",Vector2i(1,0),8),unit("b",Vector2i(2,0),8,1)]}
    var snapshot:=moved.duplicate(true)
    var move_event: Dictionary={"kind":"move","unit_id":"a","result":{"valid":true,"state":moved}}
    var player_receipt:=Actions.seal(captured,move_event,moved)
    check(not player_receipt.is_empty(),"player commit receipt")
    check(Actions.consume(player_receipt.duplicate(false),moved.duplicate(true),old).is_empty(),"reject stale player state")
    var effects:=Actions.consume(player_receipt,moved,old)
    check(player_receipt.is_empty() and effects.get("actions",[]).size()==1,"player receipt consumed once")
    check(effects["actions"][0]["translate"],"confirmed adjacent water move")
    var long_order: Dictionary={"kind":"move","unit_id":"a","cell":Vector2i(4,0)}
    var long_capture:=Actions.capture(old,before,long_order,0)
    var long_result:=Actions.collect(long_capture,{"units":[unit("a",Vector2i(4,0),8)]},old)
    check(long_result["actions"].size()==1 and not long_result["actions"][0]["translate"],"unknown multi-cell route never interpolated")
    var unchanged_result:=Actions.collect(captured,before,old)
    check(unchanged_result["actions"].is_empty(),"uncommitted destination does not animate")
    old.free()
    scene=make_scene(moved["units"],cells)
    var controller:=scene.get_node("M06_AccionesBatalla") as Actions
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
    var damaged: Dictionary={"faction":0,"units":[unit("a",Vector2i(1,0),6),unit("b",Vector2i(2,0),3,1)]}
    var attack_event: Dictionary={"kind":"attack","unit_id":"a","result":{"valid":true,"state":damaged,"attacker_id":"a","defender_id":"b","damage":5,"counter_damage":2}}
    player_receipt=Actions.seal(captured,attack_event,damaged)
    check(not player_receipt.is_empty(),"exact player exchange")
    attack_event["result"]["counter_damage"]=1
    check(Actions.seal(captured,attack_event,damaged).is_empty(),"reject fabricated player counterfire")
    attack_event["result"]["counter_damage"]=2
    attack_event["result"]["defender_id"]="hidden"
    check(Actions.seal(captured,attack_event,damaged).is_empty(),"reject incorrect target")
    attack_event["result"]["defender_id"]="b"
    effects=Actions.consume(player_receipt,damaged,scene)
    check(effects.get("actions",[]).size()==4 and effects.get("wrecks",[]).is_empty(),"two confirmed shots and two damage reactions")
    check(effects.get("actions",[]).filter(func(e: Dictionary)->bool: return bool(e.get("counter",false))).size()==1,"one confirmed counterfire")
    var aim_receipts: Dictionary={}
    for visual in effects["actions"]:
        if visual["kind"]=="attack":
            aim_receipts[visual["id"]]=visual.get("heading",Vector2i.ZERO)
    check(aim_receipts=={"a":Vector2i(1,0),"b":Vector2i(-1,0)},"opposed public target headings")
    scene.free()
    scene=make_scene(damaged["units"],cells)
    controller=scene.get_node("M06_AccionesBatalla") as Actions
    for action in effects["actions"]:
        check(controller.play(action),"play confirmed participant")
    actor=Actions.public_actor(scene,"a")
    var enemy:=Actions.public_actor(scene,"b")
    var original_yaw: float=actor.rotation.y
    var enemy_yaw: float=enemy.rotation.y
    controller.advance(5.0)
    check(is_equal_approx(actor.rotation.y,-PI*0.5),"attack points at verified public enemy")
    check(actor.get_meta(Actions.FLAG,"")=="attack" and actor.get_node("WaterFX/Disturbance").visible and enemy.get_node("Body/Damage/Impact").visible,"slow frame preserves attack and impact")
    controller.advance(5.0)
    controller.advance(5.0)
    check(is_equal_approx(enemy.rotation.y,PI*0.5),"counterattack points at verified public attacker")
    check(actor.get_node("Body/Damage/Impact").visible and enemy.get_meta(Actions.FLAG,"")=="attack" and enemy.get_node("WaterFX/Disturbance").visible,"counterfire follows initial impact")
    controller.advance(5.0)
    check(int(actor.get_meta("m06_damage"))==2 and int(enemy.get_meta("m06_damage"))==3,"damage survives restoration")
    check(is_equal_approx(actor.rotation.y,original_yaw) and is_equal_approx(enemy.rotation.y,enemy_yaw),"canonical yaw restored after exchange")

    captured=Actions.capture(scene,damaged,attack,0)
    var defeated: Dictionary={"faction":0,"units":[unit("a",Vector2i(1,0),6),unit("b",Vector2i(2,0),0,1)]}
    var lethal_event: Dictionary={"kind":"attack","unit_id":"a","result":{"valid":true,"state":defeated,"attacker_id":"a","defender_id":"b","damage":3,"counter_damage":0}}
    player_receipt=Actions.seal(captured,lethal_event,defeated)
    check(not player_receipt.is_empty(),"verified fatal exchange")
    # A new confirmed defeat can interrupt a prior movement animation.
    # The wreck must start at its authoritative destination, not mid-cell.
    var canonical_wreck: Vector3=enemy.get_meta("m06_rest_position")
    enemy.position=canonical_wreck+Vector3(-0.8,0,0)
    effects=Actions.consume(player_receipt,defeated,scene)
    check(enemy.position.is_equal_approx(canonical_wreck),"wreck anchored to canonical cell")
    check(effects.get("actions",[]).size()==1 and not effects["actions"][0].get("counter",false),"defeated target does not fire")
    check(effects["wrecks"].size()==1 and scene.get_node_or_null("Unidad3D_b")==null,"detached actual defeated model")
    scene.free()
    scene=make_scene(defeated["units"],cells)
    controller=scene.get_node("M06_AccionesBatalla") as Actions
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
        controller=scene.get_node("M06_AccionesBatalla") as Actions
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
    check(captured.get("headings",{}).is_empty(),"hidden target never leaks through aim")
    scene.free()

    var ai_before: Dictionary={"faction":1,"units":[unit("a",Vector2i(1,0),8),unit("b",Vector2i(3,0),8,1)]}
    var ai_after: Dictionary={"faction":1,"units":[unit("a",Vector2i(1,0),8),unit("b",Vector2i(2,0),8,1)]}
    scene=make_scene(ai_before["units"],cells)
    var ai_order: Dictionary={"kind":"move","unit_id":"b","cell":Vector2i(2,0)}
    var event: Dictionary={"kind":"move","unit_id":"b","result":{"valid":true,"state":ai_after,"action":"move","unit_id":"b","destination":Vector2i(2,0)}}
    captured=Actions.capture(scene,ai_before,ai_order,0,true)
    var receipt:=Actions.seal_ai(captured,event,ai_after)
    check(not receipt.is_empty(),"exact public AI move receipt")
    check(Actions.consume_ai(receipt.duplicate(false),ai_after.duplicate(true),scene,true).is_empty(),"reject copied state identity")
    check(Actions.consume_ai(receipt.duplicate(false),ai_after,scene,false).is_empty(),"reject disabled detailed AI")
    ai_after["units"][1]["hp"]=7
    check(Actions.consume_ai(receipt.duplicate(false),ai_after,scene,true).is_empty(),"reject in-place receipt drift")
    ai_after["units"][1]["hp"]=8
    effects=Actions.consume_ai(receipt,ai_after,scene,true)
    check(receipt.is_empty() and effects.get("actions",[]).size()==1,"consume exactly once")
    scene.free()
    scene=make_scene(ai_after["units"],cells)
    controller=scene.get_node("M06_AccionesBatalla") as Actions
    if effects.get("actions",[]).size()==1:
        check(controller.play(effects["actions"][0]),"visible observed enemy movement")
        controller.advance(0.4)
        var ai_actor:=Actions.public_actor(scene,"b")
        check(ai_actor.get_node("WaterFX/Wake").visible,"AI wake in real tactical model")
        controller.advance(1.0)

    var ai_attack: Dictionary={"kind":"attack","unit_id":"b","target_id":"a"}
    var ai_hit: Dictionary={"faction":1,"units":[unit("a",Vector2i(1,0),5),unit("b",Vector2i(2,0),6,1)]}
    var hit_event: Dictionary={"kind":"attack","unit_id":"b","result":{"valid":true,"state":ai_hit,"action":"attack","attacker_id":"b","defender_id":"a","damage":3,"counter_damage":2}}
    captured=Actions.capture(scene,ai_after,ai_attack,0,true)
    receipt=Actions.seal_ai(captured,hit_event,ai_hit)
    check(not receipt.is_empty(),"authoritative attack receipt")
    hit_event["result"]["damage"]=4
    check(Actions.seal_ai(captured,hit_event,ai_hit).is_empty(),"reject fabricated damage")
    hit_event["result"]["damage"]=3
    effects=Actions.consume_ai(receipt,ai_hit,scene,true)
    check(effects.get("actions",[]).size()==4,"observed AI attack, counterfire and two impacts")
    scene.free()

    # Hidden one-way attackers are checked by scalar result, never rendered.
    var visible_target: Dictionary=unit("target",Vector2i(1,0),8)
    var hidden_source: Dictionary=unit("drone",Vector2i(13,1),5,1)
    hidden_source["role"]="fpv"
    var mixed_before: Dictionary={"faction":1,"units":[visible_target,hidden_source]}
    scene=make_scene([visible_target],cells)
    var mixed_order: Dictionary={"kind":"attack","unit_id":"drone","target_id":"target"}
    captured=Actions.capture(scene,mixed_before,mixed_order,0,true)
    check(captured.get("participants",{}).size()==1 and captured["participants"].has("target"),"only public target becomes receipt")
    check(captured.get("headings",{}).is_empty(),"hidden attacker never leaks through aim")
    var dead_source: Dictionary=hidden_source.duplicate(true)
    dead_source["hp"]=0
    var hurt_target: Dictionary=visible_target.duplicate(true)
    hurt_target["hp"]=5
    var mixed_after: Dictionary={"faction":1,"units":[hurt_target,dead_source]}
    var mixed_event: Dictionary={"kind":"attack","unit_id":"drone","result":{"valid":true,"state":mixed_after,"action":"attack","attacker_id":"drone","defender_id":"target","damage":3,"counter_damage":0,"consumed_unit_id":"drone"}}
    receipt=Actions.seal_ai(captured,mixed_event,mixed_after)
    check(not receipt.is_empty(),"mixed-role one-way exchange verified")
    check(not receipt.get("captured",{}).has("exchange"),"private exchange not forwarded to visual capture")
    dead_source["hp"]=1
    check(Actions.consume_ai(receipt.duplicate(false),mixed_after,scene,true).is_empty(),"reject hidden source drift")
    dead_source["hp"]=0
    effects=Actions.consume_ai(receipt,mixed_after,scene,true)
    check(effects.get("actions",[]).size()==1 and effects["actions"][0]["id"]=="target" and effects["actions"][0]["kind"]=="impact","no hidden model and no fictitious counterfire")
    scene.free()
    if failures==0:
        print("PASS M06 CONFIRMED COMBAT: fleet LOD, public receipts, movement, combat, wreck cleanup, observed AI")
    quit(0 if failures==0 else 1)
