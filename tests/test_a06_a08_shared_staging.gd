extends SceneTree
## Staging-only shared selector/ownership regression. Run after the separate
## A06 and A08 native gates are green; this is not a substitute for either.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const A06=preload("res://scripts/ui/A06TransportHelicopterV1.gd")
const A08=preload("res://scripts/ui/A08ProductionArt.gd")
const Bomber=preload("res://scripts/ui/A08BomberV1.gd")
const A04=preload("res://scripts/ui/A04CombatDroneV1.gd")
var failures:int=0
var transitions:int=0

func _initialize()->void:
    _run.call_deferred()

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A06/A08 shared staging: "+label)

func select_role(studio:Control,role:String)->Node3D:
    var picker:=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find(role)
    check(index>=0 and index<picker.item_count,"selectable "+role)
    if index<0 or index>=picker.item_count:return null
    picker.select(index)
    picker.item_selected.emit(index)
    await process_frame
    check(studio.get("_role")==role and picker.selected==index,"actual selected "+role)
    transitions+=1
    return studio.get("model_root") as Node3D

func owners(studio:Control,transport:bool,bomber:bool)->void:
    check(bool(studio.get("_a06_camera_owned"))==transport,"A06 camera ownership")
    check(bool(studio.get("_a08_camera_owned"))==bomber,"A08 camera ownership")
    check(not bool(studio.get("_guard_depth_owned")),"Guard depth released outside its inspection")
    if not transport:
        check((studio.get("_a06_camera_saved") as Dictionary).is_empty(),"A06 saved camera cleared")
        check(studio.get("_a06_tween")==null,"A06 animation released")

func transport_valid(studio:Control,actor:Node3D,lod:int,damage:int)->void:
    check(is_instance_valid(actor) and actor.has_meta(A06.FLAG),"actual A06 geometry")
    if not is_instance_valid(actor):return
    check(actor.get_meta("a06_lod")==lod and actor.get_meta("a06_damage")==damage,"A06 LOD and damage")
    var cam:=studio.get("camera") as Camera3D
    check(is_equal_approx(cam.near,0.5) and is_equal_approx(cam.far,24.0),"A06 clip range")
    owners(studio,true,false)
    var entry:Dictionary=studio.call("_a06_entry_evidence")
    check(entry.get("role")=="transport_heli" and entry.get("same_selector")==true and entry.get("candidate")==true,"real A06 entry evidence")
    check(entry.get("lod")==lod and entry.get("stage")==damage and entry.get("transparent")==0 and entry.get("depth_ok")==true and entry.get("inside_frame")==true,"actual public visual facts")
    check(entry.get("factions")==8 and entry.get("damage_states")==5 and int(entry.get("triangles",0))>0,"real inventory")
    var label:=studio.get("detail_label") as Label
    check(label.text.contains("A06 V1.2 EN REVISIÓN"),"A06 honest candidate label")
    var specs:Array=studio.call("_studio_animation_specs","transport_heli")
    check(not specs.any(func(entry:Dictionary)->bool:return str(entry.get("action","")).contains("attack")),"no fictional transport weapon")

func bomber_valid(studio:Control,actor:Node3D,lod:int)->void:
    check(A08.valid(actor),"actual A08 production geometry")
    if not is_instance_valid(actor):return
    check(actor.get_meta("a08_lod")==lod and actor.has_meta(A08.FLAG)==(lod==13),"A08 correct art tier")
    check((studio.get("detail_label") as Label).text.contains("V"+A08.RELEASE+" FINAL"),"A08 final label preserved")
    check((studio.call("_a06_entry_evidence") as Dictionary).is_empty() and (studio.call("_a06_web_controls_snapshot") as Dictionary).is_empty(),"no stale A06 receipt on A08")
    var e:Dictionary=studio.call("_a08_entry_evidence")
    check(e.get("production")==A08.evidence(actor) and not e.has("review"),"A08 production receipt")
    owners(studio,false,true)

func _run()->void:
    root.size=Vector2i(1280,720)
    var studio:=load("res://scenes/UnitArtStudioWeb.tscn").instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var actor:=await select_role(studio,"apc")
    var camera:=studio.get("camera") as Camera3D
    var baseline:=Vector2(camera.near,camera.far)
    var viewport:=studio.get("preview") as SubViewport
    var picker:=studio.get("role_picker") as OptionButton
    check(picker.item_count==Models.ROLES.size(),"single shared role selector")
    check(Models.ROLES.find("transport_heli")==27 and Models.ROLES.find("loitering")==28,"A06 index preserved alongside appended A03")
    for lod in [6,8,13]:
        actor=await select_role(studio,"bomber")
        studio.call("_studio_run_animation","a08_lod%d"%lod)
        actor=studio.get("model_root") as Node3D
        bomber_valid(studio,actor,lod)
        var saved_bomber:WeakRef=weakref(actor)
        actor=await select_role(studio,"transport_heli")
        transport_valid(studio,actor,13,0)
        await process_frame
        check(saved_bomber.get_ref()==null,"old bomber actor retired")
        studio.call("_studio_run_animation","a06_lod%d"%lod)
        actor=studio.get("model_root") as Node3D
        transport_valid(studio,actor,lod,0)
        var factions:=studio.get("faction_picker") as OptionButton
        var faction:int=lod%8
        factions.select(faction)
        factions.item_selected.emit(faction)
        check(actor.get_meta("a06_faction")==faction,"A06 recolor through real selector")
        studio.call("_studio_run_animation","damage_2")
        transport_valid(studio,actor,lod,2)
        studio.call("_studio_run_animation","damage_0")
        studio.call("_studio_select_tab",0)
        await process_frame
        var before:Dictionary=studio.call("_a06_web_controls_snapshot")
        check(before.get("role")=="transport_heli" and before.get("buttons",{}).has("a06_load"),"actual native animation button receipt")
        studio.call("_studio_run_animation","a06_load")
        check(studio.get("_a06_tween")!=null,"active A06 load animation")
        studio.call("_a06_tick",0.5,actor,"load",0)
        var after:Dictionary=studio.call("_a06_web_controls_snapshot")
        check(after["last"]["serial"]==before["last"]["serial"]+1 and after["last"]["action"]=="a06_load" and after["last"]["peak_ramp"]>2.0 and after["state"]["ramp"]>2.0,"native ramp telemetry")
        var saved_transport:WeakRef=weakref(actor)
        actor=await select_role(studio,"bomber")
        bomber_valid(studio,actor,lod)
        await process_frame
        check(saved_transport.get_ref()==null,"old transport actor retired")
        check(Bomber.stage(actor)==0,"A06 damage never leaks to A08")
        actor=await select_role(studio,"apc")
        owners(studio,false,false)
        check(Vector2(camera.near,camera.far).is_equal_approx(baseline),"baseline clipping restored")
        check(studio.get("preview")==viewport and studio.get("role_picker")==picker,"same viewport and selector")
    # A04 now occupies its released index; A06 must preserve it. Switch
    # while both inspection controllers own active motion and a camera.
    check(Models.ROLES.find("ucav")==26 and Models.ROLES.find("transport_heli")==27,"released A04 index and appended A06")
    actor=await select_role(studio,"ucav")
    check(A04.has_model(actor),"actual released A04")
    if A04.has_model(actor):
        studio.call("_studio_run_animation","a04_move")
        var controller=studio.get("_a04_control")
        controller.advance(0.31)
        check(controller.snapshot().get("playing")==true,"A04 real motion before handoff")
        var old_a04:WeakRef=weakref(actor)
        actor=await select_role(studio,"transport_heli")
        transport_valid(studio,actor,13,0)
        check(controller.snapshot().get("actor_id")==0 and (studio.call("_a04_web_snapshot") as Dictionary).is_empty(),"A04 playback and native receipt released")
        await process_frame
        check(old_a04.get_ref()==null,"old A04 actor retired")
        studio.call("_studio_run_animation","a06_load")
        studio.call("_a06_tick",0.5,actor,"load",0)
        check(studio.get("_a06_tween")!=null,"A06 active ramp before A04 handoff")
        var old_a06:WeakRef=weakref(actor)
        actor=await select_role(studio,"ucav")
        check(A04.has_model(actor) and actor.get_meta("a04_lod")==13 and actor.get_meta("a04_damage")==0,"A04 restored at intact default")
        owners(studio,false,false)
        check((studio.call("_a06_entry_evidence") as Dictionary).is_empty() and (studio.call("_a06_web_controls_snapshot") as Dictionary).is_empty(),"no stale transport evidence")
        check(Vector2(camera.near,camera.far).is_equal_approx(baseline),"A04 receives restored clip range")
        await process_frame
        check(old_a06.get_ref()==null,"old A06 actor retired")
    # Category handoff while cargo animation is running.
    actor=await select_role(studio,"transport_heli")
    studio.call("_studio_run_animation","a06_load")
    studio.call("_switch_category",1)
    await process_frame
    owners(studio,false,false)
    studio.call("_switch_category",0)
    await process_frame
    owners(studio,false,false)
    actor=await select_role(studio,"line")
    check(is_instance_valid(actor) and not actor.has_meta(A06.FLAG),"infantry remains distinct")
    actor=await select_role(studio,"transport_heli")
    transport_valid(studio,actor,13,0)
    actor=await select_role(studio,"apc")
    owners(studio,false,false)
    check(Vector2(camera.near,camera.far).is_equal_approx(baseline),"final shared clipping restored")
    studio.queue_free()
    await process_frame
    check(transitions==20,"all A06/A04/A08 selector transitions executed")
    if failures==0:print("PASS A06/A08/A04 SHARED STAGING 20 live selector transitions")
    quit(0 if failures==0 else 1)
