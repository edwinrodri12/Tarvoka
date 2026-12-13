extends SceneTree
# Cross-unit regression: both roles use the same native Studio, never a
# separate scene or a replacement viewport. Exercise actual selector signals.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Integral=preload("res://scripts/ui/InfantryGuardIntegralReview.gd")
const Boat=preload("res://scripts/ui/M02MissileBoatV1.gd")
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("GUARD M02 HANDOFF: "+label)

func choose(studio:Control,role:String)->bool:
    var picker:OptionButton=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find(role)
    if not is_instance_valid(picker) or index<0 or index>=picker.item_count:return false
    picker.select(index)
    picker.item_selected.emit(index)
    return studio.get("_role")==role

func _run()->void:
    root.size=Vector2i(1280,720)
    var packed:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if packed==null:quit(1);return
    var studio:Control=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    var view:SubViewport=studio.get("preview") as SubViewport
    var camera:Camera3D=studio.get("camera") as Camera3D
    check(is_instance_valid(view) and is_instance_valid(camera),"existing shared renderer")
    for faction in [0,7]:
        check(choose(studio,"line"),"Guard selector")
        studio.call("_on_faction",faction)
        await process_frame
        check(studio.call("_studio_apply_guard_entry","acabado-integral"),"Guard integral owner")
        var guard:Node3D=studio.get("model_root") as Node3D
        if not is_instance_valid(guard) or Integral.evidence(guard).is_empty():
            check(false,"Guard integral model missing")
            studio.free();quit(1);return
        var owner:WeakRef=weakref(guard)
        var resources:Array[WeakRef]=[]
        var evidence:Dictionary=Integral.evidence(guard)
        var head:Node3D=guard.find_child("CabezaRig",true,false) as Node3D
        for i in [0,4]:
            var part:MeshInstance3D=head.get_node_or_null(NodePath(evidence["parts"][i]["name"])) as MeshInstance3D
            if is_instance_valid(part) and part.mesh!=null:resources.append(weakref(part.mesh))
        check(resources.size()==2,"two real generated head resources")
        studio.call("_infantry_review_focus",true)
        check(bool(studio.get("_guard_face_focus")),"Guard actual closeup")
        studio.call("_studio_run_animation","move")
        var guard_tween:Tween=studio.get("_infantry_tween") as Tween
        check(guard_tween!=null and guard_tween.is_valid(),"Guard move tween")
        if guard_tween!=null and guard_tween.is_valid():
            guard_tween.pause()
            guard_tween.custom_step(0.2)
        check(choose(studio,"missile_boat"),"M02 selector after Guard")
        await process_frame
        await process_frame
        check(owner.get_ref()==null,"Guard actor retired")
        for w in resources:check(w.get_ref()==null,"Guard head mesh retired")
        check(studio.get("_infantry_tween")==null and (guard_tween==null or not guard_tween.is_valid()),"Guard paused tween retired")
        check(not bool(studio.get("_guard_face_focus")),"Guard camera owner released")
        check((studio.call("_guard_entry_evidence") as Dictionary).is_empty(),"no stale Guard entry")
        check((studio.call("_guard_web_controls_snapshot") as Dictionary).is_empty(),"no stale Guard controls")
        var boat:Node3D=studio.get("model_root") as Node3D
        if not Boat.has_model(boat):
            check(false,"M02 actor missing")
            studio.free();quit(1);return
        check(boat.get_meta("m02_lod")==13 and boat.get_meta("m02_faction")==faction,"M02 LOD and faction")
        check((studio.call("_m02_web_snapshot") as Dictionary).get("revision")==Boat.REVISION,"actual M02 receipt")
        check(studio.get("preview")==view and studio.get("camera")==camera,"same viewport and camera")
        studio.call("_studio_run_animation","m02_move")
        var boat_tween:Tween=studio.get("_m02_tween") as Tween
        check(boat_tween!=null and boat_tween.is_valid(),"M02 move tween")
        if boat_tween!=null and boat_tween.is_valid():
            boat_tween.pause()
            boat_tween.custom_step(0.3)
            check(boat.get_node("WaterFX/Wake").visible,"M02 actual wake")
        var boat_owner:WeakRef=weakref(boat)
        check(choose(studio,"line"),"Guard selector after M02")
        await process_frame
        await process_frame
        check(boat_owner.get_ref()==null,"M02 actor retired")
        check(studio.get("_m02_tween")==null and (boat_tween==null or not boat_tween.is_valid()),"M02 paused tween retired")
        check((studio.call("_m02_web_snapshot") as Dictionary).is_empty(),"no stale M02 receipt")
        var next:Node3D=studio.get("model_root") as Node3D
        check(is_instance_valid(next) and not next.has_meta(Integral.FLAG),"new Guard starts without previous owner")
        check(studio.call("_studio_apply_guard_entry","acabado-integral") and not Integral.evidence(studio.get("model_root")).is_empty(),"new Guard integral still works")
        check(studio.get("preview")==view and studio.get("camera")==camera,"shared renderer preserved")
    studio.free()
    if failures==0:print("PASS GUARD M02 SHARED STUDIO HANDOFF")
    quit(0 if failures==0 else 1)
