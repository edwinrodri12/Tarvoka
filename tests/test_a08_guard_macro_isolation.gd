extends "res://tests/test_guard_a08_role_isolation.gd"
# Combined regression: explicit fourth A08 mode and macro camera must never
# survive a role change into Guard, even during an active A08 action.
const ExhaustReview=preload("res://scripts/ui/A08ExhaustInspectionReview.gd")
const MACRO_OUT:String="res://build/qa/a08-guard-macro"

func _macro_capture(view:SubViewport,label:String)->void:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"actual macro framebuffer "+label)
    if image!=null and not image.is_empty():
        check(image.save_png(MACRO_OUT+"/"+label+".png")==OK,"save "+label)

func _clear_a08(studio:Control)->void:
    for flag in ["_a08_review_requested","_a08_cockpit_requested","_a08_exhaust_requested","_a08_camera_owned"]:
        check(not bool(studio.get(flag)),"released A08 flag "+flag)
    check(studio.get("_a08_focus")=="general" and studio.get("_a08_tween")==null,"released macro focus and animation")
    check(studio.call("_a08_entry_evidence").is_empty(),"no stale A08 report")

func _macro_info(studio:Control,faction:int,actions:Array)->Dictionary:
    var r:Dictionary=studio.call("_a08_entry_evidence")
    var model:Node3D=studio.get("model_root") as Node3D
    check(r.get("role")=="bomber" and r.get("same_selector")==true and r.get("lod")==13 and r.get("stage")==0,"macro role and D0/LOD13")
    check(r.get("review")=="exhaust" and r.get("review_active")==true and r.get("focus")=="engines","explicit fourth macro")
    check(r.get("visible_meshes")==110 and r.get("triangles")==4820 and r.get("review_extra_triangles")==1164 and r.get("transparent")==0,"exact opaque fourth geometry")
    check(model.has_meta(ExhaustReview.FLAG) and model.get_meta("a08_faction",-1)==faction,"actual exhaust ownership and faction")
    check(r.get("actions")==actions and r.get("factions")==8 and r.get("damage_states")==5,"same controls")
    check(absf(float(r.get("center_x_ratio",2.0)))<0.01 and absf(float(r.get("center_y_ratio",2.0)))<0.01,"both nacelles centered")
    check(float(r.get("width_ratio",2.0))>0.0 and float(r.get("width_ratio",2.0))<=0.84 and float(r.get("height_ratio",2.0))>0.0 and float(r.get("height_ratio",2.0))<=0.80,"macro bounds")
    return r

func _retire_macro(studio:Control,roots:Array[WeakRef],children:Array[WeakRef])->void:
    var model:Node3D=studio.get("model_root") as Node3D
    roots.append(weakref(model))
    var hub:Node=model.get_node_or_null("Airframe/Nacelle_1/ReviewExhaustHub")
    check(hub!=null,"real exhaust child")
    if hub!=null:
        children.append(weakref(hub))

func _run()->void:
    root.size=Vector2i(1280,720)
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MACRO_OUT))==OK,"output")
    var packed:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if packed==null:
        quit(1)
        return
    var studio:Control=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    var view:SubViewport=studio.get("preview") as SubViewport
    var camera:Camera3D=studio.get("camera") as Camera3D
    var rows:Array[Dictionary]=[]
    var retired:Array[WeakRef]=[]
    var children:Array[WeakRef]=[]
    for layout in range(2):
        root.size=Vector2i(1280,720) if layout==0 else Vector2i(844,390)
        await process_frame
        await process_frame
        for i in range(4):
            var faction:int=layout*4+i
            await _select(studio,"line")
            studio.call("_on_faction",faction)
            await process_frame
            var baseline:Dictionary=_guard_info(studio,false,faction)
            _clear_a08(studio)
            check(not studio.call("_a08_set_review_mode","exhaust"),"Guard rejects fourth bomber mode")
            studio.call("_a08_look","engines")
            _clear_a08(studio)
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_studio_apply_guard_entry","proteccion"),"Guard face opt-in")
            var face:Dictionary=_guard_info(studio,true,faction,true)
            retired.append(weakref(studio.get("model_root")))
            await _select(studio,"bomber")
            check(_guard_reset(studio) and studio.call("_guard_entry_evidence").is_empty(),"Guard face released")
            var standard:Dictionary=_a08_info(studio,false,faction)
            studio.call("_a08_look","engines")
            check(studio.get("_a08_focus")!="engines","standard rejects macro")
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_a08_set_review_mode","exhaust"),"explicit exhaust")
            studio.call("_a08_look","rear")
            var rear_size:float=camera.size
            if i==0:
                await _macro_capture(view,"rear_%d"%layout)
            studio.call("_a08_look","engines")
            var macro:Dictionary=_macro_info(studio,faction,standard["actions"])
            var macro_size:float=camera.size
            check(macro_size<rear_size*0.8,"actual magnification")
            check(not studio.call("_studio_apply_guard_entry","proteccion"),"macro cannot enable Guard face")
            if i==0:
                await _macro_capture(view,"macro_%d"%layout)
            _retire_macro(studio,retired,children)
            await _select(studio,"line")
            _clear_a08(studio)
            check(_guard_reset(studio),"Guard original restored from active macro")
            var restored:Dictionary=_guard_info(studio,false,faction)
            check(restored.get("visible_meshes")==baseline.get("visible_meshes") and restored.get("visible_triangles")==baseline.get("visible_triangles"),"Guard geometry unchanged")
            if i==0:
                await _macro_capture(view,"guard_%d"%layout)
            retired.append(weakref(studio.get("model_root")))
            await _select(studio,"bomber")
            var reentry:Dictionary=_a08_info(studio,false,faction)
            check(studio.get("_a08_focus")=="general" and reentry.get("actions")==standard.get("actions"),"ordinary reentry")
            retired.append(weakref(studio.get("model_root")))
            check(studio.call("_a08_set_review_mode","exhaust"),"explicit second exhaust")
            studio.call("_a08_look","engines")
            _macro_info(studio,faction,standard["actions"])
            studio.call("_a08_play","attack")
            check(studio.get("_a08_focus")=="rear","attack leaves macro")
            var action:Tween=studio.get("_a08_tween") as Tween
            check(action!=null and action.is_running(),"real active attack before switch")
            _retire_macro(studio,retired,children)
            await _select(studio,"line")
            _clear_a08(studio)
            _guard_info(studio,false,faction)
            check(_guard_reset(studio) and studio.get("preview")==view and studio.get("camera")==camera,"same shared viewport/camera after both switches")
            rows.append({"faction":faction,"layout":layout,"guard_face":face.get("visible_triangles"),"exhaust":macro.get("triangles"),"rear_size":rear_size,"macro_size":macro_size,"roundtrip":true})
    await process_frame
    await process_frame
    var retained:int=0
    for item in retired+children:
        if item.get_ref()!=null:
            retained+=1
    check(retired.size()==56 and children.size()==16 and retained==0,"all replaced roots and engine children released")
    studio.free()
    var file:FileAccess=FileAccess.open(MACRO_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:
        check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"roots":retired.size(),"children":children.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    if failures==0:
        print("PASS A08 GUARD MACRO ISOLATION: eight factions, two layouts, 56 roots, 16 engine children")
    quit(0 if failures==0 else 1)
