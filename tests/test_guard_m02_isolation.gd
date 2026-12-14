extends SceneTree

const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Body=preload("res://scripts/ui/InfantryGuardBodyPreset.gd")
const M02=preload("res://scripts/ui/M02MissileBoatV1.gd")
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("GUARD M02 ISOLATION: "+label)

func choose(studio:Control,role:String)->void:
    var picker:OptionButton=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find(role)
    if picker==null or index<0 or index>=picker.item_count:
        check(false,"real selector "+role)
        return
    picker.select(index)
    picker.item_selected.emit(index)
    await process_frame
    await process_frame
    check(studio.get("_role")==role,"real selected role "+role)

func _run()->void:
    root.size=Vector2i(1280,720)
    var packed:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if packed==null:
        quit(1)
        return
    var studio:Control=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    var viewport:SubViewport=studio.get("preview") as SubViewport
    var camera:Camera3D=studio.get("camera") as Camera3D
    var retired:Array[WeakRef]=[]
    for layout in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=layout
        await process_frame
        await choose(studio,"line")
        studio.call("_studio_select_tab",1)
        check(bool(studio.call("_studio_apply_guard_entry","cuerpo-completo")),"actual complete Guard entry")
        var guard:Node3D=studio.get("model_root") as Node3D
        if not is_instance_valid(guard) or Body.mask(guard)!=Body.FULL:
            check(false,"actual complete Guard geometry")
            break
        var resources:Dictionary=Body.part_evidence(guard)
        check(resources.get("unique_textures")==39 and resources.get("parts",[]).size()==29,"real body resource inventory")
        studio.call("_infantry_review_focus",true)
        check(bool(studio.get("_guard_face_focus")) and bool(studio.get("_guard_depth_owned")),"Guard owns its closeup and depth")
        studio.call("_studio_quick_action","move")
        var guard_motion:Tween=studio.get("_infantry_tween") as Tween
        check(guard_motion!=null and guard_motion.is_valid(),"actual Guard motion")
        if guard_motion!=null and guard_motion.is_valid():
            guard_motion.pause()
            guard_motion.custom_step(.25)
        retired.append(weakref(guard))
        await choose(studio,"missile_boat")
        var boat:Node3D=studio.get("model_root") as Node3D
        check(M02.has_model(boat),"actual M02 model")
        check(retired.back().get_ref()==null,"Guard actor retired")
        check(studio.get("_infantry_tween")==null and (guard_motion==null or not guard_motion.is_valid()),"Guard tween retired")
        check(not bool(studio.get("_guard_face_focus")) and not bool(studio.get("_guard_depth_owned")),"Guard camera ownership released")
        check((studio.call("_guard_web_controls_snapshot") as Dictionary).is_empty() and not Body.toggle(boat),"Guard resources and receipts isolated")
        check(studio.get("preview")==viewport and studio.get("camera")==camera,"shared viewport after Guard exit")
        if not M02.has_model(boat):
            break
        studio.call("_studio_quick_action","move")
        var boat_motion:Tween=studio.get("_m02_tween") as Tween
        check(boat_motion!=null and boat_motion.is_valid(),"actual M02 motion")
        if boat_motion!=null and boat_motion.is_valid():
            boat_motion.pause()
            boat_motion.custom_step(.30)
            check(boat.get_node("WaterFX/Wake").visible,"real M02 wake")
        retired.append(weakref(boat))
        await choose(studio,"line")
        check(retired.back().get_ref()==null,"M02 actor retired")
        check(studio.get("_m02_tween")==null and (boat_motion==null or not boat_motion.is_valid()),"M02 tween retired")
        check((studio.call("_m02_web_snapshot") as Dictionary).is_empty(),"M02 receipt isolated")
        var fresh:Node3D=studio.get("model_root") as Node3D
        var snapshot:Dictionary=studio.call("_guard_web_controls_snapshot")
        check(is_instance_valid(fresh) and Body.mask(fresh)==0 and not fresh.has_meta(Body.FLAG),"fresh Guard body state")
        check(snapshot.get("last_body_preset_selection",{}).is_empty(),"fresh Guard has no prior click receipt")
        check(studio.get("preview")==viewport and studio.get("camera")==camera,"one shared viewport throughout")
    check(retired.size()==4,"both layouts and four retirements exercised")
    for owner in retired:
        check(owner.get_ref()==null,"no retired actor retained")
    studio.free()
    if failures==0:
        print("PASS GUARD M02 SHARED ROLE ISOLATION")
    quit(0 if failures==0 else 1)
