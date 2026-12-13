extends "res://tests/test_guard_face_finish.gd"
const Jaw=preload("res://scripts/ui/InfantryGuardJawReview.gd")
const Mask=preload("res://scripts/ui/InfantryGuardLowerMaskReview.gd")
const LOWER_FACE_STUDIO_OUT: String="res://build/qa/guard-lower-face-studio"

func _capture_review(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im: Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing real frame")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(LOWER_FACE_STUDIO_OUT+"/"+label+".png")==OK,"save "+label)
    return im.get_data()

# Exercise the connected controls instead of only calling the comparison API.
func _review_button(studio: Control,label: String)->Button:
    var panel: Control=studio.get("_guard_grip_panel") as Control
    if panel==null:
        check(false,"missing actual Guard panel")
        return null
    var matches: Array[Button]=[]
    for item in panel.find_children("*","Button",true,false):
        var button: Button=item as Button
        if button.text==label:
            matches.append(button)
    check(matches.size()==1,"exactly one connected control: "+label)
    return matches[0] if matches.size()==1 else null

func _press_review(studio: Control,label: String)->bool:
    var button: Button=_review_button(studio,label)
    if button==null or not button.is_visible_in_tree() or button.disabled:
        check(false,"usable actual button: "+label)
        return false
    var previous: Node3D=studio.model_root
    button.pressed.emit()
    return is_instance_valid(studio.model_root) and studio.model_root==previous

func _assert_variant(studio: Control,variant: int,stage: int)->void:
    var art: Node3D=studio.model_root
    var info: Dictionary=studio.call("_guard_entry_evidence")
    var lower: Dictionary=info.get("lower_face_review",{})
    check(art.has_meta(Face.FLAG) and art.has_meta(Jaw.FLAG)==(variant>=1) and art.has_meta(Mask.FLAG)==(variant==2),"actual model flags")
    check(info.get("visible_meshes",0)==68 and info.get("transparent_surfaces",-1)==0 and Family.damage_stage(art)==stage,"real mesh and damage")
    if stage==0:
        check(info.get("visible_triangles",0)==[5508,4928,4848][variant],"exact D0 geometry")
    if variant==0:
        check(lower.is_empty(),"certified option unchanged")
    else:
        check(lower.get("variant","")==("mask" if variant==2 else "jaw") and lower.get("parts",[]).size()==3,"actual variant receipt")
        for part in lower.get("parts",[]):
            check(part["visible"] and part["opaque"] and part["triangles"]==(44 if part["name"]==Jaw.CHIN else (80 if variant==2 else 120)),"actual opaque part")
    var e: Dictionary=_error(art)
    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"physical grip")

# Collect only weak references in a synchronous stack. Do not keep the
# last iterated Array[Dictionary] alive in the awaiting test coroutine.
func _cache_inactive_refs(studio: Control)->Array[WeakRef]:
    var refs: Array[WeakRef]=[]
    for variant in [1,2]:
        for row in studio._guard_face_cache[variant]:
            refs.append(weakref(row["mesh"]))
    return refs

func _repeat_active_face(studio: Control,variant: int,actor: Node3D)->void:
    var before: Dictionary=_state(actor)
    var transform: Transform3D=studio.camera.transform
    var size: float=studio.camera.size
    var yaw: float=studio._yaw
    var zoom: float=studio._zoom
    var stage: int=Family.damage_stage(actor)
    var builds: int=studio._guard_face_cache_builds
    var hits: int=studio._guard_face_cache_hits
    var owner: int=studio._guard_face_cache_owner_id
    for repeat in range(4):
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true,variant),"repeat current variant")
        check(studio.model_root==actor and _state(actor)==before,"repeat preserves exact active geometry and materials")
        check(studio.camera.transform==transform and studio.camera.size==size and studio._yaw==yaw and studio._zoom==zoom and Family.damage_stage(actor)==stage,"repeat preserves camera and damage")
        check(studio._guard_face_cache_builds==builds and studio._guard_face_cache_hits==hits and studio._guard_face_cache_owner_id==owner,"repeat performs no donor build or cache hit")

func _cache_probe(studio: Control)->Dictionary:
    check(studio.call("_studio_apply_guard_entry","proteccion"),"cache probe starts certified")
    var actor: Node3D=studio.model_root
    var first: Dictionary={}
    var labels: Array[String]=[Jaw.CHEEK%-1,Jaw.CHEEK%1,Jaw.CHIN]
    for variant in [1,2,0]:
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true,variant),"warm variant")
        check(studio.model_root==actor,"cache same live actor")
        var ids: Array[int]=[]
        for label in labels:
            var part: MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            ids.append(part.mesh.get_instance_id())
        first[variant]=ids
        _repeat_active_face(studio,variant,actor)
    check(studio._guard_face_cache.size()==3 and studio._guard_face_cache_builds==2 and studio._guard_face_cache_hits==1,"only two cold donor builds")
    var started: int=Time.get_ticks_usec()
    var swaps: int=0
    for cycle in range(8):
        for variant in [1,2,0]:
            check(studio.call("_guard_grip_compare",true,true,true,true,true,true,variant),"warm cached switch")
            check(studio.model_root==actor,"preserve live actor")
            _assert_variant(studio,variant,0)
            var ids: Array[int]=[]
            for label in labels:
                var part: MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
                ids.append(part.mesh.get_instance_id())
            check(ids==first[variant],"same exact cached meshes")
            swaps+=1
    var elapsed: int=Time.get_ticks_usec()-started
    check(studio._guard_face_cache.size()==3 and studio._guard_face_cache_builds==2 and studio._guard_face_cache_hits==25,"bounded cache no new full donor")
    var stale: MeshInstance3D=actor.find_child(Jaw.CHEEK%1,true,false) as MeshInstance3D
    var old: Mesh=stale.mesh
    stale.mesh=BoxMesh.new()
    var malformed: Dictionary=_state(actor)
    check(not studio.call("_guard_grip_compare",true,true,true,true,true,true,1) and _state(actor)==malformed and studio._guard_lower_face_review==0,"reject stale cache atomically")
    check(not studio.call("_guard_grip_compare",true,true,true,true,true,true,0) and _state(actor)==malformed,"reject malformed active re-selection atomically")
    stale.mesh=old
    old=null
    # Weak refs to the inactive ArrayMeshes; no live scene or caller
    # intentionally retains them once the owner leaves the tree.
    var refs: Array[WeakRef]=_cache_inactive_refs(studio)
    var owner: WeakRef=weakref(actor)
    studio.call("_display_role","infantry_engineer")
    check(studio._guard_face_cache.is_empty() and studio._guard_face_cache_owner_id==0,"synchronous cache invalidation")
    await process_frame
    await process_frame
    var retained: int=0
    for item in refs:
        if item.get_ref()!=null:
            retained+=1
    check(owner.get_ref()==null and studio._guard_face_cache.is_empty() and studio._guard_face_cache_owner_id==0 and retained==0,"owner exit releases inactive mesh bank; retained=%d owner_alive=%s"%[retained,str(owner.get_ref()!=null)])
    return {"swaps":swaps,"cold_builds":2,"hits":25,"elapsed_us":elapsed,"retained":retained,"same_selection_checks":12}

func _focus_control(studio: Control,label: String)->void:
    var panel: Control=studio.infantry_360_panel
    var matches: Array[Button]=[]
    for item in panel.find_children("*","Button",true,false):
        var button: Button=item as Button
        if button.text==label:
            matches.append(button)
    check(matches.size()==1,"single connected focus button "+label)
    if matches.size()==1:
        matches[0].pressed.emit()

func _focus_probe(studio: Control,size: Vector2i)->void:
    var actor: Node3D=studio.model_root
    var view: SubViewport=studio.preview
    var old_transform: Transform3D=studio.camera.global_transform
    var old_size: float=studio.camera.size
    var old_yaw: float=studio._yaw
    var old_zoom: float=studio._zoom
    var old_state: Dictionary=_state(actor)
    var before: PackedByteArray=await _capture_review(view,"%dx%d_focus_body_before"%[size.x,size.y])
    _focus_control(studio,"Acercar casco")
    check(studio._guard_face_focus and studio.model_root==actor and studio.preview==view and studio.infantry_review_lod==8,"actual focus retains same tactical model")
    check(studio.camera.size<old_size*0.65 and _state(actor)==old_state,"head close-up changes only camera/actor presentation")
    var framing: Dictionary=studio.call("_guard_framing_evidence")
    check(framing.get("face_focus",false) and framing.get("height_ratio",0.0)>=0.30 and absf(framing.get("center_y_ratio",1.0))+framing.get("height_ratio",1.0)*0.5<=0.49,"readable and bounded actual head")
    var first_transform: Transform3D=studio.camera.global_transform
    var first_size: float=studio.camera.size
    var last: PackedByteArray=await _capture_review(view,"%dx%d_focus_protection"%[size.x,size.y])
    var original: PackedByteArray=last
    var region: Rect2i=_head_rect(actor,studio.camera,view.size)
    for variant in [1,2,0]:
        var label: String=["Protección facial · revisión","Mandíbula · prueba","Máscara · prueba"][variant]
        check(_press_review(studio,label),"face selection in actual close-up")
        _assert_variant(studio,variant,0)
        check(studio._guard_face_focus and studio.model_root==actor and studio.camera.global_transform==first_transform and studio.camera.size==first_size,"focus camera unchanged on live variant swap")
        var current: PackedByteArray=await _capture_review(view,"%dx%d_focus_variant_%d"%[size.x,size.y,variant])
        check(_pixel_gate(_pixel_proof(last,current,view.size,region)),"visible localized close-up change")
        last=current
    check(last==original,"exact rendered head restoration")
    _focus_control(studio,"Cuerpo completo")
    check(not studio._guard_face_focus and studio.model_root==actor and studio.camera.global_transform==old_transform and studio.camera.size==old_size and studio._yaw==old_yaw and studio._zoom==old_zoom and _state(actor)==old_state,"exact original body frame and live resources restored")
    var after: PackedByteArray=await _capture_review(view,"%dx%d_focus_body_after"%[size.x,size.y])
    check(before==after,"exact rendered body restoration")

func _focus_lifecycle_probe(studio: Control)->Dictionary:
    var actor: Node3D=studio.model_root
    var view: SubViewport=studio.preview
    var body_yaw: float=studio._yaw
    var body_zoom: float=studio._zoom
    var before: Dictionary=_state(actor)
    var original_window: Vector2i=root.size
    var original_render: Vector2i=view.size
    var original_transform: Transform3D=studio.camera.global_transform
    _focus_control(studio,"Acercar casco")
    studio.call("_infantry_review_spin")
    var had_spin: bool=studio.infantry_360_tween!=null and studio.infantry_360_tween.is_running()
    check(had_spin,"actual head turntable starts")
    var dragged_yaw: float=fposmod(studio._yaw+17.0,360.0)
    studio.call("_rotate",17.0)
    await process_frame
    await process_frame
    var drag_owns_angle: bool=studio.infantry_360_tween==null and is_equal_approx(studio._yaw,dragged_yaw)
    check(drag_owns_angle,"manual close-up drag cancels stale turntable")
    root.size=Vector2i(1280,720) if original_window!=Vector2i(1280,720) else Vector2i(844,390)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var resized: Vector2i=view.size
    var framing: Dictionary=studio.call("_guard_framing_evidence")
    var resize_preserved: bool=resized!=original_render and studio._guard_face_focus and studio.model_root==actor and studio.preview==view and _state(actor)==before and framing.get("face_focus",false) and absf(framing.get("center_y_ratio",1.0))+framing.get("height_ratio",1.0)*0.5<=0.49
    check(resize_preserved,"active close-up refits after actual viewport resize")
    _focus_control(studio,"Cuerpo completo")
    var restored: bool=not studio._guard_face_focus and studio.model_root==actor and studio.camera.global_transform==original_transform and is_equal_approx(studio._yaw,body_yaw) and is_equal_approx(studio._zoom,body_zoom)
    check(restored,"resized body restores transform and original zoom/yaw")
    var refit_size: float=studio.camera.size
    studio.call("_update_camera")
    check(is_equal_approx(refit_size,studio.camera.size),"restored body already fit to new viewport")
    root.size=original_window
    await process_frame
    await process_frame
    _focus_control(studio,"Acercar casco")
    studio.call("_infantry_review_spin")
    studio.call("_studio_review_reset_camera")
    var reset_ok: bool=not studio._guard_face_focus and studio.infantry_360_tween==null and studio.model_root==actor and studio.preview==view and _state(actor)==before
    check(reset_ok,"reset releases focus and turntable without geometry changes")
    return {"spin_started":had_spin,"manual_drag":drag_owns_angle,"resize_preserved":resize_preserved,"body_restored":restored,"reset_released":reset_ok,"original_render":[original_render.x,original_render.y],"resized_render":[resized.x,resized.y]}

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LOWER_FACE_STUDIO_OUT))==OK,"output")
    root.size=Vector2i(1280,720)
    var scene: PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
    var studio: Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    studio.call("_display_role","line")
    var view: SubViewport=studio.preview
    var rows: Array[Dictionary]=[]
    var viewport_receipts: Array[Dictionary]=[]
    for size in [Vector2i(1280,720),Vector2i(844,390)]:
        root.size=size
        await process_frame
        await process_frame
        check(studio.call("_studio_apply_guard_entry","proteccion"),"certified entry")
        studio.call("_infantry_review_look",180.0,"frontal")
        var previous: PackedByteArray=await _capture_review(view,"%dx%d_0"%[size.x,size.y])
        var actual: Vector2i=root.size
        var logical: Vector2i=Vector2i(root.get_visible_rect().size)
        var render_size: Vector2i=view.size
        check(actual==size,"actual native window matches requested dimensions: "+str(actual))
        check(logical.x>0 and logical.y>0 and absf(float(logical.x)/maxf(1.0,float(logical.y))-float(actual.x)/maxf(1.0,float(actual.y)))<0.02,"logical viewport preserves physical aspect")
        check(render_size.x>0 and render_size.y>0 and render_size.x<=logical.x and render_size.y<=logical.y,"render viewport is inside logical canvas")
        check(previous.size()==render_size.x*render_size.y*4,"real RGBA render dimensions")
        viewport_receipts.append({"requested":[size.x,size.y],"window":[actual.x,actual.y],"logical":[logical.x,logical.y],"render":[render_size.x,render_size.y],"capture_scope":"native_3d_subviewport"})
        var controls: Dictionary=studio.call("_guard_web_controls_snapshot")
        for key in ["protection","jaw","mask"]:
            check(controls.get("buttons",{}).get(key,{}).get("label_fits",false),"complete readable face label "+key+" at "+str(size))
        var jaw: Button=_review_button(studio,"Mandíbula · prueba")
        var mask: Button=_review_button(studio,"Máscara · prueba")
        check(jaw!=null and mask!=null and jaw.get_global_rect().end.y<=mask.get_global_rect().position.y,"full-width experimental controls in separate rows")
        var region: Rect2i=_head_rect(studio.model_root,studio.camera,view.size)
        var yaw: float=studio._yaw
        var zoom: float=studio._zoom
        var camera_transform: Transform3D=studio.camera.transform
        var camera_size: float=studio.camera.size
        var live: Node3D=studio.model_root
        var body: Dictionary=_state(live)
        for variant in [1,2]:
            var label: String="Mandíbula · prueba" if variant==1 else "Máscara · prueba"
            check(_press_review(studio,label),"connected experimental selection")
            check(studio.preview==view and studio.model_root==live and studio._yaw==yaw and studio._zoom==zoom and studio.camera.transform==camera_transform and studio.camera.size==camera_size,"same live rig, camera and viewport")
            var current: Dictionary=_state(live)
            for key in body:
                var part: MeshInstance3D=live.get_node(NodePath(key)) as MeshInstance3D
                if str(part.name) not in [Jaw.CHEEK%-1,Jaw.CHEEK%1,Jaw.CHIN]:
                    check(body[key]==current[key],"unrelated exact live resource "+str(key))
            _assert_variant(studio,variant,0)
            var next: PackedByteArray=await _capture_review(view,"%dx%d_%d"%[size.x,size.y,variant])
            check(root.size==actual and Vector2i(root.get_visible_rect().size)==logical and view.size==render_size,"window, logical canvas and render dimensions remain stable")
            var proof: Dictionary=_pixel_proof(previous,next,view.size,region)
            check(_pixel_gate(proof),"localized actual changes "+str(proof))
            rows.append({"size":[size.x,size.y],"variant":variant,"proof":proof})
            previous=next
        check(_press_review(studio,"Protección facial · revisión"),"connected return to certified")
        _assert_variant(studio,0,0)
        await _focus_probe(studio,size)
    var focus_lifecycle: Dictionary=await _focus_lifecycle_probe(studio)
    for faction in range(8):
        studio.call("_on_faction",faction)
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"mask selected")
        _assert_variant(studio,2,0)
        studio.call("_on_faction",(faction+1)%8)
        _assert_variant(studio,2,0)
        studio.call("_studio_run_animation","damage_3")
        check(studio.model_root.has_meta(Mask.FLAG) and Family.damage_stage(studio.model_root)==3,"actual damage persists")
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true,1),"jaw switch")
        check(studio.model_root.has_meta(Jaw.FLAG) and not studio.model_root.has_meta(Mask.FLAG) and Family.damage_stage(studio.model_root)==3,"switch preserves stage")
        studio.call("_studio_run_animation","damage_0")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"mask before role switch")
    var prior: Node3D=studio.model_root
    check(not studio.call("_guard_grip_compare",true,true,true,true,true,true,3) and studio.model_root==prior,"invalid variant no mutation")
    _focus_control(studio,"Acercar casco")
    check(studio._guard_face_focus,"mask close-up before explicit LOD")
    studio.call("_infantry_review_lod",13)
    check(not studio._guard_face_focus and not studio.model_root.has_meta(Jaw.FLAG) and not studio.model_root.has_meta(Mask.FLAG),"hero unaffected and close-up released")
    studio.call("_infantry_review_lod",8)
    check(studio.model_root.has_meta(Mask.FLAG),"explicit LOD retains selection")
    studio.call("_display_role","infantry_engineer")
    check(not studio.model_root.has_meta(Jaw.FLAG) and not studio.model_root.has_meta(Mask.FLAG),"other role unaffected")
    var engineer: Node3D=studio.model_root
    for label in ["Mandíbula · prueba","Máscara · prueba"]:
        var hidden: Button=_review_button(studio,label)
        check(hidden!=null and not hidden.is_visible_in_tree(),"experimental buttons hidden for engineer")
        if hidden!=null:
            # Even a stale signal must not change the current role/model.
            hidden.pressed.emit()
            check(studio.model_root==engineer and not engineer.has_meta(Jaw.FLAG) and not engineer.has_meta(Mask.FLAG),"hidden control cannot mutate specialist")
    studio.call("_display_role","line")
    check(studio.call("_studio_apply_guard_entry","proteccion") and not studio.model_root.has_meta(Jaw.FLAG),"role switch resets experimental selection")
    var cache: Dictionary=await _cache_probe(studio)
    studio.free()
    var file: FileAccess=FileAccess.open(LOWER_FACE_STUDIO_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:
        check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"viewports":viewport_receipts,"factions":8,"connected_control_checks":8,"focus_lifecycle":focus_lifecycle,"cache":cache,"failures":failures},"  "))
        file.close()
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD LOWER FACE STUDIO")
        quit(0)
